import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_language.dart';
import '../app_update.dart';
import '../core_bridge.dart';
import '../local_store.dart';
import 'app_scope.dart';
import 'modules/module_update_prompt.dart';
import 'widgets/focus_ring.dart';

var _backgroundStarted = false;
var _autoUpdateCheckStarted = false;
const _remoteUpdates = bool.fromEnvironment('ENABLE_REMOTE_UPDATES');

enum _StartupChoice { ignore, later, update }

void startBackgroundStartupTasks(BuildContext context, LocalStore store) {
  if (_backgroundStarted) return;
  _backgroundStarted = true;
  final repository = AppScope.of(context).repository;
  unawaited(
    repository.updateBundledModules().catchError(
      (_) => const SourceUpdateResult(),
    ),
  );
}

Future<void> runStartupChecks(
  BuildContext context,
  LocalStore store, {
  bool checkModules = true,
}) async {
  startBackgroundStartupTasks(context, store);
  unawaited(_autoCheckAppUpdate(context, store));
  if (_remoteUpdates && checkModules && context.mounted) {
    await checkModuleUpdatesAtStartup(context, store);
  }
}

Future<void> _autoCheckAppUpdate(BuildContext context, LocalStore store) async {
  if (_autoUpdateCheckStarted) return;
  _autoUpdateCheckStarted = true;
  if (!store.checkUpdates || defaultTargetPlatform != TargetPlatform.android) {
    return;
  }
  final found = await appUpdateManager.check(silent: true);
  if (!found || !context.mounted) return;
  final update = appUpdateManager.update;
  if (update == null || update.version == store.ignoredUpdate) return;
  final choice = await _showStartupUpdateDialog(context, update);
  if (!context.mounted) return;
  switch (choice) {
    case _StartupChoice.ignore:
      await store.setIgnoredUpdate(update.version);
    case _StartupChoice.update:
      await showUpdateDialog(context, autoStart: true);
    case _StartupChoice.later:
    case null:
      break;
  }
}

Future<void> checkUpdateManually(BuildContext context) =>
    showUpdateDialog(context, checkFirst: true);

Future<void> showUpdateDialog(
  BuildContext context, {
  bool autoStart = false,
  bool checkFirst = false,
}) => showDialog<void>(
  context: context,
  barrierDismissible: true,
  builder: (_) =>
      _AppUpdateDialog(autoStart: autoStart, checkFirst: checkFirst),
);

Future<_StartupChoice?> _showStartupUpdateDialog(
  BuildContext context,
  AppUpdateInfo update,
) => showDialog<_StartupChoice>(
  context: context,
  builder: (dialogContext) => AlertDialog(
    title: Text(tr('发现新版本 {0}', [update.version])),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            tr('当前版本 {0}，新版本安装包约 {1}。', [
              AppScope.of(dialogContext).version.isEmpty
                  ? tr('未知')
                  : AppScope.of(dialogContext).version,
              _formatBytes(update.size),
            ]),
          ),
          if (update.notes.isNotEmpty) _UpdateNotes(notes: update.notes),
          Text(
            tr('使用应用内高速下载，下载完成后授权安装即可。'),
            style: Theme.of(dialogContext).textTheme.bodySmall,
          ),
        ],
      ),
    ),
    actions: [
      FocusRing(
        radius: 20,
        child: TextButton(
          onPressed: () => Navigator.pop(dialogContext, _StartupChoice.ignore),
          child: Text(tr('忽略此版本')),
        ),
      ),
      FocusRing(
        radius: 20,
        child: TextButton(
          onPressed: () => Navigator.pop(dialogContext, _StartupChoice.later),
          child: Text(tr('稍后')),
        ),
      ),
      FocusRing(
        radius: 20,
        child: FilledButton(
          autofocus: true,
          onPressed: () => Navigator.pop(dialogContext, _StartupChoice.update),
          child: Text(tr('立即更新')),
        ),
      ),
    ],
  ),
);

class _AppUpdateDialog extends StatefulWidget {
  const _AppUpdateDialog({required this.autoStart, required this.checkFirst});
  final bool autoStart;
  final bool checkFirst;

  @override
  State<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<_AppUpdateDialog>
    with WidgetsBindingObserver {
  bool _autoStartApplied = false;
  bool _installAfterPermission = false;
  String? _actionMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    appUpdateManager.addListener(_onUpdate);
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    appUpdateManager.removeListener(_onUpdate);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _bootstrap() async {
    await appUpdateManager.refreshInstallPermission();
    if (!mounted) return;
    final manager = appUpdateManager;
    if (widget.checkFirst) {
      final status = manager.status;
      final shouldCheck =
          status == AppUpdateStatus.idle ||
          status == AppUpdateStatus.upToDate ||
          (status == AppUpdateStatus.error && manager.update == null);
      if (shouldCheck) await manager.check();
    }
    if (!mounted) return;
    if (widget.autoStart && !_autoStartApplied) {
      _autoStartApplied = true;
      if (manager.update != null &&
          manager.status == AppUpdateStatus.available) {
        unawaited(manager.startDownload());
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_onResumed());
    }
  }

  Future<void> _onResumed() async {
    if (!mounted) return;
    await appUpdateManager.refreshInstallPermission();
    if (!mounted) return;
    if (_installAfterPermission &&
        appUpdateManager.hasInstallPermission &&
        !appUpdateManager.isBusy) {
      _installAfterPermission = false;
      await _installNow();
    }
  }

  Future<void> _installNow() async {
    if (!mounted) return;
    setState(() => _actionMessage = null);
    final launched = await appUpdateManager.installDownloaded();
    if (!mounted) return;
    final manager = appUpdateManager;
    if (!manager.hasInstallPermission) {
      _installAfterPermission = true;
      if (manager.errorMessage.isNotEmpty) {
        setState(() => _actionMessage = manager.errorMessage);
      }
      return;
    }
    if (launched) {
      setState(() => _actionMessage = tr('已调起系统安装器，请按提示完成安装'));
    } else if (manager.errorMessage.isNotEmpty) {
      setState(() => _actionMessage = manager.errorMessage);
    }
  }

  Future<void> _authorizeAndInstall() async {
    setState(() => _actionMessage = null);
    _installAfterPermission = true;
    final opened = await appUpdateManager.requestInstallPermission();
    if (!mounted) return;
    if (!opened) {
      setState(
        () => _actionMessage =
            appUpdateManager.errorMessage.isEmpty
                ? tr('无法打开安装授权页面')
                : appUpdateManager.errorMessage,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final manager = appUpdateManager;
    final colors = Theme.of(context).colorScheme;
    final update = manager.update;
    final status = manager.status;
    final title = switch (status) {
      AppUpdateStatus.checking => tr('正在检测更新'),
      AppUpdateStatus.upToDate => tr('已是最新版本'),
      AppUpdateStatus.error when update == null => tr('检测更新失败'),
      _ when update != null => tr('发现新版本 {0}', [update.version]),
      _ => tr('软件更新'),
    };
    final versionLabel = manager.currentLabel.isNotEmpty
        ? manager.currentLabel
        : AppScope.of(context).version;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: colors.outlineVariant.withValues(alpha: 0.5),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(
                          Icons.system_update_rounded,
                          color: colors.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            if (versionLabel.isNotEmpty)
                              Text(
                                tr('当前版本 {0}', [versionLabel]),
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: colors.onSurfaceVariant),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ..._body(context, manager, status, update),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _body(
    BuildContext context,
    AppUpdateManager manager,
    AppUpdateStatus status,
    AppUpdateInfo? update,
  ) {
    final colors = Theme.of(context).colorScheme;
    switch (status) {
      case AppUpdateStatus.checking:
        return const [
          _BusyBlock(label: '正在连接更新节点，请稍候…'),
        ];
      case AppUpdateStatus.idle:
        return [
          _BusyBlock(label: tr('准备检测更新…')),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: _button(
              OutlinedButton(
                onPressed: () => manager.check(),
                child: Text(tr('立即检测')),
              ),
            ),
          ),
        ];
      case AppUpdateStatus.upToDate:
        return [
          _ResultBlock(
            icon: Icons.check_circle_rounded,
            color: colors.primary,
            title: tr('当前已是最新版本'),
            subtitle: tr('没有发现可用的新版本。'),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: _button(
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: Text(tr('关闭')),
              ),
            ),
          ),
        ];
      case AppUpdateStatus.error:
        return [
          _ResultBlock(
            icon: Icons.error_outline_rounded,
            color: colors.error,
            title: tr('更新未完成'),
            subtitle: manager.errorMessage.isEmpty
                ? tr('请检查网络后重试')
                : manager.errorMessage,
          ),
          if (_actionMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              _actionMessage!,
              style: TextStyle(color: colors.error),
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              _button(
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(tr('关闭')),
                ),
              ),
              _button(
                TextButton(
                  onPressed: () => manager.check(),
                  child: Text(tr('重新检测')),
                ),
              ),
              if (manager.apkPath != null)
                _button(
                  FilledButton(
                    onPressed: _installNow,
                    child: Text(tr('重新安装')),
                  ),
                )
              else if (update != null)
                _button(
                  FilledButton(
                    onPressed: () => manager.startDownload(),
                    child: Text(tr('重试下载')),
                  ),
                ),
            ],
          ),
        ];
      case AppUpdateStatus.available:
        final info = update!;
        return [
          if (info.notes.isNotEmpty) ...[
            _UpdateNotes(notes: info.notes),
            const SizedBox(height: 12),
          ],
          _MetaRow(info: info),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              _button(
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(tr('稍后')),
                ),
              ),
              _button(
                FilledButton.icon(
                  autofocus: true,
                  onPressed: () => manager.startDownload(),
                  icon: const Icon(Icons.bolt_rounded),
                  label: Text(tr('立即高速下载')),
                ),
              ),
            ],
          ),
        ];
      case AppUpdateStatus.downloading:
        final percent = (manager.progress * 100).clamp(0, 100).toStringAsFixed(0);
        final hasTraffic = manager.receivedBytes > 0;
        final eta = manager.etaSeconds;
        return [
          if (update != null && update.notes.isNotEmpty) ...[
            _UpdateNotes(notes: update.notes),
            const SizedBox(height: 12),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$percent%',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: colors.primary,
                ),
              ),
              const Spacer(),
              Text(
                '${_formatBytes(manager.receivedBytes)} / ${_formatBytes(manager.totalBytes)}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              minHeight: 9,
              value: manager.progress > 0 ? manager.progress : null,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            hasTraffic && manager.speedBps > 0
                ? '${_formatSpeed(manager.speedBps)}'
                      '${eta != null && eta > 0 ? ' · ${_formatEta(eta)}' : ''}'
                : tr('正在测速选择最快节点…'),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            tr('自动选择高速节点 · 4 线程分段下载'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              _button(
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(tr('后台下载')),
                ),
              ),
              _button(
                OutlinedButton(
                  onPressed: manager.cancelDownload,
                  child: Text(tr('取消下载')),
                ),
              ),
            ],
          ),
        ];
      case AppUpdateStatus.verifying:
        return const [
          _BusyBlock(label: '下载完成，正在校验安装包（SHA-256）…'),
        ];
      case AppUpdateStatus.ready:
        final needsPermission = manager.canUseInAppUpdate &&
            !manager.hasInstallPermission;
        return [
          _ResultBlock(
            icon: Icons.verified_rounded,
            color: colors.primary,
            title: tr('安装包已下载并通过校验'),
            subtitle:
                '${update?.version ?? ''} · ${_formatBytes(manager.totalBytes)}',
          ),
          const SizedBox(height: 12),
          if (needsPermission)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.tertiaryContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.admin_panel_settings_outlined,
                    color: colors.onTertiaryContainer,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('系统需要允许本应用安装未知应用，授权后会自动继续安装。'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onTertiaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Text(
              tr('点击安装后将调起系统安装器，按提示完成覆盖安装。'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          if (_actionMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              _actionMessage!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              _button(
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(tr('稍后')),
                ),
              ),
              _button(
                FilledButton.icon(
                  autofocus: true,
                  onPressed: needsPermission
                      ? _authorizeAndInstall
                      : _installNow,
                  icon: Icon(
                    needsPermission
                        ? Icons.lock_open_rounded
                        : Icons.install_mobile_rounded,
                  ),
                  label: Text(
                    needsPermission ? tr('授权并安装') : tr('立即安装'),
                  ),
                ),
              ),
            ],
          ),
        ];
      case AppUpdateStatus.installing:
        return const [
          _BusyBlock(label: '正在调起系统安装器…'),
        ];
    }
  }
}

Widget _button(Widget child) => FocusRing(radius: 20, child: child);

class _BusyBlock extends StatelessWidget {
  const _BusyBlock({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Row(
      children: [
        const SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2.6),
        ),
        const SizedBox(width: 14),
        Expanded(child: Text(label)),
      ],
    ),
  );
}

class _ResultBlock extends StatelessWidget {
  const _ResultBlock({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, color: color, size: 28),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(
              subtitle,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _UpdateNotes extends StatelessWidget {
  const _UpdateNotes({required this.notes});
  final List<String> notes;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          for (final note in notes)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    note,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.info});
  final AppUpdateInfo info;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _chip(
          context,
          colors,
          Icons.sd_storage_outlined,
          _formatBytes(info.size),
        ),
        if (info.sha256.isNotEmpty)
          _chip(
            context,
            colors,
            Icons.fingerprint_rounded,
            'SHA-256 ${info.sha256.substring(0, 12)}…',
          ),
        _chip(context, colors, Icons.speed_rounded, tr('多节点高速下载')),
      ],
    );
  }

  Widget _chip(
    BuildContext context,
    ColorScheme colors,
    IconData icon,
    String label,
  ) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: colors.surfaceContainerHighest.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: colors.onSurfaceVariant),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

String _formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(mb >= 100 ? 0 : 1)} MB';
  final gb = mb / 1024;
  return '${gb.toStringAsFixed(2)} GB';
}

String _formatSpeed(double bytesPerSecond) =>
    '${_formatBytes(bytesPerSecond.round())}/s';

String _formatEta(int seconds) {
  if (seconds < 60) return '剩余 $seconds 秒';
  final minutes = seconds ~/ 60;
  final remain = seconds % 60;
  return '剩余 $minutes 分 $remain 秒';
}