import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:duanju_app/app_update.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _makePayload(int size) {
  final data = Uint8List(size);
  for (var i = 0; i < size; i++) {
    data[i] = (i * 31 + (i ~/ 251)) & 0xff;
  }
  // ZIP 文件头，供客户端嗅探 APK 类型使用。
  data[0] = 0x50;
  data[1] = 0x4B;
  data[2] = 0x03;
  data[3] = 0x04;
  return data;
}

Future<HttpServer> _serveUpdate({
  required Uint8List payload,
  required String version,
  required int build,
  required String sha256Hex,
  required List<String> manifestPaths,
  bool supportRange = true,
  List<int>? rangeRequests,
  List<int>? fullRequests,
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  unawaited(
    server.forEach((request) async {
      final path = request.uri.path;
      final response = request.response;
      try {
        if (path == '/update/yumi.json') {
          final base = 'http://127.0.0.1:${server.port}';
          final manifest = {
            'version': version,
            'build': build,
            'size': payload.length,
            'sha256': sha256Hex,
            'notes': ['应用内高速下载', '下载进度显示', '授权安装'],
            'urls': manifestPaths.map((p) => '$base$p').toList(),
          };
          response.headers.contentType = ContentType.json;
          response.write(jsonEncode(manifest));
          await response.close();
          return;
        }
        if (path == '/update/app.apk' || path == '/update/norange.apk') {
          final range = request.headers.value(HttpHeaders.rangeHeader);
          if (supportRange && path == '/update/app.apk' && range != null) {
            rangeRequests?.add(1);
            final match = RegExp(r'bytes=(\d+)-(\d*)').firstMatch(range);
            if (match == null) {
              response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
              await response.close();
              return;
            }
            final start = int.parse(match.group(1)!);
            final end = match.group(2)!.isEmpty
                ? payload.length - 1
                : int.parse(match.group(2)!);
            final safeEnd = end.clamp(start, payload.length - 1);
            response.statusCode = HttpStatus.partialContent;
            response.headers.set(
              HttpHeaders.contentRangeHeader,
              'bytes $start-$safeEnd/${payload.length}',
            );
            response.headers.contentLength = safeEnd - start + 1;
            response.add(payload.sublist(start, safeEnd + 1));
            await response.close();
            return;
          }
          fullRequests?.add(1);
          response.statusCode = HttpStatus.ok;
          response.headers.contentLength = payload.length;
          response.add(payload);
          await response.close();
          return;
        }
        response.statusCode = HttpStatus.notFound;
        await response.close();
      } catch (_) {
        try {
          await response.close();
        } catch (_) {}
      }
    }),
  );
  return server;
}

void main() {
  setUpAll(() {
    HttpOverrides.global = null;
  });

  test('清单解析与版本比较', () async {
    final info = AppUpdateInfo.fromJson({
      'version': '2.2.7',
      'build': 135,
      'size': 123,
      'sha256': 'a' * 64,
      'urls': ['https://cloud.yokois.top/update/yumi.apk'],
      'notes': ['a', 'b'],
    });
    expect(info.version, '2.2.7');
    expect(info.build, 135);
    expect(info.urls.single, 'https://cloud.yokois.top/update/yumi.apk');
    expect(info.notes, ['a', 'b']);
    expect(
      () => AppUpdateInfo.fromJson({
        'version': '2.2.7',
        'build': 135,
        'urls': <String>[],
      }),
      throwsFormatException,
    );
  });

  test('分段高速下载、进度、校验与安装回调', () async {
    final payload = _makePayload(9 * 1024 * 1024 + 123);
    final sha = sha256.convert(payload).toString();
    final ranges = <int>[];
    final full = <int>[];
    final server = await _serveUpdate(
      payload: payload,
      version: '2.2.6',
      build: 134,
      sha256Hex: sha,
      manifestPaths: ['/update/app.apk'],
      rangeRequests: ranges,
      fullRequests: full,
    );
    final temp = await Directory.systemTemp.createTemp('yumi_update_test_');
    try {
      var installed = '';
      final manager = AppUpdateManager(
        service: AppUpdateService(
          manifestUrls: ['http://127.0.0.1:${server.port}/update/yumi.json'],
        ),
        currentInfo: () async =>
            const AppBuildInfo(version: '2.2.5', build: 133),
        tempDirectory: () async => temp,
        canInstall: () async => true,
        openInstallSettings: () async {},
        installApk: (path) async {
          installed = path;
        },
      );
      final found = await manager.check();
      expect(found, isTrue);
      expect(manager.status, AppUpdateStatus.available);
      expect(manager.update?.version, '2.2.6');
      expect(manager.update?.build, 134);

      var progressEvents = 0;
      manager.addListener(() {
        if (manager.status == AppUpdateStatus.downloading) progressEvents++;
      });
      await manager.startDownload();
      expect(manager.status, AppUpdateStatus.ready);
      expect(manager.progress, 1);
      expect(manager.receivedBytes, payload.length);
      expect(manager.totalBytes, payload.length);
      expect(progressEvents, greaterThan(0));
      expect(ranges.length, greaterThanOrEqualTo(4));
      expect(full, isEmpty);
      final apk = File(manager.apkPath!);
      expect(await apk.exists(), isTrue);
      expect(await apk.length(), payload.length);
      final digest = sha256.convert(await apk.readAsBytes()).toString();
      expect(digest, sha);

      final launched = await manager.installDownloaded();
      expect(launched, isTrue);
      expect(installed, manager.apkPath);
    } finally {
      await server.close(force: true);
      await temp.delete(recursive: true);
    }
  });

  test('服务器不支持 Range 时回退单连接下载', () async {
    final payload = _makePayload(1024 * 1024 + 7);
    final sha = sha256.convert(payload).toString();
    final full = <int>[];
    final server = await _serveUpdate(
      payload: payload,
      version: '2.2.6',
      build: 134,
      sha256Hex: sha,
      manifestPaths: ['/update/norange.apk'],
      supportRange: false,
      fullRequests: full,
    );
    final temp = await Directory.systemTemp.createTemp('yumi_update_stream_');
    try {
      final manager = AppUpdateManager(
        service: AppUpdateService(
          manifestUrls: ['http://127.0.0.1:${server.port}/update/yumi.json'],
        ),
        currentInfo: () async =>
            const AppBuildInfo(version: '2.2.5', build: 133),
        tempDirectory: () async => temp,
        canInstall: () async => true,
        installApk: (path) async {},
      );
      expect(await manager.check(), isTrue);
      await manager.startDownload();
      expect(manager.status, AppUpdateStatus.ready);
      expect(manager.receivedBytes, payload.length);
      expect(await File(manager.apkPath!).length(), payload.length);
      expect(full, isNotEmpty);
    } finally {
      await server.close(force: true);
      await temp.delete(recursive: true);
    }
  });

  test('已是最新版本时返回无更新', () async {
    final payload = _makePayload(64);
    final sha = sha256.convert(payload).toString();
    final server = await _serveUpdate(
      payload: payload,
      version: '2.2.5',
      build: 133,
      sha256Hex: sha,
      manifestPaths: ['/update/app.apk'],
    );
    try {
      final manager = AppUpdateManager(
        service: AppUpdateService(
          manifestUrls: ['http://127.0.0.1:${server.port}/update/yumi.json'],
        ),
        currentInfo: () async =>
            const AppBuildInfo(version: '2.2.5', build: 133),
        tempDirectory: () async => Directory.systemTemp,
      );
      expect(await manager.check(), isFalse);
      expect(manager.status, AppUpdateStatus.upToDate);
    } finally {
      await server.close(force: true);
    }
  });
}