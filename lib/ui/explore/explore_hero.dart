import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_language.dart';
import '../../models.dart';
import '../app_scope.dart';
import '../shell/app_shell.dart';
import '../theme/app_theme.dart';
import '../theme/yumi.dart';
import '../widgets/cover_image.dart';
import '../widgets/drama_grid.dart';
import '../widgets/focus_ring.dart';
import '../widgets/translated_text.dart';

typedef _HeroMetrics = ({
  double design,
  double height,
  double radius,
  EdgeInsets padding,
  Size cover,
  double coverRadius,
  double gap,
  double? width,
  double title,
  double meta,
  double button,
  bool detail,
});

_HeroMetrics _scale(_HeroMetrics base, double k) => (
  design: base.design,
  height: base.height * k,
  radius: base.radius * k,
  padding: base.padding * k,
  cover: base.cover * k,
  coverRadius: base.coverRadius * k,
  gap: base.gap * k,
  width: switch (base.width) {
    final width? => width * k,
    null => null,
  },
  title: base.title * k,
  meta: base.meta * k,
  button: base.button * k,
  detail: base.detail,
);

class ExploreHero extends StatelessWidget {
  const ExploreHero({
    super.key,
    required this.drama,
    required this.kicker,
    required this.meta,
    required this.action,
    required this.onPlay,
    required this.onDetail,
    this.progress,
  });
  final Drama drama;
  final String kicker;
  final String meta;
  final String action;
  final VoidCallback onPlay;
  final VoidCallback onDetail;
  final double? progress;

  _HeroMetrics _metrics(BuildContext context) =>
      switch (AppScope.formFactorOf(context)) {
        FormFactor.phone => (
          design: 358,
          height: 208,
          radius: 28,
          padding: const EdgeInsets.all(16),
          cover: const Size(112, 168),
          coverRadius: 18,
          gap: 16,
          width: null,
          title: 21,
          meta: 13,
          button: 44,
          detail: false,
        ),
        FormFactor.window => (
          design: 1312,
          height: 236,
          radius: 32,
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
          cover: const Size(130, 195),
          coverRadius: 20,
          gap: 26,
          width: 560,
          title: 29,
          meta: 14,
          button: 46,
          detail: true,
        ),
        FormFactor.pad => (
          design: 914,
          height: 228,
          radius: 30,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          cover: const Size(125, 188),
          coverRadius: 20,
          gap: 24,
          width: 470,
          title: 27,
          meta: 14,
          button: 46,
          detail: true,
        ),
        FormFactor.television => (
          design: 844,
          height: 200,
          radius: 26,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
          cover: const Size(108, 162),
          coverRadius: 16,
          gap: 22,
          width: 440,
          title: 26,
          meta: 14,
          button: 44,
          detail: true,
        ),
      };

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final base = _metrics(context);
      final k = math.max(
        1.0,
        dramaTileWidth(context, constraints.maxWidth) /
            dramaTileWidth(context, base.design),
      );
      return _hero(context, _scale(base, k), k);
    },
  );

  Widget _title(String title, _HeroMetrics metrics, int lines, Color color,
      {double? size}) =>
      Text(
        title,
        maxLines: lines,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: 'serif',
          fontFamilyFallback: AppTheme.serifFontFallback,
          fontSize: size ?? metrics.title,
          fontWeight: FontWeight.w700,
          height: 1.2,
          letterSpacing: -0.2,
          color: color,
        ),
      );

  Widget _hero(BuildContext context, _HeroMetrics metrics, double k) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final television = AppScope.of(context).television;
    final titleColor = colors.onSurface;
    final muted = colors.onSurfaceVariant;
    final buttonSize = Size(0, metrics.button);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 7 * k,
      children: [
        YumiBadge(
          label: kicker,
          color: Yumi.lime,
          foreground: Yumi.ink,
        ),
        TranslatedText(
          drama.title,
          builder: (translation) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2 * k,
            children: [
              _title(
                drama.title,
                metrics,
                1,
                titleColor,
                size: television ? 22 * k : null,
              ),
              Text(
                translation,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: metrics.meta,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                  color: muted,
                ),
              ),
            ],
          ),
          placeholder: _title(
            drama.title,
            metrics,
            metrics.detail ? 1 : 2,
            titleColor,
          ),
        ),
        Text(
          meta,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: metrics.meta,
            fontWeight: FontWeight.w600,
            height: 1.3,
            color: muted,
          ),
        ),
        if (progress case final progress?)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Yumi.pill),
              child: LinearProgressIndicator(
                value: progress.clamp(0.0, 1.0),
                minHeight: 6,
                color: colors.primary,
                backgroundColor: Yumi.ink.withValues(alpha: 0.10),
              ),
            ),
          ),
        Expanded(
          child: Align(
            alignment: Alignment.bottomLeft,
            child: Row(
              spacing: 10 * k,
              children: [
                FocusRing(
                  radius: Yumi.pill,
                  child: FilledButton.icon(
                    autofocus: television && ShellForeground.of(context),
                    onPressed: onPlay,
                    style: FilledButton.styleFrom(
                      backgroundColor: dark ? Yumi.lime : Yumi.moss,
                      foregroundColor: dark ? Yumi.ink : Yumi.paper,
                      minimumSize: buttonSize,
                      padding: EdgeInsets.fromLTRB(16 * k, 0, 22 * k, 0),
                      iconSize: 20 * k,
                      textStyle: TextStyle(
                        fontSize: metrics.meta,
                        fontWeight: FontWeight.w800,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    icon: Icon(
                      Icons.play_arrow_rounded,
                      color: dark ? Yumi.ink : Yumi.lime,
                    ),
                    label: Text(action),
                  ),
                ),
                if (metrics.detail)
                  FocusRing(
                    radius: Yumi.pill,
                    child: OutlinedButton(
                      onPressed: onDetail,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: titleColor,
                        minimumSize: buttonSize,
                        padding: EdgeInsets.symmetric(horizontal: 20 * k),
                        side: BorderSide(
                          color: titleColor.withValues(alpha: 0.45),
                          width: 1.6,
                        ),
                        textStyle: TextStyle(
                          fontSize: metrics.meta,
                          fontWeight: FontWeight.w800,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      child: Text(tr('详情')),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
    return Semantics(
      container: true,
      label: kicker,
      child: Container(
        height: metrics.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(metrics.radius),
          border: Border.all(
            color: dark ? colors.outline : const Color(0xFFD6D6C2),
            width: 1.2,
          ),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? const [Color(0xFF263C2C), Color(0xFF15231B)]
                : const [Color(0xFFFFF8EA), Color(0xFFE6EFD9), Color(0xFFDDF1E4)],
            stops: dark ? null : const [0, 0.55, 1],
          ),
          boxShadow: dark
              ? null
              : [
                  BoxShadow(
                    color: Yumi.moss.withValues(alpha: 0.16),
                    offset: const Offset(0, 16),
                    blurRadius: 34,
                    spreadRadius: -10,
                  ),
                  BoxShadow(
                    color: Yumi.ink.withValues(alpha: 0.05),
                    offset: const Offset(0, 2),
                    blurRadius: 4,
                  ),
                ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned(
              left: -metrics.height * 0.30,
              bottom: -metrics.height * 0.45,
              child: IgnorePointer(
                child: Container(
                  width: metrics.height * 1.1,
                  height: metrics.height * 1.1,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Yumi.lime.withValues(alpha: dark ? 0.08 : 0.32),
                  ),
                ),
              ),
            ),
            Positioned(
              right: -metrics.height * 0.16,
              top: -metrics.height * 0.12,
              child: IgnorePointer(
                child: Opacity(
                  opacity: dark ? 0.10 : 0.14,
                  child: YumiLogo(
                    size: metrics.height * 0.86,
                    border: false,
                  ),
                ),
              ),
            ),
            Padding(
              padding: metrics.padding,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: metrics.gap,
                children: [
                  Transform.rotate(
                    angle: -0.025,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: dark ? const Color(0xFF1E2C23) : Yumi.pearl,
                        borderRadius: BorderRadius.circular(
                          metrics.coverRadius + 4,
                        ),
                        border: Border.all(
                          color: dark ? colors.outline : const Color(0xFFD9D9C7),
                          width: 1.2,
                        ),
                        boxShadow: dark
                            ? null
                            : [
                                BoxShadow(
                                  color: Yumi.moss.withValues(alpha: 0.22),
                                  offset: const Offset(0, 10),
                                  blurRadius: 20,
                                  spreadRadius: -8,
                                ),
                              ],
                      ),
                      child: SizedBox.fromSize(
                        size: metrics.cover,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(metrics.coverRadius),
                          child: DramaCover(
                            drama: drama,
                            radius: 0,
                            details: false,
                            exploreBlur: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (metrics.width case final width?)
                    Flexible(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: width),
                        child: info,
                      ),
                    )
                  else
                    Expanded(child: info),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
