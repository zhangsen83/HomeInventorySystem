import 'dart:async';

import 'package:flutter/material.dart';

/// Scale 0.6->1, 8 px rise and fade over 450 ms after [delay]; plays once.
/// [center] is the scale origin in the 180x160 art canvas (CSS fill-box centre).
class PopIn extends StatefulWidget {
  const PopIn({
    super.key,
    required this.delay,
    required this.child,
    this.center = const Offset(90, 80),
  });
  final Duration delay;
  final Widget child;
  final Offset center;

  @override
  State<PopIn> createState() => _PopInState();
}

class _PopInState extends State<PopIn> with SingleTickerProviderStateMixin {
  static const _pop = Duration(milliseconds: 450);
  late final AnimationController _c;
  late final Animation<double> _t;

  @override
  void initState() {
    super.initState();
    // The delay is part of the timeline (no Timer), so tests need no pending-timer cleanup.
    final total = widget.delay + _pop;
    _c = AnimationController(vsync: this, duration: total);
    _t = CurvedAnimation(
      parent: _c,
      curve: Interval(
        widget.delay.inMilliseconds / total.inMilliseconds,
        1,
        curve: const Cubic(0.2, 0.9, 0.3, 1.2),
      ),
    );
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
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _t,
      child: widget.child,
      builder: (context, child) {
        final t = _t.value;
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 8 * (1 - t)),
            child: Transform.scale(
              scale: 0.6 + 0.4 * t,
              alignment: Alignment(
                (widget.center.dx - 90) / 90,
                (widget.center.dy - 80) / 80,
              ),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Gentle 4 px bob, 3 s loop, starting 1600 ms after first build.
class Floating extends StatefulWidget {
  const Floating({super.key, required this.child});
  final Widget child;

  @override
  State<Floating> createState() => _FloatingState();
}

class _FloatingState extends State<Floating>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(seconds: 3));
  }

  Timer? _timer;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || MediaQuery.disableAnimationsOf(context)) return;
    _started = true;
    _timer = Timer(const Duration(milliseconds: 1600), () => _c.repeat());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final v = _c.value < 0.5 ? _c.value * 2 : (1 - _c.value) * 2;
        return Transform.translate(
          offset: Offset(0, -4 * Curves.easeInOut.transform(v)),
          child: child,
        );
      },
    );
  }
}
