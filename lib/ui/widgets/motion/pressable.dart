import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/motion.dart';

/// 全局按压反馈：任何可点组件包一层即有回弹缩放 + 可选轻触震动。
/// 使用 [Listener] 不参与手势竞技场，不会抢占内部 InkWell / GestureDetector。
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.scale = 0.955,
    this.duration = Motion.short,
    this.enabled = true,
    this.haptic = false,
  });

  final Widget child;
  final double scale;
  final Duration duration;
  final bool enabled;
  final bool haptic;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _down = false;
  bool _cancelled = false;
  Offset? _origin;

  void _set(bool value) {
    if (!widget.enabled || _down == value) return;
    setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    // 按压回弹属于即时操作反馈：即使用户系统开启了「移除动画」也要保留，
    // 否则可点组件在真机上会看起来完全“点不动”。松手用 easeOutBack 做轻微回弹。
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        _origin = event.position;
        _cancelled = false;
        if (widget.haptic) HapticFeedback.selectionClick();
        _set(true);
      },
      onPointerMove: (event) {
        if (!_down || _origin == null) return;
        if ((event.position - _origin!).distance > 14) {
          _cancelled = true;
          _set(false);
        }
      },
      onPointerUp: (_) {
        _origin = null;
        if (_cancelled) {
          _cancelled = false;
          return;
        }
        _set(false);
      },
      onPointerCancel: (_) {
        _origin = null;
        _cancelled = false;
        _set(false);
      },
      child: AnimatedScale(
        scale: _down ? widget.scale : 1.0,
        curve: _down ? Curves.easeOutCubic : Curves.easeOutBack,
        duration: widget.duration,
        child: widget.child,
      ),
    );
  }
}