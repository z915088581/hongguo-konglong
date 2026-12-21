import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_build.dart';
import '../theme/app_theme.dart';
import '../widgets/motion/pressable.dart';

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
            color: (dark ? Colors.black : Yumi.ink).withValues(alpha: 0.16),
            offset: Offset(0, math.max(1.5, size / 14)),
            blurRadius: math.max(6, size / 4),
            spreadRadius: -size * 0.06,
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
            fontFamily: 'serif',
            fontFamilyFallback: AppTheme.serifFontFallback,
            fontSize: size,
            fontWeight: FontWeight.w800,
            height: 1.15,
            letterSpacing: 0.6,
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
          width: 1.2,
        ),
        boxShadow: shadow && !dark
            ? [
                BoxShadow(
                  color: Yumi.moss.withValues(alpha: 0.08),
                  offset: const Offset(0, 12),
                  blurRadius: 28,
                  spreadRadius: -10,
                ),
                BoxShadow(
                  color: Yumi.ink.withValues(alpha: 0.04),
                  offset: const Offset(0, 2),
                  blurRadius: 4,
                ),
              ]
            : null,
      ),
      child: child,
    );
    if (onTap == null) return content;
    return PressableScale(
      haptic: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius),
          splashColor: colors.primary.withValues(alpha: 0.08),
          highlightColor: colors.primary.withValues(alpha: 0.04),
          child: content,
        ),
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
        color: filled ? colors.primary : colors.surfaceContainer,
        shape: CircleBorder(
          side: BorderSide(
            color: filled
                ? colors.primary.withValues(alpha: 0.9)
                : colors.outlineVariant,
            width: 1.2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Icon(
            icon,
            size: size * 0.44,
            color: filled ? colors.onPrimary : colors.onSurface,
          ),
        ),
      ),
    );
    final pressable = PressableScale(
      haptic: true,
      enabled: onPressed != null,
      child: button,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: onPressed == null || dark
            ? null
            : [
                BoxShadow(
                  color: Yumi.moss.withValues(alpha: 0.14),
                  offset: const Offset(0, 6),
                  blurRadius: 16,
                  spreadRadius: -4,
                ),
              ],
      ),
      child: tooltip == null
          ? pressable
          : Tooltip(message: tooltip, child: pressable),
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

/// 分区标题前的品牌小标：YUMI 黑胶唱片，柠檬绿圆标内嵌衬线 Y。
class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width;
    final center = Offset(unit / 2, unit / 2);
    final fill = Paint()..style = PaintingStyle.fill;

    // 黑胶唱片本体
    fill.color = Yumi.ink;
    canvas.drawCircle(center, unit * 0.46, fill);

    // 唱纹
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.6, unit * 0.026)
      ..color = Colors.white.withValues(alpha: 0.22);
    canvas.drawCircle(center, unit * 0.385, groove);
    canvas.drawCircle(center, unit * 0.335, groove);

    // 柠檬绿中心标
    fill.color = const Color(0xFFE6FF66);
    canvas.drawCircle(center, unit * 0.235, fill);

    // 衬线 Y
    final tp = TextPainter(
      text: const TextSpan(
        text: 'Y',
        style: TextStyle(
          color: Color(0xFF121412),
          fontFamily: 'serif',
          fontWeight: FontWeight.w900,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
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
    final light = !dark;
    final field = Container(
      height: 54,
      decoration: BoxDecoration(
        color: light ? Yumi.pearl : colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(Yumi.pill),
        border: Border.all(
          color: colors.outline.withValues(alpha: light ? 0.55 : 0.7),
          width: 1.2,
        ),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: Yumi.moss.withValues(alpha: 0.07),
                  offset: const Offset(0, 8),
                  blurRadius: 22,
                  spreadRadius: -8,
                ),
              ],
      ),
      child: Row(
        children: [
          const SizedBox(width: 8),
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colors.primary,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.search_rounded,
              size: 19,
              color: colors.onPrimary,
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
    return onTap == null ? field : PressableScale(haptic: true, child: field);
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
