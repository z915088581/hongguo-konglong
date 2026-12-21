import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/api.dart';
import 'package:pointycastle/block/aes.dart';
import 'package:pointycastle/block/modes/cbc.dart';
import 'package:pointycastle/digests/sha1.dart';
import 'package:pointycastle/macs/hmac.dart';
import 'package:pointycastle/padded_block_cipher/padded_block_cipher_impl.dart';
import 'package:pointycastle/paddings/pkcs7.dart';

/// 账号桶加解密工具。
///
/// 对齐 YUMI 桶 Java 端：PBKDF2-HMAC-SHA1 4096 次迭代，派生 384 位
/// （前 32 字节 AES-256，后 16 字节 HMAC-SHA256）；密码哈希派生 160 位。
/// 快照用 AES/CBC/PKCS7 加密，HMAC-SHA256 校验 iv + 密文。

const _pbkdf2Iterations = 4096;

Uint8List _randomBytes(int length) {
  final rnd = Random.secure();
  return Uint8List.fromList(
    List<int>.generate(length, (_) => rnd.nextInt(256)),
  );
}

String newSalt() => base64.encode(_randomBytes(16));

/// 手写 PBKDF2-HMAC-SHA1，避免依赖 pointycastle 派生长度分支。
Uint8List _pbkdf2Sha1(
  Uint8List password,
  Uint8List salt,
  int iterations,
  int dkLen,
) {
  const hLen = 20;
  final blocks = (dkLen / hLen).ceil();
  final out = Uint8List(dkLen);
  var offset = 0;
  for (var block = 1; block <= blocks; block++) {
    final msg = Uint8List(salt.length + 4)
      ..setAll(0, salt)
      ..saltBlock(block);
    var u = _hmacSha1(password, msg);
    final t = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = _hmacSha1(password, u);
      for (var j = 0; j < hLen; j++) {
        t[j] ^= u[j];
      }
    }
    final take = min(hLen, dkLen - offset);
    out.setRange(offset, offset + take, t.sublist(0, take));
    offset += take;
  }
  return out;
}

Uint8List _hmacSha1(Uint8List key, Uint8List message) {
  final hmac = HMac.withDigest(SHA1Digest())..init(KeyParameter(key));
  hmac.update(message, 0, message.length);
  final out = Uint8List(hmac.macSize);
  hmac.doFinal(out, 0);
  return out;
}

extension on Uint8List {
  void saltBlock(int block) {
    final n = length;
    this[n - 4] = (block >> 24) & 0xff;
    this[n - 3] = (block >> 16) & 0xff;
    this[n - 2] = (block >> 8) & 0xff;
    this[n - 1] = block & 0xff;
  }
}

Uint8List _derive(String pwd, String saltB64, int bits) {
  final salt = base64.decode(saltB64);
  return _pbkdf2Sha1(
    Uint8List.fromList(utf8.encode(pwd)),
    salt,
    _pbkdf2Iterations,
    bits ~/ 8,
  );
}

/// 密码哈希：PBKDF2 160 位，base64（无换行）。
String hashPassword(String pwd, String saltB64) =>
    base64.encode(_derive(pwd, saltB64, 160));

bool _constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

/// 把快照加密进账号记录；直接写入 account 的 enc/iv/payload/sig 字段。
void sealSnapshot(
  Map<String, dynamic> account,
  Map<String, dynamic> snapshot,
  String pwd,
  String saltB64,
) {
  final key = _derive(pwd, saltB64, 384);
  final aesKey = key.sublist(0, 32);
  final hmacKey = key.sublist(32, 48);
  final iv = _randomBytes(16);
  final plain = utf8.encode(jsonEncode(snapshot));

  final cipher = _aesCbc(true, aesKey, iv);
  final ct = cipher.process(Uint8List.fromList(plain));

  final sig = Hmac(sha256, hmacKey).convert(iv + ct).bytes;
  account['enc'] = 1;
  account['iv'] = base64.encode(iv);
  account['payload'] = base64.encode(ct);
  account['sig'] = base64.encode(sig);
}

/// 校验 HMAC 并解密快照；失败返回 null。旧版明文账号直接返回原对象。
Map<String, dynamic>? openSnapshot(
  Map<String, dynamic> account,
  String pwd,
) {
  if (account['enc'] != 1) return Map<String, dynamic>.from(account);
  final salt = account['salt'] as String? ?? '';
  final key = _derive(pwd, salt, 384);
  final aesKey = key.sublist(0, 32);
  final hmacKey = key.sublist(32, 48);

  final iv = base64.decode(account['iv'] as String? ?? '');
  final ct = base64.decode(account['payload'] as String? ?? '');
  final expected = base64.decode(account['sig'] as String? ?? '');
  final actual = Hmac(sha256, hmacKey).convert(iv + ct).bytes;
  if (!_constantTimeEquals(expected, actual)) return null;

  final cipher = _aesCbc(false, aesKey, iv);
  final plain = cipher.process(ct);
  final decoded = jsonDecode(utf8.decode(plain));
  if (decoded is! Map) return null;
  return Map<String, dynamic>.from(decoded);
}

PaddedBlockCipher _aesCbc(bool encrypt, Uint8List key, Uint8List iv) {
  final cipher = PaddedBlockCipherImpl(
    PKCS7Padding(),
    CBCBlockCipher(AESEngine()),
  );
  cipher.init(
    encrypt,
    PaddedBlockCipherParameters(ParametersWithIV(KeyParameter(key), iv), null),
  );
  return cipher;
}

String sha256Hex(String text) => sha256.convert(utf8.encode(text)).toString();
