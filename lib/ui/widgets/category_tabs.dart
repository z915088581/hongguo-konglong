import 'package:flutter/material.dart';

import '../../app_language.dart';
import '../app_scope.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import 'choice_panel.dart';
import 'focus_ring.dart';

class CategoryTabs<T> extends StatefulWidget {
  const CategoryTabs({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.onShowAll,
    this.pager,
  });
  final List<ChoiceOption<T>> options;
  final T selected;
  final PageController? pager;
  final ValueChanged<T> onSelected;
  final void Function(BuildContext anchor)? onShowAll;

  @override
  State<CategoryTabs<T>> createState() => _CategoryTabsState<T>();
}

class _CategoryTabsState<T> extends State<CategoryTabs<T>> {
  final _scroll = ScrollController();
  final _keys = <T, GlobalKey>{};

  @override
  void didUpdateWidget(covariant CategoryTabs<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _reveal() {
    final context = _keys[widget.selected]?.currentContext;
    if (context == null || !mounted) return;
    Scrollable.ensureVisible(
      context,
      alignment: 0.5,
      duration: Motion.of(context, Motion.medium),
      curve: Motion.standard,
    );
  }

  @override
  Widget build(BuildContext context) {
    final form = AppScope.formFactorOf(context);
    final television = form == FormFactor.television;
    final colors = Theme.of(context).colorScheme;
    _keys.removeWhere(
      (value, _) => !widget.options.any((option) => option.value == value),
    );
    var shown = widget.options;
    if (!television && shown.length > 12) {
      shown = shown.take(12).toList();
      final selected = widget.options.indexWhere(
        (option) => option.value == widget.selected,
      );
      if (selected >= 12) {
        shown = [...widget.options.take(11), widget.options[selected]];
      }
    }
    Widget chip(ChoiceOption<T> option) => KeyedSubtree(
      key: _keys.putIfAbsent(option.value, GlobalKey.new),
      child: _TabChip(
        label: option.label,
        selected: option.value == widget.selected,
        fontSize: television ? 15 : 14,
        onTap: () => widget.onSelected(option.value),
      ),
    );
    final showAll = switch (widget.onShowAll) {
      final onShowAll? => Builder(
        builder: (anchor) => television
            ? _TabChip(
                label: tr('全部分类'),
                icon: Icons.apps_rounded,
                selected: false,
                fontSize: 15,
                onTap: () => onShowAll(anchor),
              )
            : Tooltip(
                message: tr('全部分类'),
                child: FocusRing(
                  radius: Yumi.pill,
                  child: Material(
                    color: colors.surfaceContainer,
                    shape: StadiumBorder(
                      side: BorderSide(
                        color: colors.outlineVariant,
                        width: 1.5,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onShowAll(anchor),
                      child: SizedBox(
                        width: 38,
                        height: 38,
                        child: Icon(
                          Icons.apps_rounded,
                          size: 18,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      ),
      _ => null,
    };
    return SizedBox(
      height: television ? 52 : 54,
      child: Row(
        children: [
          if (television)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: showAll,
            ),
          Expanded(
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => LinearGradient(
                colors: const [Colors.white, Colors.white, Colors.transparent],
                stops: [
                  0,
                  (bounds.width - 14).clamp(0, bounds.width) / bounds.width,
                  1,
                ],
              ).createShader(bounds),
              child: SingleChildScrollView(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.fromLTRB(
                  form == FormFactor.phone ? 16 : 0,
                  6,
                  24,
                  8,
                ),
                child: Row(
                  children: [
                    for (final option in shown)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: chip(option),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (!television)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: showAll,
            ),
        ],
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({
    required this.label,
    required this.selected,
    required this.fontSize,
    required this.onTap,
    this.icon,
  });
  final String label;
  final bool selected;
  final double fontSize;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final duration = Motion.of(context, Motion.medium);
    final color = selected ? colors.onPrimaryContainer : colors.onSurfaceVariant;
    return Semantics(
      selected: selected,
      button: true,
      child: FocusRing(
        radius: Yumi.pill,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(Yumi.pill),
            child: AnimatedContainer(
              duration: duration,
              curve: Motion.standard,
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: selected
                    ? colors.primaryContainer
                    : colors.surfaceContainer,
                borderRadius: BorderRadius.circular(Yumi.pill),
                border: Border.all(
                  color: selected
                      ? colors.tertiary.withValues(alpha: 0.35)
                      : colors.outlineVariant,
                  width: 1.2,
                ),
                boxShadow: dark
                    ? null
                    : selected
                    ? [
                        BoxShadow(
                          color: colors.primary.withValues(alpha: 0.24),
                          offset: const Offset(0, 6),
                          blurRadius: 14,
                          spreadRadius: -4,
                        ),
                      ]
                    : [
                        BoxShadow(
                          color: Yumi.moss.withValues(alpha: 0.06),
                          offset: const Offset(0, 3),
                          blurRadius: 8,
                          spreadRadius: -2,
                        ),
                      ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon case final icon?) ...[
                    Icon(icon, size: 16, color: color),
                    const SizedBox(width: 5),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: fontSize,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      height: 1.2,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
