import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/theme.dart';
import 'pop_in.dart';

// Mockup extras that are not in AppColors.
const _orange = Color(0xFFE08A3C);
const _amberBg = Color(0xFFFBEBD3);
const _greenBg = Color(0xFFE3F0E5);

/// Draws one mockup animation group on the full 180x160 canvas.
class _LayerPainter extends CustomPainter {
  const _LayerPainter(this.draw);
  final void Function(Canvas) draw;
  @override
  void paint(Canvas canvas, Size size) => draw(canvas);
  @override
  bool shouldRepaint(_LayerPainter old) => true; // the strike layer changes every frame
}

Paint _fill(Color c) => Paint()..color = c;
Paint _line(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

RRect _rr(double x, double y, double w, double h, double r) =>
    RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

/// White rounded card with a 3 px border, as used by all three pictures.
void _card(Canvas c, RRect r) {
  c.drawRRect(r, _fill(AppColors.card));
  c.drawRRect(r, _line(AppColors.border, 3));
}

void _bar(Canvas c, double x, double y, double w, double h, Color col) =>
    c.drawRRect(_rr(x, y, w, h, h / 2), _fill(col));

void _floor(Canvas c, double cy, double rx, double ry) => c.drawOval(
  Rect.fromCenter(center: Offset(90, cy), width: rx * 2, height: ry * 2),
  _fill(AppColors.border),
);

void _tick(Canvas c, double x, double y) {
  c.drawCircle(Offset(x, y), 14, _fill(AppColors.fresh));
  c.drawPath(
    Path()
      ..moveTo(x - 6, y)
      ..relativeLineTo(4, 4)
      ..relativeLineTo(8, -8),
    _line(Colors.white, 3),
  );
}

void _orangeFruit(Canvas c, double x, double y, double r, Path stem) {
  c.drawCircle(Offset(x, y), r, _fill(_orange));
  c.drawPath(stem, _line(AppColors.fresh, 3));
}

/// One animated group: pop-in at [delay], scaling about [center].
Widget _layer(
  int ms,
  Offset center,
  void Function(Canvas) draw, {
  Widget Function(Widget)? wrap,
}) {
  Widget w = CustomPaint(
    painter: _LayerPainter(draw),
    size: const Size(180, 160),
  );
  if (wrap != null) w = wrap(w);
  return PopIn(
    delay: Duration(milliseconds: ms),
    center: center,
    child: w,
  );
}

Widget _tickLayer(double x, double y) => _layer(
  1100,
  Offset(x, y),
  (c) => _tick(c, x, y),
  wrap: (w) => Floating(child: w),
);

Widget _canvas(List<Widget> layers) => FittedBox(
  child: SizedBox(width: 180, height: 160, child: Stack(children: layers)),
);

class FridgeArt extends StatelessWidget {
  const FridgeArt({super.key});

  @override
  Widget build(BuildContext context) => _canvas([
    _layer(100, const Offset(90, 148), (c) => _floor(c, 148, 70, 7)),
    _layer(100, const Offset(90, 84), (c) {
      _card(c, _rr(45, 20, 90, 128, 12));
      c.drawRRect(_rr(45, 20, 90, 44, 12), _fill(AppColors.accentSoft));
      c.drawRect(const Rect.fromLTWH(45, 58, 90, 6), _fill(AppColors.border));
      _bar(c, 122, 32, 5, 18, AppColors.accent);
      _bar(c, 122, 74, 5, 22, AppColors.accent);
      _bar(c, 56, 118, 68, 8, AppColors.border);
    }),
    _layer(
      350,
      const Offset(68, 44),
      (c) => c.drawCircle(const Offset(68, 44), 9, _fill(AppColors.fresh)),
    ),
    _layer(
      500,
      const Offset(91, 45),
      (c) => c.drawRRect(_rr(84, 36, 14, 18, 4), _fill(AppColors.soon)),
    ),
    _layer(650, const Offset(68, 95), (c) {
      c.drawRRect(_rr(57, 80, 22, 30, 5), _fill(AppColors.bg));
      c.drawRRect(_rr(57, 80, 22, 30, 5), _line(AppColors.accent, 3));
    }),
    _layer(800, const Offset(98, 96), (c) {
      _orangeFruit(
        c,
        98,
        96,
        11,
        Path()
          ..moveTo(98, 85)
          ..relativeCubicTo(2, -5, 6, -6, 8, -5),
      );
    }),
    _tickLayer(150, 40),
  ]);
}

class ReceiptArt extends StatelessWidget {
  const ReceiptArt({super.key});

  @override
  Widget build(BuildContext context) => _canvas([
    _layer(100, const Offset(90, 148), (c) => _floor(c, 148, 70, 7)),
    _layer(100, const Offset(68, 90), (c) {
      final p = Path()
        ..moveTo(40, 40)
        ..relativeLineTo(56, 0)
        ..relativeLineTo(0, 100)
        ..relativeLineTo(-7, -5)
        ..relativeLineTo(-7, 5)
        ..relativeLineTo(-7, -5)
        ..relativeLineTo(-7, 5)
        ..relativeLineTo(-7, -5)
        ..relativeLineTo(-7, 5)
        ..relativeLineTo(-7, -5)
        ..relativeLineTo(-7, 5)
        ..close();
      c.drawPath(p, _fill(AppColors.card));
      c.drawPath(p, _line(AppColors.border, 3));
      _bar(c, 48, 52, 26, 5, AppColors.border);
      _bar(c, 48, 64, 38, 5, AppColors.border);
      _bar(c, 48, 76, 32, 5, AppColors.border);
      _bar(c, 48, 88, 36, 5, AppColors.border);
      _bar(c, 48, 108, 18, 6, AppColors.text);
      _bar(c, 72, 108, 16, 6, AppColors.accent);
    }),
    _layer(350, const Offset(130, 111), (c) {
      c.drawPath(
        Path()
          ..moveTo(108, 92)
          ..relativeLineTo(22, -10)
          ..relativeLineTo(22, 10)
          ..relativeLineTo(0, 26)
          ..relativeLineTo(-22, 12)
          ..relativeLineTo(-22, -12)
          ..close(),
        _fill(AppColors.accent),
      );
      final shade = _line(AppColors.accentDark, 3);
      c.drawPath(
        Path()
          ..moveTo(108, 92)
          ..relativeLineTo(22, 10)
          ..relativeLineTo(22, -10),
        shade,
      );
      c.drawLine(const Offset(130, 102), const Offset(130, 130), shade);
    }),
    _layer(
      500,
      const Offset(114, 62),
      (c) => c.drawCircle(const Offset(114, 62), 9, _fill(AppColors.fresh)),
    ),
    _layer(
      650,
      const Offset(134.5, 55),
      (c) => c.drawRRect(_rr(128, 46, 13, 18, 4), _fill(AppColors.soon)),
    ),
    _layer(800, const Offset(150, 66), (c) {
      _orangeFruit(
        c,
        150,
        66,
        9,
        Path()
          ..moveTo(150, 57)
          ..relativeCubicTo(2, -4, 5, -5, 7, -4),
      );
    }),
    _tickLayer(40, 30),
  ]);
}

class UseFirstArt extends StatelessWidget {
  const UseFirstArt({super.key});

  static void _chip(
    Canvas c,
    double y,
    double w,
    Color chipBg,
    Color fg,
    String label,
  ) {
    c.drawCircle(Offset(52, y), 8, _fill(AppColors.accentSoft));
    _bar(c, 66, y - 4, w, 7, AppColors.text);
    c.drawRRect(_rr(114, y - 7, 26, 14, 7), _fill(chipBg));
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: GoogleFonts.figtree(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // SVG text baseline sits at y+4 (e.g. y=60 for the row at 56).
    tp.paint(
      c,
      Offset(
        127 - tp.width / 2,
        y + 4 - tp.computeDistanceToActualBaseline(TextBaseline.alphabetic),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _canvas([
    _layer(100, const Offset(90, 150), (c) => _floor(c, 150, 70, 6)),
    _layer(100, const Offset(90, 81), (c) {
      _card(c, _rr(30, 16, 120, 130, 14));
      _bar(c, 44, 28, 46, 7, AppColors.accent);
    }),
    _layer(
      350,
      const Offset(92, 56),
      (c) => _chip(c, 56, 40, AppColors.urgentBg, AppColors.urgent, '1d'),
    ),
    const _Strike(),
    _layer(
      350,
      const Offset(92, 73),
      (c) => c.drawRect(
        const Rect.fromLTWH(44, 72, 96, 2),
        _fill(AppColors.border),
      ),
    ),
    _layer(
      500,
      const Offset(92, 90),
      (c) => _chip(c, 90, 34, _amberBg, AppColors.soon, '3d'),
    ),
    _layer(
      500,
      const Offset(92, 107),
      (c) => c.drawRect(
        const Rect.fromLTWH(44, 106, 96, 2),
        _fill(AppColors.border),
      ),
    ),
    _layer(
      650,
      const Offset(92, 124),
      (c) => _chip(c, 124, 42, _greenBg, AppColors.fresh, '9d'),
    ),
    _tickLayer(150, 20),
  ]);
}

/// The green strike across the first item: draws left to right, 350 ms from 950 ms.
class _Strike extends StatefulWidget {
  const _Strike();

  @override
  State<_Strike> createState() => _StrikeState();
}

class _StrikeState extends State<_Strike> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    ); // 950 ms delay + 350 ms draw
  }

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || MediaQuery.disableAnimationsOf(context)) return;
    _started = true;
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return PopIn(
      delay: const Duration(milliseconds: 350),
      center: const Offset(92, 56),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          // Mockup: dasharray 60 over a 46 long path, ease-out, so the line is whole at ~77%.
          final t = still
              ? 1.0
              : ((_c.value * 1300 - 950) / 350).clamp(0.0, 1.0);
          final len = (60 * Curves.easeOut.transform(t)).clamp(0.0, 46.0);
          return CustomPaint(
            size: const Size(180, 160),
            painter: _LayerPainter((c) {
              if (len > 0) {
                c.drawLine(
                  const Offset(64, 56),
                  Offset(64 + len, 56),
                  _line(AppColors.fresh, 3),
                );
              }
            }),
          );
        },
      ),
    );
  }
}
