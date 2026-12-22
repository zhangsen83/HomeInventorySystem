import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/theme.dart';

/// Box-with-a-tick icon on a soft accent tile.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 96});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.accentSoft,
          borderRadius: BorderRadius.circular(size * 0.25),
          border: Border.all(color: AppColors.border, width: 2),
        ),
        child: Center(
          child: SizedBox.square(
              dimension: size * 62 / 96, child: CustomPaint(painter: _MarkPainter())),
        ),
      );
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 62, size.height / 62);
    Paint stroke(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
        Path()
          ..moveTo(10, 22)
          ..relativeLineTo(21, -10)
          ..relativeLineTo(21, 10)
          ..relativeLineTo(0, 22)
          ..lineTo(31, 54)
          ..lineTo(10, 44)
          ..close(),
        Paint()..color = AppColors.accent);
    canvas.drawPath(
        Path()
          ..moveTo(10, 22)
          ..relativeLineTo(21, 10)
          ..relativeLineTo(21, -10),
        stroke(AppColors.accentDark, 3));
    canvas.drawLine(const Offset(31, 32), const Offset(31, 54), stroke(AppColors.accentDark, 3));
    canvas.drawPath(
        Path()
          ..moveTo(37, 41)
          ..relativeLineTo(4, 4)
          ..relativeLineTo(8, -9),
        stroke(AppColors.bg, 4));
  }

  @override
  bool shouldRepaint(_MarkPainter old) => false;
}

class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.fontSize = 30});
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    TextStyle s(Color c) => GoogleFonts.fredoka(
        fontSize: fontSize, fontWeight: FontWeight.w600, color: c);
    return Text.rich(TextSpan(children: [
      TextSpan(text: 'sim', style: s(AppColors.accent)),
      TextSpan(text: 'pan', style: s(AppColors.text)),
    ]));
  }
}

class BrandHeader extends StatelessWidget {
  const BrandHeader({super.key});

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const LogoMark(size: 96),
          const SizedBox(height: 12),
          const Wordmark(),
          const SizedBox(height: 4),
          Text('Simple pantry. Less waste.',
              textAlign: TextAlign.center,
              style: GoogleFonts.figtree(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary)),
        ],
      );
}
