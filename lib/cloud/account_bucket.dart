import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

/// YUMI 统一账号桶读写。
///
/// 主桶：Pages Worker 的 MIYO 备份帖（加密 root 藏在 1×1 SVG 注释里）；
/// 备用：pandakit JSONBin 与 extendsclass 两个公开 JSON 桶。
/// 所有快照本身已用密码派生的 AES 加密，桶内只放账号 ID、盐、哈希与密文。

const _base = 'https://splayer-music.pages.dev';
const miyoReadUrl = '$_base/api/yumi/miyo';
const miyoWriteUrl = '$_base/api/yumi/miyo/post';
const miyoDeleteUrl = '$_base/api/yumi/miyo/post/delete';
const miyoUid = 'yumi_cloud';
const miyoImagePrefix = 'data:image/svg+xml;base64,';

const _readUrl =
    'https://jsonbin.pandakit.net/api/bins/Vgxg2HZVIFU?key=VQ08OggNIaOpxTesZgZ3JQ';
const _readUrlAlt = 'https://json.extendsclass.com/bin/edacbca';
const _readUrlAltOld = 'https://extendsclass.com/api/json-storage/bin/edacbca';

const _guardPrefs = 'yumi_cloud_guard';
const _guardKeyLastRoot = 'last_good_root';
const _guardKeyPost = 'miyo_post_id';
const _guardKeySwept = 'miyo_swept_v437';

class AccountBucket {
  AccountBucket(this.prefs);

  final SharedPreferences prefs;

  static const _cacheTtl = Duration(seconds: 5);

  Map<String, dynamic>? _cachedRoot;
  DateTime? _cachedAt;
  Future<Map<String, dynamic>>? _inflight;

  static Map<String, dynamic> _copyRoot(Map<String, dynamic> root) =>
      jsonDecode(jsonEncode(root)) as Map<String, dynamic>;

  void _remember(Map<String, dynamic> root) {
    _cachedRoot = _copyRoot(root);
    _cachedAt = DateTime.now();
  }

  String? get _postId => prefs.getString('$_guardPrefs.$_guardKeyPost');
  set _postId(String? id) {
    if (id == null) {
      prefs.remove('$_guardPrefs.$_guardKeyPost');
    } else {
      prefs.setString('$_guardPrefs.$_guardKeyPost', id);
    }
  }

  bool get _swept => prefs.getBool('$_guardPrefs.$_guardKeySwept') ?? false;
  set _swept(bool value) =>
      prefs.setBool('$_guardPrefs.$_guardKeySwept', value);

  Map<String, dynamic> _localBackup() {
    final raw = prefs.getString('$_guardPrefs.$_guardKeyLastRoot');
    if (raw == null || raw.isEmpty) return {};
    final decoded = jsonDecode(raw);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : {};
  }

  void _saveLocalBackup(Map<String, dynamic> root) {
    prefs.setString('$_guardPrefs.$_guardKeyLastRoot', jsonEncode(root));
  }

  // ---------------------------------------------------------------- 读取

  /// 本机最近一次有效的云端 root（内存优先，其次持久化备份）。
  /// 用于登录时先做纯本地秒开校验，不访问网络。
  Map<String, dynamic>? cachedRoot() {
    final mem = _cachedRoot;
    if (mem != null && _hasAccounts(mem)) {
      _cachedAt ??= DateTime.now();
      return _copyRoot(mem);
    }
    try {
      final backup = _localBackup();
      if (_hasAccounts(backup)) {
        _cachedRoot = _copyRoot(backup);
        _cachedAt = DateTime.now();
        return _copyRoot(backup);
      }
    } catch (_) {}
    return null;
  }

  /// 后台刷新最新 root（不阻塞调用方）。
  Future<void> warmFresh() async {
    try {
      await readRoot(fresh: true, full: true);
    } catch (_) {}
  }

  Future<Map<String, dynamic>> readRoot({
    bool fresh = false,
    bool full = false,
  }) async {
    final cached = _cachedRoot;
    final at = _cachedAt;
    if (!fresh &&
        cached != null &&
        at != null &&
        DateTime.now().difference(at) < _cacheTtl) {
      return _copyRoot(cached);
    }
    final inflight = _inflight;
    if (inflight != null) {
      final pending = await inflight;
      if (!full) return _copyRoot(pending);
    }
    final future = _readRootFresh(full: full);
    _inflight = future;
    try {
      final root = await future;
      return _copyRoot(root);
    } finally {
      if (identical(_inflight, future)) _inflight = null;
    }
  }

  Future<Map<String, dynamic>> _readRootFresh({bool full = false}) async {
    Map<String, dynamic>? root;
    Object? httpError;
    try {
      root = await _readParallel(full: full);
    } catch (error) {
      httpError = error;
    }
    if (root == null || !_hasAccounts(root)) {
      final backup = _localBackup();
      if (_hasAccounts(backup)) {
        root = backup;
        try {
          await writeRoot(root);
        } catch (_) {}
      }
    }
    if (root == null) {
      throw httpError ?? Exception('cloud read failed');
    }
    if (_hasAccounts(root)) {
      _stripExtras(root);
      _saveLocalBackup(root);
      _remember(root);
      return root;
    }
    final backup = _localBackup();
    if (_hasAccounts(backup)) {
      try {
        await writeRoot(backup);
      } catch (_) {}
      return backup;
    }
    return root;
  }

  /// 四个桶并行读取，第一个拿到有效 root 后再等一小段收尾窗口（120ms）
  /// 即可返回，不再被慢/失效的备用桶拖住整个登录。
  /// [full] 为 true 时等所有桶返回并合并，用于同步/写回，避免用旧桶
  /// 覆盖主桶里刚更新的账号与快照。
  Future<Map<String, dynamic>> _readParallel({bool full = false}) async {
    final completer = Completer<Map<String, dynamic>>();
    final roots = <Map<String, dynamic>>[];
    var pending = 4;
    Timer? settle;

    void finish() {
      settle?.cancel();
      settle = null;
      if (completer.isCompleted) return;
      if (roots.isEmpty) {
        completer.completeError(Exception('cloud root empty'));
        return;
      }
      completer.complete(_pickBest(roots));
    }

    void collect(Map<String, dynamic>? root) {
      pending--;
      if (root != null && _hasAccounts(root)) {
        roots.add(root);
        if (!full) {
          settle ??= Timer(const Duration(milliseconds: 120), finish);
        }
      }
      if (pending == 0) finish();
    }

    _readMiyo().then(collect, onError: (_) => collect(null));
    _readJson(_readUrl, 6500).then(collect, onError: (_) => collect(null));
    _readJson(_readUrlAlt, 6500).then(collect, onError: (_) => collect(null));
    _readJson(_readUrlAltOld, 6500).then(collect, onError: (_) => collect(null));
    Timer(const Duration(milliseconds: 9000), () {
      if (completer.isCompleted) return;
      if (roots.isEmpty) {
        completer.completeError(Exception('cloud root timeout'));
      } else {
        finish();
      }
    });
    return completer.future;
  }

  Map<String, dynamic> _pickBest(List<Map<String, dynamic>> roots) {
    Map<String, dynamic> best = roots.first;
    var bestTs = _rootUpdated(best);
    var bestCount = _accounts(best).length;
    for (final r in roots.skip(1)) {
      final ts = _rootUpdated(r);
      final count = _accounts(r).length;
      if (ts > bestTs || (ts == bestTs && count > bestCount)) {
        best = r;
        bestTs = ts;
        bestCount = count;
      }
    }
    // 多桶不一致时，只补齐最新桶缺失的账号 / 映射，不覆盖已有内容。
    final dstAccounts = _accounts(best);
    for (final other in roots) {
      if (identical(other, best)) continue;
      final srcAccounts = _accounts(other);
      for (final entry in srcAccounts.entries) {
        dstAccounts.putIfAbsent(entry.key, () => entry.value);
      }
      _mergeMissing(best, other, 'phones');
      _mergeMissing(best, other, 'deviceCodes');
    }
    best['accounts'] = dstAccounts;
    return best;
  }

  /// 读取全部 yumi_cloud 备份帖并合并账号，避免只取最新帖时丢掉旧帖里的账号。
  Future<Map<String, dynamic>?> _readMiyo() async {
    final raw = await _httpGet('$miyoReadUrl?t=${DateTime.now().millisecondsSinceEpoch}');
    final feedRoot = jsonDecode(raw);
    if (feedRoot is! Map) throw Exception('miyo feed missing');
    final feed = feedRoot['feed'];
    if (feed is! List) throw Exception('miyo feed missing');

    final items = <Map>[];
    for (final item in feed) {
      if (item is! Map || item['uid'] != miyoUid) continue;
      final image = item['image'] as String? ?? '';
      if (!image.startsWith(miyoImagePrefix)) continue;
      items.add(item);
    }
    items.sort(
      (a, b) => ((b['ts'] as num? ?? 0).toInt())
          .compareTo((a['ts'] as num? ?? 0).toInt()),
    );
    Map<String, dynamic>? merged;
    for (final item in items) {
      try {
        final root = _decodeMiyoImage(item['image'] as String);
        if (root == null || !_hasAccounts(root)) continue;
        if (merged == null) {
          merged = root;
        } else {
          _mergeRootInto(merged, root);
        }
      } catch (_) {}
    }
    if (merged != null) return merged;
    throw Exception('miyo 云备份帖不存在');
  }

  static void _mergeRootInto(Map<String, dynamic> dst, Map<String, dynamic> src) {
    final dstAccounts = _accounts(dst);
    for (final entry in _accounts(src).entries) {
      dstAccounts.putIfAbsent(entry.key, () => entry.value);
    }
    dst['accounts'] = dstAccounts;
    _mergeMissing(dst, src, 'phones');
    _mergeMissing(dst, src, 'deviceCodes');
  }

  Future<Map<String, dynamic>?> _readJson(String url, int timeoutMs) async {
    final raw = await _httpGet('$url&t=${DateTime.now().millisecondsSinceEpoch}',
        timeoutMs: timeoutMs);
    final root = _extractObject(raw);
    if (root == null || !_hasAccounts(root)) {
      throw Exception('json root bad');
    }
    return root;
  }

  // ---------------------------------------------------------------- 写入

  Future<void> writeRoot(Map<String, dynamic> root) async {
    final safe = _stripExtras(root);
    // 写回前把云端（全部主桶备份帖 / 本机最近备份）里当前 root 缺失的账号
    // 合并回来，避免慢桶晚返回时把其他账号或新注册账号覆盖丢失。
    try {
      final cloud = await _readMiyo();
      if (cloud != null) _mergeRootInto(safe, _stripExtras(cloud));
    } catch (_) {}
    try {
      final backup = _localBackup();
      if (_hasAccounts(backup)) _mergeRootInto(safe, _stripExtras(backup));
    } catch (_) {}
    _saveLocalBackup(safe);
    _remember(safe);

    try {
      await _writeMiyo(safe);
      return;
    } catch (_) {}

    // 主桶失败时三个备用桶并行写，谁先成功就返回。
    final writeTargets = [_readUrlAlt, _readUrl, _readUrlAltOld];
    final body = jsonEncode(safe);
    final completer = Completer<void>();
    var failed = 0;
    Object? lastError;
    for (final url in writeTargets) {
      _httpPutJson(url, body).then(
        (_) {
          if (!completer.isCompleted) completer.complete();
        },
        onError: (Object error) {
          failed++;
          lastError = error;
          if (failed == writeTargets.length && !completer.isCompleted) {
            completer.completeError(lastError!);
          }
        },
      );
    }
    await completer.future;
  }

  Future<void> _writeMiyo(Map<String, dynamic> root) async {
    final payload = base64.encode(utf8.encode(jsonEncode(root)));
    final svg = '<svg xmlns="http://www.w3.org/2000/svg" width="1" '
        'height="1"><!--$payload--></svg>';
    final image = miyoImagePrefix + base64.encode(utf8.encode(svg));
    final body = jsonEncode({
      'uid': miyoUid,
      'nick': 'YUMI 云同步',
      'text': '系统云备份，请勿删除',
      'image': image,
      'emoji': '',
    });
    final previousId = _postId;
    String resp;
    try {
      resp = await _httpPostJson(miyoWriteUrl, body);
    } on HttpException catch (error) {
      // miyo feed 有体积上限，旧备份帖堆积后新帖会返回 413 Payload Too Large。
      // 删除全部旧备份帖腾出空间后重试一次（新 root 已合并全部账号）。
      if (!'$error'.contains('413')) rethrow;
      await _deleteOldMiyoPosts(null);
      resp = await _httpPostJson(miyoWriteUrl, body);
    }
    String? newId;
    try {
      final decoded = jsonDecode(resp);
      if (decoded is Map) {
        final post = decoded['post'];
        if (post is Map) newId = post['id'] as String?;
      }
    } catch (_) {}
    if (newId != null && newId.isNotEmpty) _postId = newId;

    // 清旧帖不阻塞登录/保存返回。
    if (!_swept) {
      _swept = true;
      if (newId != null && newId.isNotEmpty) {
        unawaited(_deleteOldMiyoPosts(newId));
      }
    } else if (previousId != null && previousId != newId) {
      unawaited(_deleteOldPost(previousId));
    }
  }

  Future<void> _deleteOldMiyoPosts(String? keepId) async {
    try {
      final raw = await _httpGet('$miyoReadUrl?t=${DateTime.now().millisecondsSinceEpoch}');
      final feedRoot = jsonDecode(raw);
      if (feedRoot is! Map) return;
      final feed = feedRoot['feed'];
      if (feed is! List) return;
      for (final item in feed) {
        if (item is! Map || item['uid'] != miyoUid) continue;
        final id = item['id'] as String? ?? '';
        if (id.isEmpty) continue;
        if (keepId != null && keepId.isNotEmpty && id == keepId) continue;
        await _deleteOldPost(id);
      }
    } catch (_) {}
  }

  Future<void> _deleteOldPost(String oldId) async {
    try {
      await _httpPostJson(
        miyoDeleteUrl,
        jsonEncode({'uid': miyoUid, 'id': oldId}),
      );
    } catch (_) {}
  }

  // ---------------------------------------------------------------- 工具

  static Map<String, dynamic> _accounts(Map<String, dynamic> root) {
    var a = root['accounts'];
    if (a is! Map) {
      a = <String, dynamic>{};
      root['accounts'] = a;
    }
    return Map<String, dynamic>.from(a);
  }

  static bool _hasAccounts(Map<String, dynamic> root) {
    final a = root['accounts'];
    return a is Map && a.isNotEmpty;
  }

  static int _rootUpdated(Map<String, dynamic> root) {
    var ts = 0;
    final a = root['accounts'];
    if (a is Map) {
      for (final entry in a.entries) {
        final v = entry.value;
        if (v is Map) {
          final u = (v['updated'] as num? ?? 0).toInt();
          if (u > ts) ts = u;
        }
      }
    }
    return ts;
  }

  static void _mergeMissing(
    Map<String, dynamic> root,
    Map<String, dynamic> backup,
    String key,
  ) {
    final dst = root[key];
    final src = backup[key];
    if (dst is! Map || src is! Map) return;
    for (final entry in src.entries) {
      dst.putIfAbsent(entry.key, () => entry.value);
    }
  }

  /// 清理旧格式明文昵称 / 收藏 / 歌单 / 头像，桶里只留密文。
  static Map<String, dynamic> _stripExtras(Map<String, dynamic> root) {
    final accounts = _accounts(root);
    for (final entry in accounts.entries) {
      final a = entry.value;
      if (a is! Map) continue;
      a.remove('fav');
      a.remove('playlists');
      a.remove('nick');
      a.remove('avatar');
    }
    root['accounts'] = accounts;
    return root;
  }

  static Map<String, dynamic>? _decodeMiyoImage(String image) {
    final svgB64 = image.substring(miyoImagePrefix.length);
    final svg = utf8.decode(base64.decode(svgB64));
    final start = svg.indexOf('<!--');
    final end = svg.indexOf('-->', start + 4);
    if (start < 0 || end < 0) throw Exception('miyo svg payload missing');
    final payload = svg
        .substring(start + 4, end)
        .replaceAll('\n', '')
        .replaceAll('\r', '')
        .trim();
    return _extractObject(utf8.decode(base64.decode(payload)));
  }

  static Map<String, dynamic>? _extractObject(String raw) {
    final start = raw.indexOf('{');
    final end = raw.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    try {
      final decoded = jsonDecode(raw.substring(start, end + 1));
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  Future<String> _httpGet(String url, {int timeoutMs = 6500}) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 4);
    try {
      final req = await client.getUrl(Uri.parse(url));
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final resp = await req.close().timeout(Duration(milliseconds: timeoutMs));
      final body = await resp
          .transform(utf8.decoder)
          .join()
          .timeout(Duration(milliseconds: timeoutMs));
      if (resp.statusCode >= 400) {
        throw HttpException('HTTP ${resp.statusCode}');
      }
      return body;
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _httpPostJson(String url, String body,
      {int timeoutMs = 15000}) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 4);
    try {
      final req = await client.postUrl(Uri.parse(url));
      req.headers.contentType = ContentType.json;
      req.write(body);
      final resp = await req.close().timeout(Duration(milliseconds: timeoutMs));
      final text = await resp
          .transform(utf8.decoder)
          .join()
          .timeout(Duration(milliseconds: timeoutMs));
      if (resp.statusCode >= 400) throw HttpException('HTTP ${resp.statusCode}');
      return text;
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _httpPutJson(String url, String body,
      {int timeoutMs = 15000}) async {
    Object? last;
    for (var i = 0; i < 2; i++) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 4);
      try {
        final req = await client.putUrl(Uri.parse(url));
        req.headers.contentType = ContentType.json;
        req.write(body);
        final resp = await req.close().timeout(Duration(milliseconds: timeoutMs));
        final text = await resp
            .transform(utf8.decoder)
            .join()
            .timeout(Duration(milliseconds: timeoutMs));
        if (resp.statusCode >= 400) throw HttpException('HTTP ${resp.statusCode}');
        return text;
      } catch (error) {
        last = error;
        if (i == 0) await Future.delayed(const Duration(milliseconds: 300));
      } finally {
        client.close(force: true);
      }
    }
    throw last ?? Exception('cloud put failed');
  }
}
