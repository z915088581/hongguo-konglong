import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../cloud/account_session.dart';
import '../../cloud/cloud_accounts.dart';
import '../../local_store.dart';
import '../widgets/focus_ring.dart';
import '../widgets/page_header.dart';
import '../theme/app_theme.dart';
import '../theme/yumi.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key, required this.store});

  final LocalStore store;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

enum _Mode { login, register, recover }

class _AccountPageState extends State<AccountPage> {
  CloudAccountSession get session => CloudAccounts.instance.session!;
  final _account = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _nick = TextEditingController();
  final _phone = TextEditingController();

  _Mode _mode = _Mode.login;
  bool _busy = false;
  String? _message;
  bool _messageOk = false;

  @override
  void dispose() {
    _account.dispose();
    _password.dispose();
    _confirm.dispose();
    _nick.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _localSnapshot() async {
    final snap = await widget.store.exportSyncSnapshot();
    return jsonDecode(snap.encode()) as Map<String, dynamic>;
  }

  void _setMessage(String text, {bool ok = false}) {
    setState(() {
      _message = text;
      _messageOk = ok;
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      switch (_mode) {
        case _Mode.login:
          final res = await session.login(_account.text.trim(), _password.text);
          _finish(res);
        case _Mode.register:
          final nick = _nick.text.trim();
          if (nick.isEmpty) {
            _setMessage('请输入昵称');
            return;
          }
          if (_password.text.length < 4) {
            _setMessage('密码至少 4 位');
            return;
          }
          final snap = await _localSnapshot();
          final res = await session.register(nick, _password.text, snap);
          _finish(res);
          if (res.isOk && mounted) await _showRegisteredDialog(res);
        case _Mode.recover:
          final id = _account.text.trim();
          if (_password.text.length < 4) {
            _setMessage('新密码至少 4 位');
            return;
          }
          if (_password.text != _confirm.text) {
            _setMessage('两次输入的密码不一致');
            return;
          }
          final probe = await session.inspectRecoverable(id);
          if (!probe.deviceOk) {
            _setMessage(probe.message.isEmpty ? '本机没有该账号的登录记录，不能找回' : probe.message);
            return;
          }
          final snap = await _localSnapshot();
          final res = await session.recover(id, _password.text, snap);
          _finish(res);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _finish(AccountResult res) {
    if (res.isOk) {
      _setMessage(res.message, ok: true);
      CloudAccounts.instance.sync?.syncNow().catchError((_) {});
      if (mounted) setState(() {});
    } else {
      _setMessage(res.message);
    }
  }

  Future<void> _showRegisteredDialog(AccountResult res) async {
    final id = res.id;
    final colors = Theme.of(context).colorScheme;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
        contentPadding: const EdgeInsets.fromLTRB(24, 14, 24, 6),
        title: const Row(
          spacing: 10,
          children: [
            Icon(Icons.verified_rounded, size: 26),
            Expanded(
              child: Text(
                '注册成功',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${res.nick}，欢迎使用 YUMI短剧',
              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
              decoration: BoxDecoration(
                color: colors.primaryContainer.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Column(
                children: [
                  Text(
                    '随机发放的账号 ID',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SelectableText(
                        id,
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2.5,
                        ),
                      ),
                      IconButton(
                        tooltip: '复制 ID',
                        icon: const Icon(Icons.copy_rounded, size: 20),
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: id));
                          if (dialogContext.mounted) {
                            ScaffoldMessenger.of(dialogContext).showSnackBar(
                              const SnackBar(content: Text('账号 ID 已复制')),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '无需绑定手机号。请妥善保存 ID 和密码，用于登录其他设备或找回账号。',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('开始使用'),
          ),
        ],
      ),
    );
  }

  Future<void> _showBindPhoneDialog() async {
    _phone.clear();
    final submitted = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        title: const Text('绑定手机号（选填）'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '不绑定不影响使用；绑定后可用手机号登录。',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            _field(
              controller: _phone,
              label: '手机号',
              icon: Icons.phone_outlined,
              hint: '11 位手机号',
              keyboardType: TextInputType.phone,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(_phone.text.trim()),
            child: const Text('绑定'),
          ),
        ],
      ),
    );
    if (submitted == null || !mounted) return;
    if (submitted.isEmpty) {
      _setMessage('请输入 11 位手机号');
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await session.bindPhone(submitted);
      if (!mounted) return;
      _setMessage(res.message, ok: res.isOk);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    session.logout();
    _account.clear();
    _password.clear();
    _confirm.clear();
    _nick.clear();
    _phone.clear();
    setState(() => _mode = _Mode.login);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final signedIn = session.signedIn;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            PageHeader(
              title: signedIn ? '云账号' : '登录云账号',
              subtitle: signedIn ? '记录跨设备同步' : '昵称注册 · 自动发放 ID · 云同步',
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: signedIn ? _signedIn(colors) : _form(colors),
            ),
          ],
        ),
      ),
    );
  }

  Widget _form(ColorScheme colors) {
    return YumiCard(
      padding: const EdgeInsets.all(16),
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        SegmentedButton<_Mode>(
          style: ButtonStyle(
            backgroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? colors.primary
                  : colors.surfaceContainerHigh,
            ),
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? colors.onPrimary
                  : colors.onSurfaceVariant,
            ),
            side: WidgetStatePropertyAll(
              BorderSide(color: colors.outlineVariant, width: 1.2),
            ),
            textStyle: const WidgetStatePropertyAll(
              TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
          segments: const [
            ButtonSegment(value: _Mode.login, label: Text('登录')),
            ButtonSegment(value: _Mode.register, label: Text('注册')),
            ButtonSegment(value: _Mode.recover, label: Text('找回')),
          ],
          selected: {_mode},
          onSelectionChanged: (set) => setState(() {
            _mode = set.first;
            _message = null;
          }),
        ),
        if (_mode == _Mode.register)
          _field(
            controller: _nick,
            label: '昵称',
            icon: Icons.badge_outlined,
            hint: '给自己起个名字',
          ),
        if (_mode != _Mode.register)
          _field(
            controller: _account,
            label: _mode == _Mode.recover ? '账号 ID' : '8 位 ID / 手机号',
            icon: Icons.person_outline,
            hint: _mode == _Mode.recover ? '注册时生成的 8 位数字 ID' : '8 位云账号 ID 或 11 位手机号',
          ),
        _field(
          controller: _password,
          label: _mode == _Mode.recover ? '新密码' : '密码',
          icon: Icons.lock_outline,
          hint: _mode == _Mode.register ? '至少 4 位，用于登录和同步加密' : '至少 4 位',
          obscure: true,
        ),
        if (_mode == _Mode.recover)
          _field(
            controller: _confirm,
            label: '确认新密码',
            icon: Icons.lock_outline,
            hint: '再次输入新密码',
            obscure: true,
          ),
        if (_mode == _Mode.register)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: colors.primaryContainer.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              spacing: 8,
              children: [
                Icon(Icons.auto_awesome_rounded,
                    size: 18, color: colors.primary),
                Expanded(
                  child: Text(
                    '无需绑定手机号，填写昵称即可注册，系统自动发放 8 位随机 ID',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_message case final msg?)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: _messageOk ? colors.primaryContainer : colors.errorContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              spacing: 8,
              children: [
                Icon(
                  _messageOk
                      ? Icons.check_circle_rounded
                      : Icons.error_rounded,
                  size: 18,
                  color: _messageOk
                      ? colors.onPrimaryContainer
                      : colors.onErrorContainer,
                ),
                Expanded(
                  child: Text(
                    msg,
                    style: TextStyle(
                      color: _messageOk
                          ? colors.onPrimaryContainer
                          : colors.onErrorContainer,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        FocusRing(
          radius: Yumi.pill,
          child: FilledButton(
            onPressed: _busy ? null : _submit,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: colors.primary,
              foregroundColor: colors.onPrimary,
              shape: const StadiumBorder(),
            ),
            child: _busy
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.onPrimary,
                    ),
                  )
                : Text(
                    _mode == _Mode.login
                        ? '立即登录'
                        : _Mode.register == _mode
                            ? '立即注册'
                            : '重置密码',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
          ),
        ),
        if (_mode == _Mode.recover)
          Text(
            '找回仅限本机曾登录过该账号的设备；未在本机登录过的账号无法在此重置。',
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
          ),
      ],
      ),
    );
  }

  Widget _signedIn(ColorScheme colors) {
    final sync = CloudAccounts.instance.sync;
    final lastSync = sync?.lastSyncAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: colors.outlineVariant, width: 1.2),
            color: colors.surfaceContainer,
          ),
          padding: const EdgeInsets.all(18),
          child: Row(
            spacing: 14,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.person_rounded,
                    size: 30, color: colors.onPrimaryContainer),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      session.nick ?? '未命名',
                      style: const TextStyle(
                        fontFamily: 'serif',
                        fontSize: 23,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                      ),
                    ),
                    Text(
                      'ID ${session.userId ?? ''}'
                      '${(session.phone?.isNotEmpty ?? false) ? ' · 已绑手机' : ''}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _InfoRow(
          icon: Icons.cloud_sync_outlined,
          label: '同步状态',
          value: sync?.syncing == true
              ? '同步中…'
              : lastSync == null
                  ? '尚未同步'
                  : '上次同步 ${lastSync.toLocal().toString().substring(0, 16)}',
        ),
        if (!session.hasPassword)
          const _InfoRow(
            icon: Icons.lock_reset_rounded,
            label: '同步凭据',
            value: '请退出后重新登录一次，以恢复云端同步',
          ),
        if (sync?.lastError case final err?)
          _InfoRow(icon: Icons.error_outline, label: '最近错误', value: err),
        if ((session.phone?.isEmpty ?? true))
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy ? null : _showBindPhoneDialog,
              icon: const Icon(Icons.phone_iphone_rounded, size: 18),
              label: const Text('绑定手机号（选填）'),
            ),
          ),
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => CloudAccounts.instance.sync?.syncNow().catchError((_) {}),
                child: const Text('立即同步'),
              ),
            ),
            Expanded(
              child: FilledButton.tonal(
                onPressed: _busy ? null : _logout,
                child: const Text('退出登录'),
              ),
            ),
          ],
        ),
        if (_message case final msg?)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: (_messageOk ? colors.primaryContainer : colors.errorContainer)
                  .withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              msg,
              style: TextStyle(
                fontSize: 13.5,
                color: _messageOk
                    ? colors.onPrimaryContainer
                    : colors.onErrorContainer,
              ),
            ),
          ),
      ],
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hint,
    bool obscure = false,
    TextInputType? keyboardType,
  }) {
    return FocusRing(
      radius: 16,
      child: TextField(
        controller: controller,
        obscureText: obscure,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: Icon(icon),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant, width: 1.2),
        color: colors.surfaceContainer,
      ),
      child: Row(
        spacing: 12,
        children: [
          Icon(icon, size: 22, color: colors.primary),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(label,
                    style: TextStyle(
                        fontSize: 12, color: colors.onSurfaceVariant)),
                Text(value,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
