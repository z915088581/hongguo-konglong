import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'account_session.dart';
import '../diary_service.dart';
import '../local_store.dart';
import '../webdav_sync_data.dart';

/// 云账号同步：登录态下把本机历史 / 在追 / 收藏 / 预约 / 点赞与云端快照
/// 双向合并；本机变更防抖回写，前台恢复时拉取一次最新云端。
class CloudSyncController extends ChangeNotifier {
  CloudSyncController(
    this.store,
    this.session, {
    this.startDelay = const Duration(seconds: 2),
    this.debounceDelay = const Duration(seconds: 8),
    this.progressDelay = const Duration(seconds: 2),
    this.resumeCooldown = const Duration(milliseconds: 800),
    this.pullInterval = const Duration(seconds: 15),
  }) {
    store.addListener(_onStoreChanged);
    store.addSyncListener(_onSyncDataChanged);
    session.addListener(_onSessionChanged);
    if (_canAutoSync) {
      _schedule(startDelay);
      _startPolling();
    }
  }

  final LocalStore store;
  final CloudAccountSession session;
  final Duration startDelay;
  final Duration debounceDelay;
  final Duration progressDelay;
  final Duration resumeCooldown;
  final Duration pullInterval;

  bool _syncing = false;
  bool _dirty = false;
  bool _foreground = true;
  int _changeVersion = 0;
  bool _disposed = false;
  int _knownEpoch = 0;
  Timer? _timer;
  Timer? _progressTimer;
  Timer? _pollTimer;
  bool _flushPending = false;
  Future<void>? _active;
  DateTime? _lastSyncAt;
  DateTime? _lastSyncTriggeredAt;
  String? _lastError;

  bool get syncing => _syncing;
  bool get dirty => _dirty;
  DateTime? get lastSyncAt => _lastSyncAt;
  String? get lastError => _lastError;

  bool get _canAutoSync =>
      !_disposed && session.signedIn && !store.locked;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _onStoreChanged() {
    if (_disposed) return;
    if (store.profileEpoch == _knownEpoch) return;
    _knownEpoch = store.profileEpoch;
    _dirty = false;
    _cancelTimers();
    if (_canAutoSync) {
      _schedule(startDelay);
      _startPolling();
    } else {
      _stopPolling();
    }
    _notify();
  }

  void _onSyncDataChanged(SyncChange change) {
    if (_disposed) return;
    _dirty = true;
    _changeVersion++;
    if (!_canAutoSync) return;
    if (change == SyncChange.edit) {
      _schedule(debounceDelay);
    } else if (change == SyncChange.progress) {
      _progressTimer ??= Timer(progressDelay, () {
        _progressTimer = null;
        if (_dirty && _canAutoSync) unawaited(_autoSync());
      });
    }
  }

  void _cancelTimers() {
    _timer?.cancel();
    _timer = null;
    _progressTimer?.cancel();
    _progressTimer = null;
    _flushPending = false;
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, () {
      _timer = null;
      if (_canAutoSync) unawaited(_autoSync());
    });
  }

  void _onSessionChanged() {
    if (_disposed) return;
    if (_canAutoSync) {
      _startPolling();
    } else {
      _stopPolling();
    }
    _notify();
  }

  void _startPolling() {
    if (_pollTimer != null || _disposed || !_foreground || !_canAutoSync) {
      return;
    }
    _pollTimer = Timer.periodic(pullInterval, (_) {
      if (!_foreground || !_canAutoSync || _syncing) return;
      unawaited(_autoSync());
    });
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void onResumed() {
    _foreground = true;
    if (!_canAutoSync) return;
    _startPolling();
    if (_syncing) {
      _flushPending = true;
      return;
    }
    final last = _lastSyncAt ?? _lastSyncTriggeredAt;
    if (_dirty ||
        last == null ||
        DateTime.now().difference(last) >= resumeCooldown) {
      _progressTimer?.cancel();
      _progressTimer = null;
      _lastSyncTriggeredAt = DateTime.now();
      unawaited(_autoSync());
    }
  }

  Future<void> onPaused() async {
    _foreground = false;
    _stopPolling();
    if (!_canAutoSync) return;
    final epoch = store.profileEpoch;
    // 等播放器把最后一次进度写入本地，再立即补一次云端同步。
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await store.waitForPendingWrites();
    if (!_canAutoSync || !_dirty || epoch != store.profileEpoch) return;
    _cancelTimers();
    try {
      await _autoSync();
    } catch (_) {}
  }

  Future<void> syncNow() => _runExclusive(_sync);

  Future<void> _autoSync() async {
    if (!_canAutoSync) return;
    if (_syncing) {
      _flushPending = true;
      return;
    }
    _lastSyncTriggeredAt = DateTime.now();
    try {
      await _runExclusive(_sync);
    } catch (_) {}
  }

  Future<T> _runExclusive<T>(Future<T> Function() action) async {
    while (_active != null) {
      await _active;
      if (_disposed) throw StateError('云同步已关闭');
    }
    final completer = Completer<void>();
    _active = completer.future;
    _syncing = true;
    _notify();
    try {
      final result = await action();
      _lastError = null;
      return result;
    } catch (failure) {
      _lastError = '$failure';
      DiaryService.add('[云同步] 同步失败：$failure');
      rethrow;
    } finally {
      _syncing = false;
      _active = null;
      completer.complete();
      _notify();
      final flush = _flushPending;
      _flushPending = false;
      if (_canAutoSync && _lastError == null) {
        if (flush) {
          unawaited(_autoSync());
        } else if (_dirty && _timer == null && _progressTimer == null) {
          _schedule(debounceDelay);
        }
      }
    }
  }

  Future<void> _sync() async {
    if (!session.signedIn) return;
    if (store.locked) return;
    final pwd = session.password ?? '';
    if (pwd.isEmpty) {
      throw StateError('登录状态已过期，请退出云账号后重新登录以恢复同步');
    }
    final epoch = store.profileEpoch;
    final versionAtStart = _changeVersion;

    final local = await store.exportSyncSnapshot();
    if (epoch != store.profileEpoch) return;

    AccountResult? remoteRes;
    try {
      remoteRes = await session.pull(session.userId!, pwd);
    } catch (error) {
      DiaryService.add('[云同步] 拉取云端失败：$error');
      rethrow;
    }
    if (!remoteRes.isOk) {
      throw StateError(
        remoteRes.message.isEmpty ? '拉取云端快照失败' : remoteRes.message,
      );
    }
    if (epoch != store.profileEpoch) return;

    // 统一账号桶可能只有 YUMI Music 的数据（尚无短剧子快照），
    // 这时按远端为空合并，随后把本机数据打包进 duanju 子键上传。
    final remote = remoteRes.snapshot == null
        ? SyncSnapshot.empty()
        : SyncSnapshot.decode(jsonEncode(remoteRes.snapshot));
    final merged = mergeSyncSnapshots(local, remote);

    // remoteChanged = 远端与合并结果不同 → 需要上传；
    // localChanged = 本机与合并结果不同 → 需要应用到本机。
    var uploaded = false;
    if (merged.remoteChanged) {
      final payload = jsonDecode(merged.merged.encode()) as Map<String, dynamic>;
      payload['id'] = session.userId;
      payload['nick'] = session.nick ?? '';
      final saved = await session.saveSnapshot(payload);
      if (!saved.isOk) {
        throw StateError(saved.message.isEmpty ? '上传云端失败' : saved.message);
      }
      uploaded = true;
    }

    var downloaded = false;
    if (merged.localChanged) {
      downloaded = await store.applySyncSnapshot(
        merged.merged,
        epoch: epoch,
        stillCurrent: () => epoch == store.profileEpoch,
      );
    }

    _lastSyncAt = DateTime.now();
    if (_changeVersion == versionAtStart) {
      _dirty = false;
      _cancelTimers();
    } else {
      // 同步期间本机又产生了新记录，保留脏标记并安排下一轮。
      _dirty = true;
      if (_canAutoSync) _schedule(debounceDelay);
    }
    DiaryService.add(
      '[云同步] 完成（下载到本机：$downloaded，上传云端：$uploaded）',
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelTimers();
    _stopPolling();
    store.removeListener(_onStoreChanged);
    store.removeSyncListener(_onSyncDataChanged);
    session.removeListener(_onSessionChanged);
    super.dispose();
  }
}
