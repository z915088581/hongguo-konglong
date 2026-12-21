import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// YUMI MUSIC 高质版背景：暖奶油纸张 + 细点阵纹理 + 柔和极光色晕
/// （左上蜜桃橙、右上薄荷绿、底部柠檬与暖粉）。全应用 Scaffold 透明后透出。
class YumiBackdrop extends StatelessWidget {
  const YumiBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return RepaintBoundary(
      child: CustomPaint(
        painter: _BackdropPainter(dark: dark),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _BackdropPainter extends CustomPainter {
  const _BackdropPainter({required this.dark});
  final bool dark;

  void _blob(Canvas canvas, Size size, Offset center, double radius, Color color,
      double strength) {
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: strength),
          color.withValues(alpha: strength * 0.45),
          color.withValues(alpha: 0),
        ],
        stops: const [0, 0.45, 1],
      ).createShader(rect);
    canvas.drawRect(rect, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = dark ? const Color(0xFF111A14) : Yumi.cream,
    );
    if (dark) {
      _blob(canvas, size, Offset(-w * 0.08, h * 0.02), w * 0.72,
          const Color(0xFF2F7468), 0.30);
      _blob(canvas, size, Offset(w * 1.06, h * 0.14), w * 0.62,
          const Color(0xFF3B5E3F), 0.34);
      _blob(canvas, size, Offset(w * 0.32, h * 1.03), w * 0.66, Yumi.lime,
          0.13);
      _blob(canvas, size, Offset(w * 1.02, h * 0.92), w * 0.5,
          const Color(0xFF7A4B3A), 0.16);
    } else {
      _blob(canvas, size, Offset(-w * 0.06, h * 0.02), w * 0.78,
          const Color(0xFFF0B89A), 0.42);
      _blob(canvas, size, Offset(w * 1.06, h * 0.10), w * 0.66,
          const Color(0xFFBBDCC3), 0.44);
      _blob(canvas, size, Offset(w * 0.30, h * 1.02), w * 0.72, Yumi.lime,
          0.26);
      _blob(canvas, size, Offset(w * 1.02, h * 0.90), w * 0.56,
          const Color(0xFFF2C6BE), 0.34);
      _blob(canvas, size, Offset(w * 0.5, h * 0.46), w * 0.9,
          const Color(0xFFFFFDF5), 0.30);
    }

    // 细点阵纸纹
    final dot = Paint()
      ..color = (dark ? Colors.white : Yumi.ink).withValues(alpha: dark ? 0.045 : 0.06);
    const step = 26.0;
    for (var y = 13.0; y < h; y += step) {
      for (var x = 13.0; x < w; x += step) {
        canvas.drawCircle(Offset(x, y), 1.1, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter oldDelegate) => oldDelegate.dark != dark;
}