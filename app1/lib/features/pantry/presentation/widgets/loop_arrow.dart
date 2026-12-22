import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';

/// A hand-drawn arrow that loops once and points straight down. It draws itself in, the head
/// pops on, then it nudges a few times towards whatever sits below it. Its tip is at the bottom centre.
/// With reduce motion on it appears fully drawn and still.
class LoopArrow extends StatefulWidget {
  const LoopArrow({super.key});

  static const size = Size(80, 136);

  @override
  State<LoopArrow> createState() => _LoopArrowState();
}

class _LoopArrowState extends State<LoopArrow> with TickerProviderStateMixin {
  // 350 ms of stillness so the page settles first, then 1800 ms of drawing.
  late final _draw = AnimationController(vsync: this, duration: const Duration(milliseconds: 2150));
  static const _wait = 350 / 2150;
  late final _bob = AnimationController(vsync: this, duration: const Duration(milliseconds: 4800));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _draw.value = 1;
      return;
    }
    _draw.forward().then((_) {
      if (mounted) _bob.forward();
    });
  }

  @override
  void dispose() {
    _draw.dispose();
    _bob.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AnimatedBuilder(
      animation: Listenable.merge([_draw, _bob]),
      builder: (_, _) => Transform.translate(
        // Four nudges towards the button that fade out, then rest: endless motion would nag.
        offset: Offset(0, 5 * (1 - _bob.value) * (1 - math.cos(8 * math.pi * _bob.value)) / 2),
        child: CustomPaint(size: LoopArrow.size, painter: _ArrowPainter(((_draw.value - _wait) / (1 - _wait)).clamp(0, 1))),
      ),
    ),
  );
}

class _ArrowPainter extends CustomPainter {
  _ArrowPainter(this.t);
  final double t; // 0..1: the line draws over the first 80%, the head pops in the rest

  // Drawn in an 80 x 136 box: a long tail from near the text, one loop, then down to the tip
  // at (40, 130).
  static final _line = Path()
    ..moveTo(34, 4)
    ..cubicTo(40, 18, 14, 22, 18, 36)
    ..cubicTo(0, 62, 56, 66, 47, 86)
    ..cubicTo(41, 102, 18, 92, 28, 79)
    ..cubicTo(38, 66, 57, 92, 40, 130);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final drawn = Curves.easeOutCubic.transform((t / 0.8).clamp(0, 1));
    for (final m in _line.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * drawn), paint);
    }
    final head = Curves.easeOutBack.transform(((t - 0.8) / 0.2).clamp(0, 1));
    if (head > 0) {
      canvas
        ..save()
        ..translate(40, 130)
        ..scale(head)
        ..drawPath(
          Path()
            ..moveTo(-8, -9)
            ..lineTo(0, 1)
            ..lineTo(8, -9),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => old.t != t;
}
