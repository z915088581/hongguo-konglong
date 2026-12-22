import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

const appBuildChannel = String.fromEnvironment('BUILD_CHANNEL');

/// 旧版更新接口数据模型，保留给核心桥接层兼容使用。
class AppUpdate {
  const AppUpdate({
    required this.version,
    required this.url,
    this.downloadUrl = '',
  });
  final String version;
  final String url;
  final String downloadUrl;
}

int baseBuildNumber(String buildNumber) =>
    (int.tryParse(buildNumber) ?? 0) % 1000;

String formatDisplayVersion(
  String version, {
  String channel = appBuildChannel,
}) {
  final trimmedVersion = version.trim();
  if (trimmedVersion.isEmpty) return '';
  final trimmedChannel = channel.trim();
  if (trimmedChannel.isEmpty) return trimmedVersion;
  return '$trimmedVersion ($trimmedChannel)';
}

Future<String> currentAppVersion() async {
  final info = await PackageInfo.fromPlatform();
  return '${info.version}+${baseBuildNumber(info.buildNumber)}';
}

/// 更新清单地址：优先走自己的 Cloudflare 域名，局域网可作为兜底。
const appUpdateManifestUrls = <String>[
  'https://cloud.yokois.top/update/yumi.json',
  'http://192.168.3.100:18990/update/yumi.json',
];

const _updateChannel = MethodChannel('duanju/device');

class AppBuildInfo {
  const AppBuildInfo({required this.version, required this.build});
  final String version;
  final int build;

  String get label => version.isEmpty ? '' : '$version+$build';
}

Future<AppBuildInfo> currentAppBuildInfo() async {
  final info = await PackageInfo.fromPlatform();
  return AppBuildInfo(
    version: info.version,
    build: baseBuildNumber(info.buildNumber),
  );
}

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.version,
    required this.build,
    required this.urls,
    required this.size,
    required this.sha256,
    required this.notes,
    required this.publishedAt,
  });

  final String version;
  final int build;
  final List<String> urls;
  final int size;
  final String sha256;
  final List<String> notes;
  final int publishedAt;

  factory AppUpdateInfo.fromJson(Map<String, dynamic> json) {
    final versionRaw = json['version'] ?? json['versionName'];
    if (versionRaw is! String || versionRaw.trim().isEmpty) {
      throw const FormatException('更新清单缺少版本号');
    }
    final buildRaw = json['build'] ?? json['versionCode'];
    int? build;
    if (buildRaw is int) {
      build = buildRaw;
    } else if (buildRaw is num) {
      build = buildRaw.toInt();
    } else if (buildRaw is String) {
      build = int.tryParse(buildRaw.trim());
    }
    if (build == null || build <= 0) {
      throw const FormatException('更新清单缺少构建号');
    }

    final urls = <String>[];
    final urlsRaw = json['urls'];
    if (urlsRaw is List) {
      for (final item in urlsRaw) {
        if (item is String) urls.add(item.trim());
      }
    }
    for (final key in const ['url', 'downloadUrl', 'apkUrl']) {
      final value = json[key];
      if (value is String) urls.add(value.trim());
    }
    final validUrls = <String>[];
    for (final raw in urls) {
      final uri = Uri.tryParse(raw);
      if (uri == null) continue;
      if (uri.scheme != 'http' && uri.scheme != 'https') continue;
      if (uri.host.isEmpty) continue;
      if (!validUrls.contains(raw)) validUrls.add(raw);
    }
    if (validUrls.isEmpty) {
      throw const FormatException('更新清单缺少可用下载地址');
    }

    final sizeRaw = json['size'] ?? json['bytes'];
    final size = sizeRaw is num
        ? sizeRaw.toInt()
        : int.tryParse('${sizeRaw ?? ''}') ?? 0;
    final sha = (json['sha256'] ?? '').toString().trim().toLowerCase();
    if (sha.isNotEmpty && !RegExp(r'^[0-9a-f]{64}$').hasMatch(sha)) {
      throw const FormatException('更新清单 SHA-256 格式错误');
    }

    final notes = <String>[];
    final notesRaw = json['notes'] ?? json['changelog'];
    if (notesRaw is List) {
      for (final item in notesRaw) {
        final text = '$item'.trim();
        if (text.isNotEmpty) notes.add(text);
      }
    } else if (notesRaw is String) {
      for (final line in notesRaw.split(RegExp(r'[\r\n]+'))) {
        final text = line.trim();
        if (text.isNotEmpty) notes.add(text);
      }
    }
    final publishedRaw = json['publishedAt'] ?? json['updated'];
    final publishedAt = publishedRaw is num
        ? publishedRaw.toInt()
        : int.tryParse('${publishedRaw ?? ''}') ?? 0;

    return AppUpdateInfo(
      version: versionRaw.trim(),
      build: build,
      urls: validUrls,
      size: math.max(0, size),
      sha256: sha,
      notes: notes,
      publishedAt: publishedAt,
    );
  }
}

class AppUpdateException implements Exception {
  const AppUpdateException(this.message);
  final String message;

  @override
  String toString() => message;
}

class UpdateCancelledException implements Exception {
  const UpdateCancelledException();
}

class _RangeUnsupportedException implements Exception {
  const _RangeUnsupportedException();
}

enum AppUpdateStatus {
  idle,
  checking,
  available,
  downloading,
  verifying,
  ready,
  installing,
  upToDate,
  error,
}

class AppUpdateService {
  AppUpdateService({List<String>? manifestUrls})
    : manifestUrls = manifestUrls ?? appUpdateManifestUrls;

  final List<String> manifestUrls;

  Future<AppUpdateInfo> fetchLatest() async {
    Object? lastError;
    for (var round = 0; round < 2; round++) {
      final attempts = <Future<AppUpdateInfo>>[];
      for (final base in manifestUrls) {
        final uri = Uri.tryParse(base);
        if (uri == null) continue;
        final local = _isPrivateHost(uri.host);
        final copies = local ? 1 : 2;
        for (var copy = 0; copy < copies; copy++) {
          attempts.add(
            _fetchManifestOnce(
              uri,
              timeout: Duration(milliseconds: local ? 2400 : 8000),
            ),
          );
        }
      }
      if (attempts.isEmpty) break;
      try {
        return await Future.any(
          attempts,
        ).timeout(const Duration(milliseconds: 9000));
      } catch (error) {
        lastError = error;
        if (round == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 350));
        }
      }
    }
    throw AppUpdateException(
      '检查更新失败：${_friendlyCheckError(lastError)}',
    );
  }

  Future<AppUpdateInfo> _fetchManifestOnce(
    Uri uri, {
    required Duration timeout,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 4)
      ..userAgent = 'YUMI-Update/1.0';
    try {
      final requestUri = uri.replace(
        queryParameters: {
          ...uri.queryParameters,
          't': '${DateTime.now().microsecondsSinceEpoch}',
        },
      );
      final request = await client.getUrl(requestUri).timeout(timeout);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final response = await request.close().timeout(timeout);
      final text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final decoded = jsonDecode(text);
      if (decoded is! Map) {
        throw const FormatException('更新清单格式错误');
      }
      return AppUpdateInfo.fromJson(Map<String, dynamic>.from(decoded));
    } finally {
      client.close(force: true);
    }
  }
}

class _CancelToken {
  bool cancelled = false;
  final Set<HttpClient> _clients = <HttpClient>{};

  void register(HttpClient client) {
    if (cancelled) {
      client.close(force: true);
      throw const UpdateCancelledException();
    }
    _clients.add(client);
  }

  void unregister(HttpClient client) {
    _clients.remove(client);
  }

  void check() {
    if (cancelled) throw const UpdateCancelledException();
  }

  void cancel() {
    cancelled = true;
    for (final client in _clients.toList()) {
      try {
        client.close(force: true);
      } catch (_) {}
    }
    _clients.clear();
  }
}

class _MirrorProbe {
  const _MirrorProbe({
    required this.url,
    required this.speedBps,
    required this.supportsRange,
    required this.totalBytes,
  });

  final String url;
  final double speedBps;
  final bool supportsRange;
  final int totalBytes;
}

class _ProgressTracker {
  _ProgressTracker(int total, this._onProgress) : total = total {
    _clock.start();
    _onProgress(0, total, 0);
  }

  int total;
  final void Function(int received, int total, double speedBps) _onProgress;
  final Stopwatch _clock = Stopwatch();
  int _received = 0;
  int _lastBytes = 0;
  Duration _lastAt = Duration.zero;
  double _speed = 0;
  bool _finished = false;

  void add(int bytes) {
    if (bytes <= 0) return;
    _received += bytes;
    _maybeEmit();
  }

  void retract(int bytes) {
    if (bytes <= 0) return;
    _received = math.max(0, _received - bytes);
  }

  void setTotal(int value) {
    if (value > 0) total = value;
  }

  void finish() {
    if (total > 0) _received = total;
    _maybeEmit(force: true);
    _finished = true;
  }

  void _maybeEmit({bool force = false}) {
    if (_finished && !force) return;
    final now = _clock.elapsed;
    if (!force && now - _lastAt < const Duration(milliseconds: 140)) return;
    final seconds = (now - _lastAt).inMicroseconds / 1e6;
    if (seconds > 0) {
      final instant = (_received - _lastBytes) / seconds;
      _speed = _speed <= 0 ? instant : _speed * 0.55 + instant * 0.45;
    }
    _lastAt = now;
    _lastBytes = _received;
    _onProgress(_received, total, math.max(0, _speed));
  }
}

class _AttemptContext {
  bool aborted = false;
  Object? abortError;
  final Set<HttpClient> _clients = <HttpClient>{};

  void register(HttpClient client) {
    if (aborted) {
      client.close(force: true);
      throw abortError ?? const AppUpdateException('下载已中断');
    }
    _clients.add(client);
  }

  void unregister(HttpClient client) {
    _clients.remove(client);
  }

  void abort(Object error) {
    if (aborted) return;
    aborted = true;
    abortError = error;
    for (final client in _clients.toList()) {
      try {
        client.close(force: true);
      } catch (_) {}
    }
    _clients.clear();
  }
}

class AppUpdateManager extends ChangeNotifier {
  AppUpdateManager({
    AppUpdateService? service,
    Future<AppBuildInfo> Function()? currentInfo,
    Future<Directory> Function()? tempDirectory,
    Future<bool> Function()? canInstall,
    Future<void> Function()? openInstallSettings,
    Future<void> Function(String path)? installApk,
  }) : _service = service ?? AppUpdateService(),
       _currentInfo = currentInfo ?? currentAppBuildInfo,
       _tempDirectory = tempDirectory ?? getTemporaryDirectory,
       _canInstall = canInstall ?? _defaultCanInstall,
       _openInstallSettings =
           openInstallSettings ?? _defaultOpenInstallSettings,
       _installApk = installApk ?? _defaultInstallApk;

  final AppUpdateService _service;
  final Future<AppBuildInfo> Function() _currentInfo;
  final Future<Directory> Function() _tempDirectory;
  final Future<bool> Function() _canInstall;
  final Future<void> Function() _openInstallSettings;
  final Future<void> Function(String path) _installApk;

  AppUpdateStatus _status = AppUpdateStatus.idle;
  AppUpdateInfo? _update;
  String _errorMessage = '';
  String _currentVersion = '';
  int _currentBuild = 0;
  double _progress = 0;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  double _speedBps = 0;
  String? _apkPath;
  bool _hasInstallPermission = false;
  bool _checking = false;
  _CancelToken? _cancelToken;

  AppUpdateStatus get status => _status;
  AppUpdateInfo? get update => _update;
  String get errorMessage => _errorMessage;
  String get currentVersion => _currentVersion;
  int get currentBuild => _currentBuild;
  String get currentLabel =>
      _currentVersion.isEmpty ? '' : '$_currentVersion+$_currentBuild';
  double get progress => _progress;
  int get receivedBytes => _receivedBytes;
  int get totalBytes => _totalBytes;
  double get speedBps => _speedBps;
  String? get apkPath => _apkPath;
  bool get hasInstallPermission => _hasInstallPermission;

  bool get canUseInAppUpdate =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get isBusy =>
      _status == AppUpdateStatus.downloading ||
      _status == AppUpdateStatus.verifying ||
      _status == AppUpdateStatus.installing;

  int? get etaSeconds {
    if (_speedBps <= 0 || _totalBytes <= 0) return null;
    final remain = _totalBytes - _receivedBytes;
    if (remain <= 0) return 0;
    return (remain / _speedBps).ceil();
  }

  Future<bool> check({bool silent = false}) async {
    if (_checking) return false;
    if (_status == AppUpdateStatus.downloading ||
        _status == AppUpdateStatus.verifying ||
        _status == AppUpdateStatus.installing) {
      return false;
    }
    _checking = true;
    if (!silent) {
      _status = AppUpdateStatus.checking;
      _errorMessage = '';
      notifyListeners();
    }
    try {
      final latest = await _service.fetchLatest();
      final current = await _currentInfo();
      _currentVersion = current.version;
      _currentBuild = current.build;
      if (latest.build <= current.build) {
        _update = null;
        _status = AppUpdateStatus.upToDate;
        notifyListeners();
        return false;
      }
      _update = latest;
      _status = AppUpdateStatus.available;
      notifyListeners();
      return true;
    } catch (error) {
      if (silent) {
        _status = AppUpdateStatus.idle;
      } else {
        _status = AppUpdateStatus.error;
        _errorMessage = error is AppUpdateException
            ? error.message
            : '检查更新失败，请稍后再试';
      }
      notifyListeners();
      return false;
    } finally {
      _checking = false;
    }
  }

  Future<void> startDownload() async {
    final info = _update;
    if (info == null) return;
    if (_status == AppUpdateStatus.downloading ||
        _status == AppUpdateStatus.verifying ||
        _status == AppUpdateStatus.ready ||
        _status == AppUpdateStatus.installing) {
      return;
    }
    final token = _CancelToken();
    _cancelToken = token;
    _status = AppUpdateStatus.downloading;
    _progress = 0;
    _receivedBytes = 0;
    _totalBytes = info.size;
    _speedBps = 0;
    _errorMessage = '';
    _apkPath = null;
    notifyListeners();
    try {
      final base = await _tempDirectory();
      final directory = Directory(p.join(base.path, 'yumi_updates'));
      if (!await directory.exists()) await directory.create(recursive: true);
      final destination = File(
        p.join(directory.path, 'yumi-update-${info.build}.apk'),
      );
      // 清理旧版本安装包，避免占用空间。
      try {
        await for (final entity in directory.list()) {
          if (entity is File &&
              entity.path != destination.path &&
              p.basename(entity.path).startsWith('yumi-update-')) {
            await entity.delete().catchError((_) => entity);
          }
        }
      } catch (_) {}

      if (await destination.exists()) {
        final length = await destination.length();
        if (info.size <= 0 || length == info.size) {
          _status = AppUpdateStatus.verifying;
          notifyListeners();
          final valid =
              info.sha256.isEmpty || await _verifyFile(destination, info.sha256);
          if (valid) {
            _apkPath = destination.path;
            _progress = 1;
            _receivedBytes = info.size > 0 ? info.size : length;
            _totalBytes = _receivedBytes;
            _status = AppUpdateStatus.ready;
            _hasInstallPermission = await _canInstall();
            notifyListeners();
            return;
          }
          await destination.delete().catchError((_) => destination);
        } else {
          await destination.delete().catchError((_) => destination);
        }
        _status = AppUpdateStatus.downloading;
        notifyListeners();
      }

      final path = await _downloadUpdatePackage(
        info: info,
        baseDirectory: directory,
        token: token,
        onProgress: (received, total, speed) {
          if (!identical(_cancelToken, token)) return;
          _receivedBytes = received;
          if (total > 0) _totalBytes = total;
          _progress = _totalBytes > 0
              ? (received / _totalBytes).clamp(0.0, 1.0)
              : 0;
          _speedBps = speed;
          notifyListeners();
        },
        onVerifying: () {
          if (!identical(_cancelToken, token)) return;
          _status = AppUpdateStatus.verifying;
          _progress = 1;
          _speedBps = 0;
          notifyListeners();
        },
      );
      _apkPath = path;
      _status = AppUpdateStatus.ready;
      _progress = 1;
      _speedBps = 0;
      final length = await File(path).length();
      _receivedBytes = length;
      _totalBytes = length;
      _hasInstallPermission = await _canInstall();
      notifyListeners();
    } on UpdateCancelledException {
      if (identical(_cancelToken, token)) {
        _status = AppUpdateStatus.available;
        _progress = 0;
        _receivedBytes = 0;
        _speedBps = 0;
        notifyListeners();
      }
    } catch (error) {
      if (identical(_cancelToken, token)) {
        _status = AppUpdateStatus.error;
        _errorMessage = error is AppUpdateException
            ? error.message
            : _friendlyDownloadError(error);
        _speedBps = 0;
        notifyListeners();
      }
    } finally {
      if (identical(_cancelToken, token)) _cancelToken = null;
    }
  }

  void cancelDownload() {
    if (_status != AppUpdateStatus.downloading &&
        _status != AppUpdateStatus.verifying) {
      return;
    }
    _cancelToken?.cancel();
  }

  Future<void> refreshInstallPermission() async {
    if (!canUseInAppUpdate) {
      if (_hasInstallPermission) {
        _hasInstallPermission = false;
        notifyListeners();
      }
      return;
    }
    final allowed = await _canInstall();
    if (allowed != _hasInstallPermission) {
      _hasInstallPermission = allowed;
      notifyListeners();
    }
  }

  Future<bool> requestInstallPermission() async {
    try {
      await _openInstallSettings();
      return true;
    } catch (error) {
      _errorMessage = '无法打开安装授权页面：${_platformError(error)}';
      notifyListeners();
      return false;
    }
  }

  Future<bool> installDownloaded() async {
    final path = _apkPath;
    if (path == null) return false;
    final file = File(path);
    if (!await file.exists()) {
      _status = AppUpdateStatus.error;
      _errorMessage = '安装包文件已丢失，请重新下载';
      notifyListeners();
      return false;
    }
    if (canUseInAppUpdate) {
      final allowed = await _canInstall();
      _hasInstallPermission = allowed;
      if (!allowed) {
        try {
          await _openInstallSettings();
        } catch (error) {
          _errorMessage = '无法打开安装授权页面：${_platformError(error)}';
          notifyListeners();
          return false;
        }
        notifyListeners();
        return false;
      }
    }
    _errorMessage = '';
    _status = AppUpdateStatus.installing;
    notifyListeners();
    try {
      await _installApk(path);
      await Future<void>.delayed(const Duration(milliseconds: 350));
      _status = AppUpdateStatus.ready;
      notifyListeners();
      return true;
    } catch (error) {
      _status = AppUpdateStatus.ready;
      _errorMessage = '无法调起系统安装器：${_platformError(error)}';
      notifyListeners();
      return false;
    }
  }

  void clearError() {
    if (_errorMessage.isEmpty) return;
    _errorMessage = '';
    notifyListeners();
  }
}

final AppUpdateManager appUpdateManager = AppUpdateManager();

Future<bool> _defaultCanInstall() async {
  if (defaultTargetPlatform != TargetPlatform.android || kIsWeb) return false;
  try {
    return await _updateChannel.invokeMethod<bool>('canInstallPackages') ??
        false;
  } catch (_) {
    return false;
  }
}

Future<void> _defaultOpenInstallSettings() async {
  await _updateChannel.invokeMethod<void>(
    'openInstallPermissionSettings',
  );
}

Future<void> _defaultInstallApk(String path) async {
  await _updateChannel.invokeMethod<void>('installApk', {'path': path});
}

bool _isPrivateHost(String host) {
  final value = host.toLowerCase();
  if (value == 'localhost' || value == '127.0.0.1' || value == '::1') {
    return true;
  }
  if (value.startsWith('192.168.') ||
      value.startsWith('10.') ||
      value.startsWith('169.254.')) {
    return true;
  }
  final match = RegExp(r'^172\.(\d+)\.').firstMatch(value);
  if (match != null) {
    final second = int.tryParse(match.group(1)!) ?? 0;
    if (second >= 16 && second <= 31) return true;
  }
  return value.endsWith('.local');
}

String _friendlyCheckError(Object? error) {
  if (error is AppUpdateException) return error.message;
  if (error is TimeoutException) return '连接更新服务器超时';
  if (error is SocketException) return '无法连接更新服务器';
  if (error is HttpException) {
    final message = error.message;
    if (message.startsWith('HTTP ')) {
      return '更新服务器返回异常（$message）';
    }
    return message;
  }
  if (error is FormatException) return error.message;
  return '更新服务器返回了无法识别的数据';
}

String _friendlyDownloadError(Object? error) {
  if (error is AppUpdateException) return error.message;
  if (error is TimeoutException) return '下载超时，请检查网络后重试';
  if (error is SocketException) return '网络连接失败，请检查网络后重试';
  if (error is HttpException) {
    final message = error.message;
    if (message.startsWith('HTTP ')) return '下载服务器返回异常（$message）';
    return '下载连接中断，请重试';
  }
  if (error is FileSystemException) return '写入安装包失败，请检查存储空间';
  return '下载失败，请重试';
}

String _platformError(Object error) {
  if (error is PlatformException) {
    return error.message ?? error.code;
  }
  return '$error';
}

Future<String> _fileSha256(File file) async {
  final digest = await sha256.bind(file.openRead()).first;
  return digest.toString();
}

Future<bool> _verifyFile(File file, String expected) async {
  if (!await file.exists()) return false;
  try {
    final actual = await _fileSha256(file);
    return actual.toLowerCase() == expected.toLowerCase();
  } catch (_) {
    return false;
  }
}

Future<void> _deleteQuiet(Directory dir) async {
  try {
    if (await dir.exists()) await dir.delete(recursive: true);
  } catch (_) {}
}

Future<void> _deleteFileQuiet(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } catch (_) {}
}

Future<String> _downloadUpdatePackage({
  required AppUpdateInfo info,
  required Directory baseDirectory,
  required _CancelToken token,
  required void Function(int received, int total, double speedBps) onProgress,
  required void Function() onVerifying,
}) async {
  final workDir = Directory(p.join(baseDirectory.path, 'work_${info.build}'));
  await _deleteQuiet(workDir);
  await workDir.create(recursive: true);
  final destination = File(
    p.join(baseDirectory.path, 'yumi-update-${info.build}.apk'),
  );
  await _deleteFileQuiet(destination);

  final probes = await _probeMirrors(info.urls, token);
  if (probes.isEmpty) {
    await _deleteQuiet(workDir);
    throw const AppUpdateException('所有下载节点均不可用，请检查网络后重试');
  }

  Object? lastError;
  for (final probe in probes.take(3)) {
    token.check();
    await _deleteQuiet(workDir);
    await workDir.create(recursive: true);
    await _deleteFileQuiet(destination);
    final total = info.size > 0 ? info.size : probe.totalBytes;
    try {
      if (probe.supportsRange && total > 0) {
        try {
          await _downloadSegmented(
            url: probe.url,
            total: total,
            destination: destination,
            workDir: workDir,
            token: token,
            onProgress: onProgress,
          );
        } on _RangeUnsupportedException {
          await _deleteQuiet(workDir);
          await workDir.create(recursive: true);
          await _deleteFileQuiet(destination);
          await _downloadStreaming(
            url: probe.url,
            expectedTotal: total,
            destination: destination,
            token: token,
            onProgress: onProgress,
          );
        }
      } else {
        await _downloadStreaming(
          url: probe.url,
          expectedTotal: total,
          destination: destination,
          token: token,
          onProgress: onProgress,
        );
      }
      token.check();
      final length = await destination.length();
      if (info.size > 0 && length != info.size) {
        throw const AppUpdateException('安装包大小不匹配，请重试');
      }
      onVerifying();
      if (info.sha256.isNotEmpty) {
        final digest = await _fileSha256(destination);
        if (digest.toLowerCase() != info.sha256.toLowerCase()) {
          await _deleteFileQuiet(destination);
          throw const AppUpdateException('安装包校验失败，请重试');
        }
      }
      await _deleteQuiet(workDir);
      return destination.path;
    } on UpdateCancelledException {
      await _deleteQuiet(workDir);
      await _deleteFileQuiet(destination);
      rethrow;
    } on AppUpdateException {
      await _deleteQuiet(workDir);
      await _deleteFileQuiet(destination);
      rethrow;
    } catch (error) {
      lastError = error;
      await _deleteQuiet(workDir);
      await _deleteFileQuiet(destination);
    }
  }
  await _deleteQuiet(workDir);
  await _deleteFileQuiet(destination);
  throw AppUpdateException(_friendlyDownloadError(lastError));
}

Future<List<_MirrorProbe>> _probeMirrors(
  List<String> urls,
  _CancelToken token,
) async {
  final unique = <String>[];
  for (final url in urls) {
    if (!unique.contains(url)) unique.add(url);
  }
  final results = await Future.wait(
    unique.map((url) async {
      try {
        return await _probeMirror(
          url,
          token,
        ).timeout(const Duration(seconds: 10), onTimeout: () => null);
      } on UpdateCancelledException {
        rethrow;
      } catch (_) {
        return null;
      }
    }),
  );
  token.check();
  final probes = results.whereType<_MirrorProbe>().toList();
  probes.sort((a, b) => b.speedBps.compareTo(a.speedBps));
  return probes;
}

Future<_MirrorProbe?> _probeMirror(String url, _CancelToken token) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return null;
  token.check();
  final local = _isPrivateHost(uri.host);
  final client = HttpClient()
    ..connectionTimeout = Duration(milliseconds: local ? 1500 : 4500)
    ..userAgent = 'YUMI-Update/1.0';
  token.register(client);
  final stopwatch = Stopwatch()..start();
  try {
    final request = await client
        .getUrl(uri)
        .timeout(Duration(milliseconds: local ? 1800 : 6000));
    token.check();
    request.followRedirects = true;
    request.maxRedirects = 6;
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-65535');
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    final response = await request
        .close()
        .timeout(Duration(milliseconds: local ? 2200 : 7500));
    token.check();
    if (response.statusCode != HttpStatus.ok &&
        response.statusCode != HttpStatus.partialContent) {
      return null;
    }
    final partial = response.statusCode == HttpStatus.partialContent;
    var total = -1;
    final contentRange = response.headers.value(HttpHeaders.contentRangeHeader);
    if (contentRange != null) {
      final match = RegExp(r'/(\d+)\s*$').firstMatch(contentRange);
      if (match != null) total = int.tryParse(match.group(1)!) ?? -1;
    }
    if (!partial && response.contentLength > 0) {
      total = response.contentLength;
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(
      Duration(milliseconds: local ? 2500 : 6000),
    )) {
      token.check();
      builder.add(chunk);
      if (builder.length >= 65536) break;
    }
    final bytes = builder.takeBytes();
    if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4B) {
      return null;
    }
    stopwatch.stop();
    final seconds = math.max(0.03, stopwatch.elapsedMicroseconds / 1e6);
    return _MirrorProbe(
      url: url,
      speedBps: bytes.length / seconds,
      supportsRange: partial,
      totalBytes: total,
    );
  } catch (_) {
    if (token.cancelled) throw const UpdateCancelledException();
    return null;
  } finally {
    token.unregister(client);
    client.close(force: true);
  }
}

Future<void> _downloadSegmented({
  required String url,
  required int total,
  required File destination,
  required Directory workDir,
  required _CancelToken token,
  required void Function(int received, int total, double speedBps) onProgress,
}) async {
  final count = total < 8 * 1024 * 1024 ? 1 : 4;
  final chunkSize = (total + count - 1) ~/ count;
  final tracker = _ProgressTracker(total, onProgress);
  final context = _AttemptContext();
  final parts = <File>[];
  final futures = <Future<void>>[];
  for (var index = 0; index < count; index++) {
    final start = index * chunkSize;
    final end = math.min(total - 1, start + chunkSize - 1);
    if (start > end) break;
    final part = File(p.join(workDir.path, 'part_$index'));
    parts.add(part);
    futures.add(
      _downloadSegment(
        url: url,
        start: start,
        end: end,
        part: part,
        tracker: tracker,
        token: token,
        context: context,
      ),
    );
  }
  try {
    await Future.wait(futures);
    if (context.aborted && context.abortError != null) {
      throw context.abortError!;
    }
  } catch (error) {
    context.abort(error);
    for (final part in parts) {
      await _deleteFileQuiet(part);
    }
    rethrow;
  }
  token.check();
  final merged = File(p.join(workDir.path, 'merged.apk'));
  final output = await merged.open(mode: FileMode.writeOnly);
  try {
    for (final part in parts) {
      token.check();
      await for (final chunk in part.openRead()) {
        await output.writeFrom(chunk);
      }
    }
    await output.flush();
  } finally {
    await output.close();
  }
  final length = await merged.length();
  if (length != total) {
    await _deleteFileQuiet(merged);
    throw const _RangeUnsupportedException();
  }
  await _deleteFileQuiet(destination);
  await merged.rename(destination.path);
  tracker.finish();
  await _deleteQuiet(workDir);
}

Future<void> _downloadSegment({
  required String url,
  required int start,
  required int end,
  required File part,
  required _ProgressTracker tracker,
  required _CancelToken token,
  required _AttemptContext context,
}) async {
  Object? lastError;
  for (var attempt = 0; attempt < 2; attempt++) {
    token.check();
    if (context.aborted) {
      throw context.abortError ?? const AppUpdateException('下载已中断');
    }
    await _deleteFileQuiet(part);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6)
      ..userAgent = 'YUMI-Update/1.0';
    var written = 0;
    try {
      context.register(client);
      token.register(client);
      try {
        final request = await client.getUrl(Uri.parse(url));
        token.check();
        if (context.aborted) {
          throw context.abortError ?? const AppUpdateException('下载已中断');
        }
        request.followRedirects = true;
        request.maxRedirects = 6;
        request.headers.set(
          HttpHeaders.rangeHeader,
          'bytes=$start-$end',
        );
        request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
        request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
        final response = await request.close();
        token.check();
        if (context.aborted) {
          throw context.abortError ?? const AppUpdateException('下载已中断');
        }
        if (response.statusCode == HttpStatus.ok) {
          throw const _RangeUnsupportedException();
        }
        if (response.statusCode != HttpStatus.partialContent) {
          throw HttpException('HTTP ${response.statusCode}');
        }
        final contentRange = response.headers.value(
          HttpHeaders.contentRangeHeader,
        );
        if (contentRange != null) {
          final match = RegExp(
            r'^bytes\s+(\d+)-(\d+)/(\d+|\*)$',
          ).firstMatch(contentRange.trim());
          if (match != null) {
            final responseStart = int.tryParse(match.group(1) ?? '');
            if (responseStart != start) {
              throw const _RangeUnsupportedException();
            }
          }
        }
        final output = await part.open(mode: FileMode.writeOnly);
        try {
          await for (final chunk in response) {
            token.check();
            if (context.aborted) {
              throw context.abortError ?? const AppUpdateException('下载已中断');
            }
            await output.writeFrom(chunk);
            written += chunk.length;
            tracker.add(chunk.length);
          }
          await output.flush();
        } finally {
          await output.close();
        }
      } finally {
        token.unregister(client);
        context.unregister(client);
        client.close(force: true);
      }
      final length = await part.length();
      if (length != end - start + 1) {
        throw HttpException('分段长度不完整');
      }
      return;
    } on UpdateCancelledException {
      rethrow;
    } on _RangeUnsupportedException catch (error) {
      context.abort(error);
      rethrow;
    } catch (error) {
      if (written > 0) tracker.retract(written);
      if (token.cancelled) throw const UpdateCancelledException();
      if (context.aborted) {
        throw context.abortError ?? error;
      }
      lastError = error;
      if (attempt == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        continue;
      }
      context.abort(error);
      rethrow;
    }
  }
  throw AppUpdateException(_friendlyDownloadError(lastError));
}

Future<void> _downloadStreaming({
  required String url,
  required int expectedTotal,
  required File destination,
  required _CancelToken token,
  required void Function(int received, int total, double speedBps) onProgress,
}) async {
  token.check();
  final tracker = _ProgressTracker(expectedTotal, onProgress);
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..userAgent = 'YUMI-Update/1.0';
  token.register(client);
  try {
    final request = await client.getUrl(Uri.parse(url));
    request.followRedirects = true;
    request.maxRedirects = 6;
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    final response = await request.close();
    token.check();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    var total = expectedTotal;
    if (total <= 0 && response.contentLength > 0) {
      total = response.contentLength;
      tracker.setTotal(total);
    }
    final output = await destination.open(mode: FileMode.writeOnly);
    try {
      await for (final chunk in response.timeout(const Duration(seconds: 40))) {
        token.check();
        await output.writeFrom(chunk);
        tracker.add(chunk.length);
      }
      await output.flush();
    } finally {
      await output.close();
    }
    final length = await destination.length();
    if (total > 0 && length != total) {
      throw const HttpException('下载不完整');
    }
    tracker.finish();
  } finally {
    token.unregister(client);
    client.close(force: true);
  }
}