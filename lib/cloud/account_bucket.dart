import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

/// YUMI 统一账号桶读写 —— Moibox 自建账号桶（Cloudflare 隧道）。
///
/// 主桶：https://cloud.yokois.top/api/yumi/root
/// 所有快照本身已用密码派生的 AES 加密，桶内只放账号 ID、盐、哈希与密文。

const moiboxAccountBase = 'https://cloud.yokois.top';
const moiboxRootUrl = '$moiboxAccountBase/api/yumi/root';
const moiboxHealthUrl = '$moiboxAccountBase/healthz';
const _moiboxKey = 'ym_acct_6d2f9b71c4e8a053f1d7b2c9';

const _guardPrefs = 'yumi_cloud_guard';
const _guardKeyLastRoot = 'last_good_root';
const _guardKeyRev = 'moibox_rev';
const _guardKeyServer = 'moibox_server';

class _BucketSnapshot {
  _BucketSnapshot(this.root, this.rev);

  final Map<String, dynamic> root;
  final int rev;
}

class _BucketConflict implements Exception {
  _BucketConflict(this.rev, this.root);

  final int rev;
  final Map<String, dynamic>? root;

  @override
  String toString() => 'BucketConflict(rev=$rev)';
}

class AccountBucket {
  AccountBucket(this.prefs);

  final SharedPreferences prefs;

  static const _cacheTtl = Duration(seconds: 5);

  Map<String, dynamic>? _cachedRoot;
  DateTime? _cachedAt;
  int? _cachedRev;
  Future<Map<String, dynamic>>? _inflight;

  static Map<String, dynamic> _copyRoot(Map<String, dynamic> root) =>
      jsonDecode(jsonEncode(root)) as Map<String, dynamic>;

  int? _persistedRev() => prefs.getInt('$_guardPrefs.$_guardKeyRev');

  void _remember(Map<String, dynamic> root, int rev) {
    _cachedRoot = _copyRoot(root);
    _cachedAt = DateTime.now();
    _cachedRev = rev;
    prefs.setInt('$_guardPrefs.$_guardKeyRev', rev);
    prefs.setString('$_guardPrefs.$_guardKeyServer', moiboxAccountBase);
  }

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
        _cachedRev ??= _persistedRev();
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
      return _copyRoot(await inflight);
    }
    final future = _fetchRoot().then((snap) => snap.root);
    _inflight = future;
    try {
      final root = await future;
      return _copyRoot(root);
    } finally {
      if (identical(_inflight, future)) _inflight = null;
    }
  }

  Future<_BucketSnapshot> _fetchRoot() async {
    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final raw = await _httpGet(
          '$moiboxRootUrl?t=${DateTime.now().millisecondsSinceEpoch}',
          timeoutMs: 20000,
        );
        dynamic decoded;
        try {
          decoded = jsonDecode(raw);
        } catch (_) {
          throw HttpException('账号桶响应不是有效 JSON');
        }
        if (decoded is! Map) throw HttpException('账号桶响应格式错误');
        if (decoded['ok'] != true) {
          final err = decoded['error']?.toString() ?? '读取失败';
          throw HttpException('账号桶读取失败：$err');
        }
        final rootRaw = decoded['root'];
        if (rootRaw is! Map) throw HttpException('账号桶缺少 root');
        final root = Map<String, dynamic>.from(rootRaw);
        if (!_hasAccounts(root)) throw HttpException('云端账号桶为空');
        _stripExtras(root);
        final rev = (decoded['rev'] as num? ?? 0).toInt();
        _saveLocalBackup(root);
        _remember(root, rev);
        return _BucketSnapshot(root, rev);
      } catch (error) {
        lastError = error;
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 700));
        }
      }
    }
    throw lastError ?? HttpException('读取账号桶失败');
  }

  // ---------------------------------------------------------------- 写入

  Future<void> writeRoot(Map<String, dynamic> root) async {
    final safe = _stripExtras(root);
    try {
      final backup = _localBackup();
      if (_hasAccounts(backup)) {
        _mergeRootInto(safe, _stripExtras(backup), preferIncoming: false);
      }
    } catch (_) {}

    var current = _copyRoot(safe);
    var rev = _cachedRev ?? _persistedRev();

    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        if (rev == null) {
          final fetched = await _fetchRoot();
          _mergeRootInto(current, fetched.root, preferIncoming: true);
          rev = fetched.rev;
        }
        final body = jsonEncode(current);
        final resp = await _httpPutJson(
          moiboxRootUrl,
          body,
          rev: rev,
        );
        var newRev = rev + 1;
        try {
          final decoded = jsonDecode(resp);
          if (decoded is Map && decoded['rev'] is num) {
            newRev = (decoded['rev'] as num).toInt();
          }
        } catch (_) {}
        _stripExtras(current);
        _saveLocalBackup(current);
        _remember(current, newRev);
        return;
      } on _BucketConflict catch (conflict) {
        // 其他设备已写入新版本：以服务端最新 root 为底，合并本机改动后重试。
        rev = conflict.rev;
        final serverRoot = conflict.root;
        if (serverRoot != null && _hasAccounts(serverRoot)) {
          _stripExtras(serverRoot);
          final merged = _mergeRootsPreferNewer(current, serverRoot);
          current = merged;
          _remember(merged, conflict.rev);
        } else {
          _cachedRev = conflict.rev;
        }
        if (attempt == 2) {
          throw HttpException('账号桶版本冲突，请稍后重试');
        }
      }
    }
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

  static int _accountUpdated(dynamic a) {
    if (a is! Map) return 0;
    final u = a['updated'];
    return u is num ? u.toInt() : 0;
  }

  static void _mergeMissing(
    Map<String, dynamic> dst,
    Map<String, dynamic> src,
    String key,
  ) {
    final srcMap = src[key];
    if (srcMap is! Map) return;
    var dstMap = dst[key];
    if (dstMap is! Map) {
      dstMap = <String, dynamic>{};
      dst[key] = dstMap;
    }
    for (final entry in srcMap.entries) {
      dstMap.putIfAbsent(entry.key, () => entry.value);
    }
  }

  /// 合并两个 root。accounts 按 [preferIncoming] 处理重复键：
  /// - [preferIncoming] 为 true 时，同一账号比较 updated，较新者胜出，相同则保留 incoming；
  /// - 为 false 时只补齐缺失账号，不覆盖 incoming 已有账号。
  static void _mergeRootInto(
    Map<String, dynamic> dst,
    Map<String, dynamic> src, {
    bool preferIncoming = false,
  }) {
    final dstAccounts = _accounts(dst);
    final srcAccounts = _accounts(src);
    for (final entry in srcAccounts.entries) {
      if (!dstAccounts.containsKey(entry.key)) {
        dstAccounts[entry.key] = entry.value;
        continue;
      }
      if (preferIncoming) {
        final dstTs = _accountUpdated(dstAccounts[entry.key]);
        final srcTs = _accountUpdated(entry.value);
        if (srcTs > dstTs) {
          dstAccounts[entry.key] = entry.value;
        }
      }
    }
    dst['accounts'] = dstAccounts;
    _mergeMissing(dst, src, 'phones');
    _mergeMissing(dst, src, 'deviceCodes');
  }

  /// 冲突重试时的合并：服务端 root 为底，本机账号更新时间不早于服务端时保留本机。
  static Map<String, dynamic> _mergeRootsPreferNewer(
    Map<String, dynamic> local,
    Map<String, dynamic> server,
  ) {
    final out = _copyRoot(server);
    final outAccounts = _accounts(out);
    for (final entry in _accounts(local).entries) {
      final cur = outAccounts[entry.key];
      if (cur == null) {
        outAccounts[entry.key] = entry.value;
      } else {
        final localTs = _accountUpdated(entry.value);
        final serverTs = _accountUpdated(cur);
        if (localTs >= serverTs) outAccounts[entry.key] = entry.value;
      }
    }
    out['accounts'] = outAccounts;
    _mergeMissing(out, local, 'phones');
    _mergeMissing(out, local, 'deviceCodes');
    return out;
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

  Future<String> _httpGet(String url, {int timeoutMs = 20000}) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6);
    try {
      final req = await client.getUrl(Uri.parse(url));
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      req.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final resp = await req.close().timeout(Duration(milliseconds: timeoutMs));
      final body = await resp
          .transform(utf8.decoder)
          .join()
          .timeout(Duration(milliseconds: timeoutMs));
      if (resp.statusCode >= 400) {
        String detail = '';
        try {
          final parsed = jsonDecode(body);
          if (parsed is Map && parsed['error'] != null) {
            detail = ' ${parsed['error']}';
          }
        } catch (_) {}
        throw HttpException('HTTP ${resp.statusCode}$detail');
      }
      return body;
    } on TimeoutException {
      throw HttpException('连接 Moibox 账号桶超时');
    } on SocketException catch (error) {
      throw HttpException('连接 Moibox 账号桶失败：${error.message}');
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _httpPutJson(
    String url,
    String body, {
    required int rev,
    int timeoutMs = 25000,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6);
    try {
      final bytes = utf8.encode(body);
      final req = await client.putUrl(Uri.parse(url));
      req.headers.contentType = ContentType.json;
      req.headers.set('X-Yumi-Key', _moiboxKey);
      req.headers.set('X-Base-Rev', '$rev');
      req.contentLength = bytes.length;
      req.add(bytes);
      final resp = await req.close().timeout(Duration(milliseconds: timeoutMs));
      final text = await resp
          .transform(utf8.decoder)
          .join()
          .timeout(Duration(milliseconds: timeoutMs));
      if (resp.statusCode == 409) {
        int serverRev = 0;
        Map<String, dynamic>? root;
        try {
          final parsed = jsonDecode(text);
          if (parsed is Map) {
            serverRev = (parsed['rev'] as num? ?? 0).toInt();
            final r = parsed['root'];
            if (r is Map) root = Map<String, dynamic>.from(r);
          }
        } catch (_) {}
        throw _BucketConflict(serverRev, root);
      }
      if (resp.statusCode >= 400) {
        String detail = '';
        try {
          final parsed = jsonDecode(text);
          if (parsed is Map && parsed['error'] != null) {
            detail = ' ${parsed['error']}';
          }
        } catch (_) {}
        throw HttpException('HTTP ${resp.statusCode}$detail');
      }
      return text;
    } on TimeoutException {
      throw HttpException('上传 Moibox 账号桶超时');
    } on SocketException catch (error) {
      throw HttpException('连接 Moibox 账号桶失败：${error.message}');
    } finally {
      client.close(force: true);
    }
  }
}