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
const _guardKeySwept = 'miyo_swept_v436';

class AccountBucket {
  AccountBucket(this.prefs);

  final SharedPreferences prefs;

  String? get _postId => prefs.getString('$_guardPrefs.$_guardKeyPost');
  set _postId(String? id) {
    if (id == null) {
      prefs.remove('$_guardPrefs.$_guardKeyPost');
    } else {
      prefs.setString('$_guardPrefs.$_guardKeyPost', id);
    }
  }

  bool get _swept => prefs.getBool('$_guardPrefs.$_guardKeySwept') ?? true;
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

  Future<Map<String, dynamic>> readRoot() async {
    Map<String, dynamic>? root;
    Object? httpError;
    try {
      root = await _readParallel();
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

  Future<Map<String, dynamic>> _readParallel() async {
    final futures = <Future<Map<String, dynamic>?>>[
      _readMiyo().catchError((_) => null),
      _readJson(_readUrl, 20000).catchError((_) => null),
      _readJson(_readUrlAlt, 25000).catchError((_) => null),
      _readJson(_readUrlAltOld, 25000).catchError((_) => null),
    ];
    final results = await Future.wait(futures);
    final roots = <Map<String, dynamic>>[
      for (final r in results)
        if (r != null && _hasAccounts(r)) r,
    ];
    if (roots.isEmpty) throw Exception('cloud root empty');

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

  Future<Map<String, dynamic>?> _readMiyo() async {
    final raw = await _httpGet('$miyoReadUrl?t=${DateTime.now().millisecondsSinceEpoch}');
    final feedRoot = jsonDecode(raw);
    if (feedRoot is! Map) throw Exception('miyo feed missing');
    final feed = feedRoot['feed'];
    if (feed is! List) throw Exception('miyo feed missing');

    var beforeTs = double.maxFinite;
    for (var attempt = 0; attempt < feed.length; attempt++) {
      String? bestImage;
      var bestTs = -1;
      for (final item in feed) {
        if (item is! Map) continue;
        if (item['uid'] != miyoUid) continue;
        final image = item['image'] as String? ?? '';
        if (!image.startsWith(miyoImagePrefix)) continue;
        final ts = (item['ts'] as num? ?? 0).toInt();
        if (ts >= beforeTs) continue;
        if (ts > bestTs) {
          bestTs = ts;
          bestImage = image;
        }
      }
      if (bestImage == null) break;
      try {
        final root = _decodeMiyoImage(bestImage);
        if (root != null && _hasAccounts(root)) return root;
      } catch (_) {}
      beforeTs = bestTs.toDouble();
    }
    throw Exception('miyo 云备份帖不存在');
  }

  Future<Map<String, dynamic>?> _readJson(String url, int timeoutMs) async {
    String raw;
    try {
      raw = await _httpGet('$url&t=${DateTime.now().millisecondsSinceEpoch}',
          timeoutMs: timeoutMs);
    } catch (_) {
      raw = await _httpGet(url, timeoutMs: timeoutMs);
    }
    final root = _extractObject(raw);
    if (root == null || !_hasAccounts(root)) {
      throw Exception('json root bad');
    }
    return root;
  }

  // ---------------------------------------------------------------- 写入

  Future<void> writeRoot(Map<String, dynamic> root) async {
    final safe = _stripExtras(root);
    await _mergeLatestMiyoAccounts(safe);
    _saveLocalBackup(safe);

    try {
      await _writeMiyo(safe);
      _saveLocalBackup(safe);
      return;
    } catch (_) {}

    final writeTargets = [_readUrlAlt, _readUrl, _readUrlAltOld];
    Object? lastError;
    for (final url in writeTargets) {
      try {
        await _httpPutJson(url, jsonEncode(safe));
        _saveLocalBackup(safe);
        return;
      } catch (error) {
        lastError = error;
      }
    }
    throw lastError ?? Exception('cloud write failed');
  }

  Future<void> _mergeLatestMiyoAccounts(Map<String, dynamic> root) async {
    try {
      final latest = await _readMiyo();
      if (latest == null || !_hasAccounts(latest)) return;
      final dst = _accounts(root);
      final src = _accounts(latest);
      for (final entry in src.entries) {
        dst.putIfAbsent(entry.key, () => entry.value);
      }
      _mergeMissing(root, latest, 'phones');
      _mergeMissing(root, latest, 'deviceCodes');
      root['accounts'] = dst;
    } catch (_) {}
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
    final resp = await _httpPostJson(miyoWriteUrl, body);
    String? newId;
    try {
      final decoded = jsonDecode(resp);
      if (decoded is Map) {
        final post = decoded['post'];
        if (post is Map) newId = post['id'] as String?;
      }
    } catch (_) {}
    if (newId != null && newId.isNotEmpty) _postId = newId;

    if (!_swept) {
      await _deleteOldMiyoPosts(newId);
      _swept = true;
    } else {
      final oldId = _postId;
      if (oldId != null && oldId != newId) await _deleteOldPost(oldId);
    }
  }

  Future<void> _deleteOldMiyoPosts(String? keepId) async {
    if (keepId == null || keepId.isEmpty) return;
    try {
      final raw = await _httpGet('$miyoReadUrl?t=${DateTime.now().millisecondsSinceEpoch}');
      final feedRoot = jsonDecode(raw);
      if (feedRoot is! Map) return;
      final feed = feedRoot['feed'];
      if (feed is! List) return;
      for (final item in feed) {
        if (item is! Map || item['uid'] != miyoUid) continue;
        final id = item['id'] as String? ?? '';
        if (id.isEmpty || id == keepId) continue;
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

  Future<String> _httpGet(String url, {int timeoutMs = 20000}) async {
    Object? last;
    for (var i = 0; i < 2; i++) {
      try {
        final client = HttpClient();
        try {
          final req = await client.getUrl(Uri.parse(url));
          req.headers.set(HttpHeaders.acceptHeader, 'application/json');
          final resp = await req.close().timeout(Duration(milliseconds: timeoutMs));
          final body = await resp.transform(utf8.decoder).join();
          if (resp.statusCode >= 400) {
            throw HttpException('HTTP ${resp.statusCode}');
          }
          return body;
        } finally {
          client.close(force: true);
        }
      } catch (error) {
        last = error;
        if (i == 0) await Future.delayed(const Duration(milliseconds: 400));
      }
    }
    throw last ?? Exception('cloud get failed');
  }

  Future<String> _httpPostJson(String url, String body,
      {int timeoutMs = 30000}) async {
    final client = HttpClient();
    try {
      final req = await client.postUrl(Uri.parse(url));
      req.headers.contentType = ContentType.json;
      req.write(body);
      final resp = await req.close().timeout(Duration(milliseconds: timeoutMs));
      final text = await resp.transform(utf8.decoder).join();
      if (resp.statusCode >= 400) throw HttpException('HTTP ${resp.statusCode}');
      return text;
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _httpPutJson(String url, String body,
      {int timeoutMs = 90000}) async {
    Object? last;
    for (var i = 0; i < 3; i++) {
      try {
        final client = HttpClient();
        try {
          final req = await client.putUrl(Uri.parse(url));
          req.headers.contentType = ContentType.json;
          req.write(body);
          final resp = await req.close().timeout(Duration(milliseconds: timeoutMs));
          final text = await resp.transform(utf8.decoder).join();
          if (resp.statusCode >= 400) throw HttpException('HTTP ${resp.statusCode}');
          return text;
        } finally {
          client.close(force: true);
        }
      } catch (error) {
        last = error;
        if (i < 2) await Future.delayed(Duration(milliseconds: 500 * (i + 1)));
      }
    }
    throw last ?? Exception('cloud put failed');
  }
}
