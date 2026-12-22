import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../webdav_sync_data.dart';
import 'account_bucket.dart';
import 'account_crypto.dart';

/// 云账号会话。对齐 YUMI 桶：8 位数字 ID + 密码，可绑 11 位手机号登录；
/// 找回密码仅限本机登录过该账号的设备（设备识别码绑定）。

const _packageName = 'com.yumi.nix';
const _prefUser = 'yumi_account.user';
const _prefNick = 'yumi_account.nick';
const _prefPhone = 'yumi_account.phone';
const _prefPwd = 'yumi_account.pwd';
const _prefDeviceId = 'yumi_device.id';

const statusOk = 'ok';
const statusNoAccount = 'no_account';
const statusBadPassword = 'bad_password';
const statusNetwork = 'network';
const statusCorrupt = 'corrupt';
const statusDeviceUnknown = 'device_unknown';
const statusInvalidPhone = 'invalid_phone';

const _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

class AccountResult {
  AccountResult({
    this.status = statusNetwork,
    this.message = '',
    this.id = '',
    this.nick = '',
    this.phoneMask = '',
    this.deviceOk = false,
    this.snapshot,
  });

  String status;
  String message;
  String id;
  String nick;
  String phoneMask;
  bool deviceOk;
  Map<String, dynamic>? snapshot;

  bool get isOk => status == statusOk;
}

class CloudAccountSession extends ChangeNotifier {
  CloudAccountSession(this.prefs, {AccountBucket? bucket})
      : _bucket = bucket ?? AccountBucket(prefs);

  final SharedPreferences prefs;
  final AccountBucket _bucket;

  String? _userId;
  String? _nick;
  String? _phone;
  String? _password; // 仅内存持有，用于回写加密快照；退出即清除。

  String? get userId => _userId;
  String? get nick => _nick;
  String? get phone => _phone;
  bool get signedIn => _userId != null && _userId!.isNotEmpty;

  // ------------------------------------------------------------ 设备指纹

  String _deviceId() {
    var aid = prefs.getString(_prefDeviceId) ?? '';
    if (aid.isEmpty) {
      aid = randomHex(16);
      prefs.setString(_prefDeviceId, aid);
    }
    return aid;
  }

  String deviceKey() => sha256Hex('yumi-device:${_deviceId()}|$_packageName');

  String deviceRecoveryCode() {
    final dk = deviceKey();
    if (dk.isEmpty) return '';
    final h = sha256Hex('yumi-recover:$dk');
    final sb = StringBuffer();
    for (var i = 0; i < 8; i++) {
      final v = int.parse(h.substring(i * 2, i * 2 + 2), radix: 16);
      sb.write(_codeAlphabet[v % _codeAlphabet.length]);
    }
    return sb.toString();
  }

  static String randomHex(int bytes) {
    final rnd = Random.secure();
    return List<int>.generate(bytes, (_) => rnd.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  // ------------------------------------------------------------ 基础读取

  static Map<String, dynamic> _accounts(Map<String, dynamic> root) {
    var a = root['accounts'];
    if (a is! Map) {
      a = <String, dynamic>{};
      root['accounts'] = a;
    }
    return Map<String, dynamic>.from(a);
  }

  String _accountKey(String id) => sha256Hex('yumi-account-id:$id');

  Map<String, dynamic>? _findAccount(
    Map<String, dynamic> all,
    String id,
  ) {
    final direct = all[_accountKey(id)];
    if (direct is Map) return Map<String, dynamic>.from(direct);
    for (final entry in all.entries) {
      final x = entry.value;
      if (x is Map && x['id'] == id) return Map<String, dynamic>.from(x);
    }
    return null;
  }

  static String normalizePhone(String? raw) {
    if (raw == null) return '';
    var p = raw.replaceAll(' ', '').replaceAll('-', '').trim();
    if (p.startsWith('+86')) p = p.substring(3);
    if (p.startsWith('86') && p.length == 13) p = p.substring(2);
    return RegExp(r'^\d{11}$').hasMatch(p) ? p : '';
  }

  String _phoneKey(String phone) => sha256Hex('yumi-phone:$phone');

  static String maskPhone(String phone) {
    final p = normalizePhone(phone);
    if (p.length != 11) return '';
    return '${p.substring(0, 3)}****${p.substring(7)}';
  }

  String _findPhoneAccountId(Map<String, dynamic> root, String phone) {
    final phones = root['phones'];
    if (phones is! Map) return '';
    return phones[_phoneKey(phone)] as String? ?? '';
  }

  void _touchDevice(Map<String, dynamic> a, String dk) {
    if (dk.isEmpty) return;
    final old = a['devices'];
    final out = <String>[];
    if (old is List) {
      for (final x in old) {
        final s = x as String? ?? '';
        if (s.isNotEmpty && s != dk) out.add(s);
        if (out.length >= 23) break;
      }
    }
    out.add(dk);
    a['devices'] = out;
  }

  bool _deviceAllowed(Map<String, dynamic> a, String dk) {
    if (dk.isEmpty) return false;
    final ds = a['devices'];
    return ds is List && ds.contains(dk);
  }

  bool _deviceKnown(Map<String, dynamic> a, String uid) =>
      _deviceAllowed(a, deviceKey()) || _userId == uid;

  void _bindDeviceCode(
    Map<String, dynamic> root,
    String code,
    String dk,
    String uid,
  ) {
    final c = normalizeDeviceCode(code);
    if (c == null || c.isEmpty || dk.isEmpty || uid.isEmpty) return;
    var map = root['deviceCodes'];
    if (map is! Map) {
      map = <String, dynamic>{};
      root['deviceCodes'] = map;
    }
    var e = map[c];
    if (e is! Map) {
      e = <String, dynamic>{};
    } else {
      e = Map<String, dynamic>.from(e);
    }
    final owner = e['key'] as String? ?? '';
    if (owner.isNotEmpty && owner != dk) return; // 识别码碰撞，绝不串设备。
    e['key'] = dk;
    e['account'] = uid;
    final old = e['accounts'];
    final out = <String>[uid];
    if (old is List) {
      for (final x in old) {
        final s = x as String? ?? '';
        if (s.isNotEmpty && !out.contains(s)) out.add(s);
        if (out.length >= 8) break;
      }
    }
    e['accounts'] = out;
    e['updated'] = DateTime.now().millisecondsSinceEpoch;
    map[c] = e;
  }

  static String? normalizeDeviceCode(String? raw) {
    if (raw == null) return null;
    final s = raw
        .toUpperCase()
        .replaceAll('-', '')
        .replaceAll(' ', '')
        .trim();
    return RegExp(r'^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{8}$').hasMatch(s)
        ? s
        : null;
  }

  String _newId(Map<String, dynamic> all) {
    final rnd = Random.secure();
    for (var i = 0; i < 200; i++) {
      final n = 10000000 + rnd.nextInt(90000000);
      final id = '$n';
      if (!all.containsKey(_accountKey(id))) return id;
    }
    var id = '${DateTime.now().millisecondsSinceEpoch}';
    id = id.substring(max(0, id.length - 8));
    while (all.containsKey(_accountKey(id))) {
      id = (int.parse(id) + 1).toString().padLeft(8, '0');
      if (id.length > 8) id = id.substring(id.length - 8);
    }
    return id;
  }

  // -------------------------------------------- 短剧快照命名空间（与 YUMI Music 共存）
  //
  // 统一账号桶里的加密快照是 YUMI Music 的格式（fav/recent/playlists/...）。
  // 短剧数据固定放在 `duanju` 子键里，读写时保留其它端（音乐）的字段；
  // 同时兼容 2.2.0 及之前直接写顶层 `schema/app/history/...` 的旧短剧快照。
  static const _dramaKey = 'duanju';
  static const _legacyApp = 'zhenguojian';
  static const _legacyDramaKeys = <String>[
    'schema',
    'app',
    'history',
    'favorites',
    'followStates',
    'reserved',
    'liked',
    'recentSearches',
    'meta',
    'updatedAt',
  ];

  static Map<String, dynamic>? _unwrapDrama(Map<String, dynamic>? raw) {
    if (raw == null) return null;
    final inner = raw[_dramaKey];
    if (inner is Map) return Map<String, dynamic>.from(inner);
    if (raw['schema'] == 1 && raw['app'] == _legacyApp) {
      return Map<String, dynamic>.from(raw);
    }
    return null;
  }

  static Map<String, dynamic> _packDrama(
    Map<String, dynamic>? existing,
    Map<String, dynamic> drama, {
    required String uid,
    required String nick,
  }) {
    final out = existing == null
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(existing);
    if (out['schema'] == 1 && out['app'] == _legacyApp) {
      for (final key in _legacyDramaKeys) {
        out.remove(key);
      }
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    out['id'] = uid;
    if (nick.isNotEmpty) out['nick'] = nick;
    out['updated'] = now;
    out[_dramaKey] = drama;
    return out;
  }

  // ------------------------------------------------------------ 对外接口

  /// 注册：昵称非空即可，重名允许；返回 8 位 ID。
  Future<AccountResult> register(
    String nick,
    String pwd,
    Map<String, dynamic> snapshot,
  ) async {
    final r = AccountResult();
    try {
      final n = nick.trim();
      if (n.isEmpty) {
        r.status = statusNetwork;
        r.message = '请输入昵称';
        return r;
      }
      if (pwd.length < 4) {
        r.status = statusNetwork;
        r.message = '密码至少 4 位';
        return r;
      }
      final root = await _bucket.readRoot();
      final all = _accounts(root);
      final id = _newId(all);
      final salt = newSalt();
      final a = <String, dynamic>{
        'id': id,
        'salt': salt,
        'pwd': hashPassword(pwd, salt),
        'created': DateTime.now().millisecondsSinceEpoch,
        'updated': DateTime.now().millisecondsSinceEpoch,
        'nickPub': n,
      };
      _touchDevice(a, deviceKey());
      final snap = Map<String, dynamic>.of(snapshot)
        ..['id'] = id
        ..['nick'] = n
        ..['updated'] = DateTime.now().millisecondsSinceEpoch;
      final envelope = _packDrama(null, snap, uid: id, nick: n);
      sealSnapshot(a, envelope, pwd, salt);
      all[_accountKey(id)] = a;
      _bindDeviceCode(root, deviceRecoveryCode(), deviceKey(), id);
      root['accounts'] = all;
      await _bucket.writeRoot(root);

      _persist(id: id, nick: n, phone: '', password: pwd);
      r.status = statusOk;
      r.id = id;
      r.nick = n;
      r.snapshot = snap;
      r.message = '注册成功，已随机发放 ID $id';
    } catch (e) {
      r.status = statusNetwork;
      r.message = _err(e);
    }
    return r;
  }

  /// 在给定 root 上校验账号密码并解出短剧快照。
  /// [fromCache] 为 true 时，任何未命中（账号缺失 / 密码不符 / 密文损坏）
  /// 都返回 null，由调用方回退到网络重新校验；为 false 时返回具体错误。
  AccountResult? _tryLogin(
    Map<String, dynamic> root,
    String raw,
    String pwd, {
    required bool fromCache,
  }) {
    final r = AccountResult();
    final all = _accounts(root);
    String uid;
    final byPhone = RegExp(r'^\d{11}$').hasMatch(raw);
    if (byPhone) {
      uid = _findPhoneAccountId(root, raw);
      if (uid.isEmpty) {
        if (fromCache) return null;
        r.status = statusNoAccount;
        r.message = '该手机号还没有绑定云账号';
        return r;
      }
    } else {
      if (!RegExp(r'^\d{8}$').hasMatch(raw)) {
        if (fromCache) return null;
        r.status = statusNoAccount;
        r.message = '请输入 8 位云账号 ID 或 11 位手机号';
        return r;
      }
      uid = raw;
    }
    final a = _findAccount(all, uid);
    if (a == null) {
      if (fromCache) return null;
      r.status = statusNoAccount;
      r.message = '云账号不存在';
      return r;
    }
    final salt = a['salt'] as String? ?? '';
    final saved = a['pwd'] as String? ?? '';
    if (salt.isEmpty ||
        saved.isEmpty ||
        saved != hashPassword(pwd, salt)) {
      if (fromCache) return null;
      r.status = statusBadPassword;
      r.message = '账号或密码不正确';
      return r;
    }
    final opened = openSnapshot(a, pwd);
    if (opened == null) {
      if (fromCache) return null;
      r.status = statusCorrupt;
      r.message = '云端数据校验失败，已阻止覆盖本机';
      return r;
    }
    final data = _unwrapDrama(opened) ?? <String, dynamic>{};
    data['id'] = uid;
    var nick = data['nick'] as String? ?? '';
    if (nick.isEmpty) nick = opened['nick'] as String? ?? a['nickPub'] as String? ?? uid;
    data['nick'] = nick;

    if (fromCache) {
      // 缓存登录：先返回，后台再拉最新 root 并补写设备指纹。
      unawaited(_warmAfterCache(uid));
    } else if (!_deviceKnown(a, uid)) {
      // 新设备指纹回写放到后台，不阻塞登录成功返回。
      try {
        _touchDevice(a, deviceKey());
        _bindDeviceCode(root, deviceRecoveryCode(), deviceKey(), uid);
        a['updated'] = DateTime.now().millisecondsSinceEpoch;
        all[_accountKey(uid)] = a;
        root['accounts'] = all;
        unawaited(_bucket.writeRoot(root).catchError((_) {}));
      } catch (_) {}
    }

    _persist(
      id: uid,
      nick: nick,
      phone: normalizePhone(a['phone'] as String? ?? ''),
      password: pwd,
    );
    r.status = statusOk;
    r.id = uid;
    r.nick = nick;
    r.phoneMask = maskPhone(_phoneOf(a));
    r.deviceOk = true;
    r.snapshot = data;
    r.message = '登录成功';
    return r;
  }

  Future<void> _warmAfterCache(String uid) async {
    try {
      final root = await _bucket.readRoot(fresh: true, full: true);
      final all = _accounts(root);
      final a = _findAccount(all, uid);
      if (a == null) return;
      if (!_deviceAllowed(a, deviceKey())) {
        _touchDevice(a, deviceKey());
        _bindDeviceCode(root, deviceRecoveryCode(), deviceKey(), uid);
        a['updated'] = DateTime.now().millisecondsSinceEpoch;
        all[_accountKey(uid)] = a;
        root['accounts'] = all;
        await _bucket.writeRoot(root);
      }
    } catch (_) {}
  }

  /// 登录：8 位 ID 或 11 位手机号 + 密码，返回解密后的云端快照。
  ///
  /// 先用本机持久化的上一份有效 root 做毫秒级校验（纯本地解密），
  /// 命中后立即返回并后台刷新云端 root；未命中才走网络四桶竞速。
  Future<AccountResult> login(String idOrPhone, String pwd) async {
    final raw = idOrPhone.trim();
    final cached = _bucket.cachedRoot();
    if (cached != null) {
      final quick = _tryLogin(cached, raw, pwd, fromCache: true);
      if (quick != null) return quick;
    }
    try {
      final root = await _bucket.readRoot(fresh: true, full: true);
      return _tryLogin(root, raw, pwd, fromCache: false)!;
    } catch (e) {
      final r = AccountResult();
      r.status = statusNetwork;
      r.message = _err(e);
      return r;
    }
  }

  /// 只读拉取，不写设备指纹、不碰云端 root。
  Future<AccountResult> pull(String idOrPhone, String pwd) async {
    final r = AccountResult();
    try {
      final raw = idOrPhone.trim();
      final root = await _bucket.readRoot(fresh: true, full: true);
      final all = _accounts(root);
      String uid;
      final byPhone = RegExp(r'^\d{11}$').hasMatch(raw);
      if (byPhone) {
        uid = _findPhoneAccountId(root, raw);
        if (uid.isEmpty) {
          r.status = statusNoAccount;
          r.message = '该手机号还没有绑定云账号';
          return r;
        }
      } else {
        if (!RegExp(r'^\d{8}$').hasMatch(raw)) {
          r.status = statusNoAccount;
          r.message = '请输入 8 位云账号 ID 或 11 位手机号';
          return r;
        }
        uid = raw;
      }
      final a = _findAccount(all, uid);
      if (a == null) {
        r.status = statusNoAccount;
        r.message = '云账号不存在';
        return r;
      }
      final salt = a['salt'] as String? ?? '';
      final saved = a['pwd'] as String? ?? '';
      if (salt.isEmpty ||
          saved.isEmpty ||
          saved != hashPassword(pwd, salt)) {
        r.status = statusBadPassword;
        r.message = '账号或密码不正确';
        return r;
      }
      final opened = openSnapshot(a, pwd);
      if (opened == null) {
        r.status = statusCorrupt;
        r.message = '云端数据校验失败';
        return r;
      }
      final nick = opened['nick'] as String? ??
          a['nickPub'] as String? ??
          uid;
      final data = _unwrapDrama(opened);
      r.status = statusOk;
      r.id = uid;
      r.nick = nick;
      r.phoneMask = maskPhone(_phoneOf(a));
      if (data == null) {
        // 统一账号桶里还没有短剧数据（或只有 YUMI Music 的数据）：视为远端为空。
        r.snapshot = null;
        r.message = '云端暂无短剧记录';
        return r;
      }
      data['id'] = uid;
      if ((data['nick'] as String? ?? '').isEmpty) data['nick'] = nick;
      r.snapshot = data;
      r.message = '已拉取云端快照';
    } catch (e) {
      r.status = statusNetwork;
      r.message = _err(e);
    }
    return r;
  }

  /// 查找可找回账号：只返回公开昵称 / 手机号掩码，不返回密文。
  Future<AccountResult> inspectRecoverable(String id) async {
    final r = AccountResult();
    try {
      final uid = id.trim();
      if (!RegExp(r'^\d{8}$').hasMatch(uid)) {
        r.status = statusNoAccount;
        r.message = '识别码必须是 8 位数字';
        return r;
      }
      final root = await _bucket.readRoot();
      final a = _findAccount(_accounts(root), uid);
      if (a == null) {
        r.status = statusNoAccount;
        r.message = '没有找到这个云账号';
        return r;
      }
      r.status = statusOk;
      r.id = uid;
      r.nick = a['nickPub'] as String? ?? '';
      r.phoneMask = a['phoneMask'] as String? ?? '';
      r.deviceOk = _deviceKnown(a, uid);
      r.message = r.deviceOk ? '本机登录过该账号，可以找回' : '本机没有该账号的登录记录';
    } catch (e) {
      r.status = statusNetwork;
      r.message = _err(e);
    }
    return r;
  }

  /// 按设备识别码查找关联账号。
  Future<AccountResult> findByDeviceCode(String rawCode) async {
    final r = AccountResult();
    try {
      final code = normalizeDeviceCode(rawCode);
      if (code == null) {
        r.status = statusNoAccount;
        r.message = '识别码格式不对，应为 8 位字母数字';
        return r;
      }
      if (code == deviceRecoveryCode()) {
        try {
          await bindCurrentDeviceCode();
        } catch (_) {}
      }
      final root = await _bucket.readRoot();
      final map = root['deviceCodes'];
      dynamic e = map is Map ? map[code] : null;
      if (e is! Map) {
        r.status = statusNoAccount;
        r.message = '这个识别码还没有关联账号，请先用该设备登录一次';
        return r;
      }
      var uid = e['account'] as String? ?? '';
      if (uid.length != 8) {
        final list = e['accounts'];
        uid = list is List && list.isNotEmpty ? list.first as String? ?? '' : '';
      }
      final a = _findAccount(_accounts(root), uid);
      if (a == null) {
        r.status = statusNoAccount;
        r.message = '识别码对应的云账号不存在';
        return r;
      }
      final dk = deviceKey();
      r.status = statusOk;
      r.id = uid;
      r.nick = a['nickPub'] as String? ?? '';
      r.phoneMask = a['phoneMask'] as String? ?? '';
      r.deviceOk = (dk.isNotEmpty && dk == e['key']) || _deviceKnown(a, uid);
      r.message = r.deviceOk ? '已找到账号，本机登录过该账号，可以找回' : '已找到账号，但本机没有登录过，不能找回';
    } catch (e) {
      r.status = statusNetwork;
      r.message = _err(e);
    }
    return r;
  }

  /// 登录过的设备重置密码：用本机快照重新加密，旧密码随即失效。
  Future<AccountResult> recover(
    String id,
    String newPwd,
    Map<String, dynamic> snapshot,
  ) async {
    final r = AccountResult();
    try {
      final uid = id.trim();
      if (!RegExp(r'^\d{8}$').hasMatch(uid)) {
        r.status = statusNoAccount;
        r.message = '识别码必须是 8 位数字';
        return r;
      }
      if (newPwd.length < 4) {
        r.status = statusBadPassword;
        r.message = '新密码至少 4 位';
        return r;
      }
      final root = await _bucket.readRoot();
      final all = _accounts(root);
      final a = _findAccount(all, uid);
      if (a == null) {
        r.status = statusNoAccount;
        r.message = '没有找到这个云账号';
        return r;
      }
      if (!_deviceKnown(a, uid)) {
        r.status = statusDeviceUnknown;
        r.message = '这台设备没有登录过该账号，不能找回';
        return r;
      }
      if (snapshot.isEmpty) {
        r.status = statusCorrupt;
        r.message = '本机没有该账号的本地快照，暂不能找回';
        return r;
      }
      var nick = snapshot['nick'] as String? ?? '';
      if (nick.isEmpty) nick = a['nickPub'] as String? ?? uid;
      snapshot['id'] = uid;
      snapshot['nick'] = nick;
      a['nickPub'] = nick;
      snapshot['updated'] = DateTime.now().millisecondsSinceEpoch;
      final salt = newSalt();
      a['salt'] = salt;
      a['pwd'] = hashPassword(newPwd, salt);
      a['updated'] = DateTime.now().millisecondsSinceEpoch;
      // 找回密码拿不到旧密码，无法解出旧的音乐密文，只能重建含短剧数据的信封。
      final envelope = _packDrama(null, snapshot, uid: uid, nick: nick);
      sealSnapshot(a, envelope, newPwd, salt);
      _bindDeviceCode(root, deviceRecoveryCode(), deviceKey(), uid);
      all[_accountKey(uid)] = a;
      root['accounts'] = all;
      await _bucket.writeRoot(root);

      _persist(id: uid, nick: nick, phone: normalizePhone(_phoneOf(a)), password: newPwd);
      r.status = statusOk;
      r.id = uid;
      r.nick = nick;
      r.snapshot = snapshot;
      r.deviceOk = true;
      r.message = '密码已重置，账号已找回';
    } catch (e) {
      r.status = statusNetwork;
      r.message = _err(e);
    }
    return r;
  }

  /// 把本机合并后的快照重新加密写回当前账号（密码仅内存持有）。
  Future<AccountResult> saveSnapshot(Map<String, dynamic> snapshot) async {
    final r = AccountResult();
    final uid = _userId;
    final pwd = _password;
    if (uid == null || uid.isEmpty || pwd == null) {
      r.status = statusNoAccount;
      r.message = '请先登录';
      return r;
    }
    try {
      final root = await _bucket.readRoot(full: true);
      final all = _accounts(root);
      final a = _findAccount(all, uid);
      if (a == null) {
        r.status = statusNoAccount;
        r.message = '云账号不存在';
        return r;
      }
      final salt = a['salt'] as String? ?? '';
      final now = DateTime.now().millisecondsSinceEpoch;
      snapshot['id'] = uid;
      snapshot['updated'] = now;
      // 先解开账号现有快照，保留 YUMI Music 写入的字段，再把短剧数据放进
      // `duanju` 子键，避免整包覆盖导致音乐端数据丢失或短剧端读不懂。
      final existing = openSnapshot(a, pwd);
      if (existing == null && (a['enc'] == 1 || a['payload'] != null)) {
        r.status = statusCorrupt;
        r.message = '云端数据校验失败，请重新登录后再同步';
        return r;
      }
      // 拉取与写回之间其他设备可能已更新播放进度：写回前再和云端最新
      // 短剧快照合并一次，避免本机旧进度覆盖另一台设备的较新进度。
      var outgoing = snapshot;
      final remoteDrama = _unwrapDrama(existing);
      if (remoteDrama != null) {
        try {
          final localSync = SyncSnapshot.decode(jsonEncode(snapshot));
          final remoteSync = SyncSnapshot.decode(jsonEncode(remoteDrama));
          final mergedSync = mergeSyncSnapshots(localSync, remoteSync).merged;
          final decoded = jsonDecode(mergedSync.encode());
          if (decoded is Map) {
            outgoing = Map<String, dynamic>.from(decoded);
            outgoing['id'] = uid;
            if ((outgoing['nick'] as String? ?? '').isEmpty) {
              outgoing['nick'] = _nick ?? '';
            }
          }
        } catch (_) {}
      }
      final merged = _packDrama(
        existing,
        outgoing,
        uid: uid,
        nick: _nick ?? '',
      );
      sealSnapshot(a, merged, pwd, salt);
      a['updated'] = now;
      all[_accountKey(uid)] = a;
      root['accounts'] = all;
      await _bucket.writeRoot(root);
      r.status = statusOk;
      r.id = uid;
      r.nick = _nick ?? '';
      r.snapshot = snapshot;
      r.message = '快照已上云';
    } catch (e) {
      r.status = statusNetwork;
      r.message = _err(e);
    }
    return r;
  }

  /// 绑定当前登录账号到本机识别码。
  Future<AccountResult> bindCurrentDeviceCode() async {
    final r = AccountResult();
    try {
      final uid = _userId ?? '';
      if (!RegExp(r'^\d{8}$').hasMatch(uid)) {
        r.status = statusNoAccount;
        r.message = '本机还没有登录云账号';
        return r;
      }
      final root = await _bucket.readRoot();
      final all = _accounts(root);
      final a = _findAccount(all, uid);
      if (a == null) {
        r.status = statusNoAccount;
        r.message = '云账号不存在';
        return r;
      }
      final dk = deviceKey();
      _bindDeviceCode(root, deviceRecoveryCode(), dk, uid);
      _touchDevice(a, dk);
      a['updated'] = DateTime.now().millisecondsSinceEpoch;
      all[_accountKey(uid)] = a;
      root['accounts'] = all;
      await _bucket.writeRoot(root);
      r.status = statusOk;
      r.id = uid;
      r.deviceOk = true;
      r.message = '识别码已绑定本机账号';
    } catch (e) {
      r.status = statusNetwork;
      r.message = _err(e);
    }
    return r;
  }

  /// 绑定手机号（登录态）；写入 phones 索引与账号记录。
  Future<AccountResult> bindPhone(String phone) async {
    final r = AccountResult();
    final uid = _userId;
    if (uid == null || uid.isEmpty) {
      r.status = statusNoAccount;
      r.message = '请先登录';
      return r;
    }
    final p = normalizePhone(phone);
    if (p.isEmpty) {
      r.status = statusInvalidPhone;
      r.message = '手机号格式不对，应为 11 位';
      return r;
    }
    try {
      final root = await _bucket.readRoot();
      final all = _accounts(root);
      final a = _findAccount(all, uid);
      if (a == null) {
        r.status = statusNoAccount;
        r.message = '云账号不存在';
        return r;
      }
      final phones = root['phones'];
      final phoneMap = phones is Map ? Map<String, dynamic>.from(phones) : <String, dynamic>{};
      final existing = phoneMap[_phoneKey(p)] as String? ?? '';
      if (existing.isNotEmpty && existing != uid) {
        r.status = statusInvalidPhone;
        r.message = '该手机号已绑定其他账号';
        return r;
      }
      phoneMap[_phoneKey(p)] = uid;
      root['phones'] = phoneMap;
      a['phone'] = p;
      a['phoneMask'] = maskPhone(p);
      a['updated'] = DateTime.now().millisecondsSinceEpoch;
      all[_accountKey(uid)] = a;
      root['accounts'] = all;
      await _bucket.writeRoot(root);
      _phone = p;
      r.status = statusOk;
      r.id = uid;
      r.nick = _nick ?? '';
      r.phoneMask = maskPhone(p);
      r.message = '手机号已绑定';
      notifyListeners();
    } catch (e) {
      r.status = statusNetwork;
      r.message = _err(e);
    }
    return r;
  }

  String? get password => _password;
  bool get hasPassword => _password != null && _password!.isNotEmpty;

  void _persist({
    required String id,
    required String nick,
    required String phone,
    required String? password,
  }) {
    _userId = id;
    _nick = nick;
    _phone = phone;
    _password = password;
    prefs.setString(_prefUser, id);
    prefs.setString(_prefNick, nick);
    prefs.setString(_prefPhone, phone);
    if (password != null && password.isNotEmpty) {
      prefs.setString(_prefPwd, password);
    }
    notifyListeners();
  }

  /// 退出登录：清除会话与本机口令缓存，云端快照保留。
  void logout() {
    _userId = null;
    _nick = null;
    _phone = null;
    _password = null;
    prefs.remove(_prefUser);
    prefs.remove(_prefNick);
    prefs.remove(_prefPhone);
    prefs.remove(_prefPwd);
    notifyListeners();
  }

  /// 启动时恢复本地会话（不联网校验）。
  void restoreSession() {
    final id = prefs.getString(_prefUser);
    if (id == null || id.isEmpty) return;
    _userId = id;
    _nick = prefs.getString(_prefNick);
    _phone = prefs.getString(_prefPhone);
    // 恢复登录态后仍需要口令解密/加密云端快照，否则重启后每次同步都会失败。
    _password = prefs.getString(_prefPwd);
  }

  static String _phoneOf(Map<String, dynamic> a) => a['phone'] as String? ?? '';

  String _err(Object e) {
    final cls = e.runtimeType.toString();
    final msg = e is Exception ? e.toString() : '';
    return msg.isEmpty ? cls : '$cls · $msg';
  }
}
