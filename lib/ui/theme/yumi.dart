import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_build.dart';
import '../theme/app_theme.dart';

class YumiLogo extends StatelessWidget {
  const YumiLogo({super.key, this.size = 40, this.border = true});
  final double size;
  final bool border;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: border
            ? Border.all(
                color: dark ? Colors.white.withValues(alpha: 0.16) : Yumi.ink,
                width: math.max(1.4, size / 26),
              )
            : null,
        boxShadow: [
          BoxShadow(
            color: (dark ? Colors.black : Yumi.ink).withValues(alpha: 0.14),
            offset: Offset(0, math.max(1, size / 18)),
            blurRadius: 0,
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        'assets/brand/logo.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}

class YumiWordmark extends StatelessWidget {
  const YumiWordmark({super.key, this.size = 22, this.tagline = true});
  final double size;
  final bool tagline;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          appName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w900,
            height: 1.1,
            letterSpacing: 0.4,
            color: colors.onSurface,
          ),
        ),
        if (tagline)
          Text(
            '每天都有新剧看',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: size * 0.46,
              fontWeight: FontWeight.w600,
              height: 1.4,
              letterSpacing: 1.6,
              color: colors.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

class YumiBrandLockup extends StatelessWidget {
  const YumiBrandLockup({super.key, this.logoSize = 44, this.fontSize = 21});
  final double logoSize;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      YumiLogo(size: logoSize),
      const SizedBox(width: 12),
      Flexible(
        child: YumiWordmark(size: fontSize, tagline: logoSize >= 40),
      ),
    ],
  );
}

class YumiCard extends StatelessWidget {
  const YumiCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.color,
    this.radius = Yumi.radius,
    this.border,
    this.shadow = true,
    this.onTap,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final double radius;
  final Color? border;
  final bool shadow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final content = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? colors.surfaceContainer,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: border ?? colors.outlineVariant,
          width: 1.6,
        ),
        boxShadow: shadow && !dark
            ? [
                BoxShadow(
                  color: Yumi.ink.withValues(alpha: 0.07),
                  offset: const Offset(0, 4),
                  blurRadius: 0,
                ),
              ]
            : null,
      ),
      child: child,
    );
    if (onTap == null) return content;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: content,
      ),
    );
  }
}

class YumiStickerButton extends StatelessWidget {
  const YumiStickerButton({
    super.key,
    required this.icon,
    this.tooltip,
    this.onPressed,
    this.size = 44,
    this.filled = false,
  });
  final IconData icon;
  final String? tooltip;
  final VoidCallback? onPressed;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final button = SizedBox(
      width: size,
      height: size,
      child: Material(
        color: filled ? colors.primaryContainer : colors.surfaceContainer,
        shape: CircleBorder(
          side: BorderSide(
            color: filled ? colors.primary.withValues(alpha: 0.4) : colors.outlineVariant,
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Icon(
            icon,
            size: size * 0.46,
            color: filled ? colors.primary : colors.onSurface,
          ),
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: onPressed == null || dark
            ? null
            : [
                BoxShadow(
                  color: Yumi.ink.withValues(alpha: 0.10),
                  offset: const Offset(0, 3),
                  blurRadius: 0,
                ),
              ],
      ),
      child: tooltip == null ? button : Tooltip(message: tooltip, child: button),
    );
  }
}

class YumiSectionHead extends StatelessWidget {
  const YumiSectionHead({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const YumiMark(size: 24),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              if (subtitle case final subtitle?)
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        if (trailing case final trailing?) ...[
          const SizedBox(width: 12),
          trailing,
        ],
      ],
    );
  }
}

class YumiMark extends StatelessWidget {
  const YumiMark({super.key, this.size = 24});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(painter: _MarkPainter()),
  );
}

/// 分区标题前的品牌小标：一台带播放键的小电视，与电视吉祥物图标呼应。
class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width;
    final fill = Paint()..style = PaintingStyle.fill;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = unit * 0.08
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = Yumi.ink;

    // 天线：两根短线 + 黄色小圆点
    canvas.drawLine(Offset(unit * 0.40, unit * 0.27), Offset(unit * 0.32, unit * 0.10), stroke);
    canvas.drawLine(Offset(unit * 0.60, unit * 0.27), Offset(unit * 0.68, unit * 0.10), stroke);
    fill.color = Yumi.yellow;
    canvas.drawCircle(Offset(unit * 0.31, unit * 0.085), unit * 0.085, fill);
    canvas.drawCircle(Offset(unit * 0.31, unit * 0.085), unit * 0.085, stroke);

    // 电视机身
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(unit * 0.09, unit * 0.21, unit * 0.82, unit * 0.70),
      Radius.circular(unit * 0.23),
    );
    fill.color = Yumi.paper;
    canvas.drawRRect(body, fill);
    canvas.drawRRect(body, stroke);

    // 薄荷色屏幕 + 播放三角
    final screen = RRect.fromRectAndRadius(
      Rect.fromLTWH(unit * 0.20, unit * 0.32, unit * 0.60, unit * 0.36),
      Radius.circular(unit * 0.10),
    );
    fill.color = Yumi.mint;
    canvas.drawRRect(screen, fill);

    final play = Path()
      ..moveTo(unit * 0.44, unit * 0.385)
      ..lineTo(unit * 0.44, unit * 0.545)
      ..lineTo(unit * 0.585, unit * 0.465)
      ..close();
    fill.color = Yumi.ink;
    canvas.drawPath(play, fill);

    // 机身下方粉色按钮
    fill.color = Yumi.pink;
    canvas.drawCircle(Offset(unit * 0.5, unit * 0.775), unit * 0.08, fill);
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) => false;
}

class YumiBadge extends StatelessWidget {
  const YumiBadge({
    super.key,
    required this.label,
    this.color,
    this.foreground,
  });
  final String label;
  final Color? color;
  final Color? foreground;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color ?? Yumi.yellow,
      borderRadius: BorderRadius.circular(Yumi.pill),
      border: Border.all(color: Yumi.ink.withValues(alpha: 0.75), width: 1.3),
    ),
    child: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w800,
        height: 1.2,
        color: foreground ?? Yumi.ink,
      ),
    ),
  );
}

class YumiSearchPill extends StatelessWidget {
  const YumiSearchPill({
    super.key,
    required this.hint,
    this.controller,
    this.onTap,
    this.onSubmitted,
    this.trailing,
  });
  final String hint;
  final TextEditingController? controller;
  final VoidCallback? onTap;
  final ValueChanged<String>? onSubmitted;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final field = Container(
      height: 52,
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(Yumi.pill),
        border: Border.all(color: colors.outlineVariant, width: 1.6),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: Yumi.ink.withValues(alpha: 0.06),
                  offset: const Offset(0, 3),
                  blurRadius: 0,
                ),
              ],
      ),
      child: Row(
        children: [
          const SizedBox(width: 8),
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: Yumi.mintPale,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.search_rounded,
              size: 19,
              color: Yumi.mintDark,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: controller == null
                ? InkWell(
                    onTap: onTap,
                    borderRadius: BorderRadius.circular(Yumi.pill),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        hint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : TextField(
                    controller: controller,
                    onSubmitted: onSubmitted,
                    textInputAction: TextInputAction.search,
                    style: Theme.of(context).textTheme.bodyMedium,
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: hint,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
          ),
          ?trailing,
          const SizedBox(width: 6),
        ],
      ),
    );
    return field;
  }
}

class YumiDotPattern extends StatelessWidget {
  const YumiDotPattern({super.key, required this.child, this.opacity = 0.05});
  final Widget child;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return RepaintBoundary(
      child: CustomPaint(
        painter: _DotPainter(
          color: (dark ? Colors.white : Yumi.ink).withValues(alpha: opacity),
        ),
        child: child,
      ),
    );
  }
}

class _DotPainter extends CustomPainter {
  _DotPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    const step = 28.0;
    for (var y = 14.0; y < size.height; y += step) {
      for (var x = 14.0; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1.4, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DotPainter oldDelegate) => oldDelegate.color != color;
}
