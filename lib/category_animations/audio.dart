// Audio category animation recreated from the supplied reference video.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class AudioIconAnimation extends StatefulWidget {
  final double size;

  const AudioIconAnimation({super.key, this.size = 360.0});

  @override
  State<AudioIconAnimation> createState() => _AudioIconAnimationState();
}

class _AudioIconAnimationState extends State<AudioIconAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  // A complete gentle wobble-and-note-hop cycle.
  static const Duration _cycleDuration = Duration(milliseconds: 2500);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _cycleDuration,
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _piecewise(double t, List<double> stops, List<double> values) {
    for (var i = 0; i < stops.length - 1; i++) {
      if (t <= stops[i + 1]) {
        final local = ((t - stops[i]) / (stops[i + 1] - stops[i]))
            .clamp(0.0, 1.0);
        final eased = Curves.easeInOutCubic.transform(local);
        return ui.lerpDouble(values[i], values[i + 1], eased)!;
      }
    }
    return values.last;
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: 646,
          height: 654,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = _controller.value;

              // The orange tile makes a short, soft rocking motion and then
              // rests upright. Values are absolute angles, never accumulated.
              final squareAngle = _piecewise(
                t,
                const [0.0, 0.12, 0.25, 0.39, 0.52, 1.0],
                const [0.0, 17.0, -15.0, 7.0, 0.0, 0.0],
              );

              // The white note rises through the glass, pauses briefly, and
              // settles back down. This reproduces the repeated hop in the
              // reference rather than rotating the note continuously.
              final noteY = _piecewise(
                t,
                const [0.0, 0.18, 0.34, 0.49, 0.64, 0.78, 1.0],
                const [0.0, -66.0, -82.0, -18.0, 0.0, 0.0, 0.0],
              );
              final noteTilt = _piecewise(
                t,
                const [0.0, 0.18, 0.34, 0.49, 0.64, 1.0],
                const [0.0, -18.0, -24.0, -8.0, 0.0, 0.0],
              );

              return Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _SquarePainter(angleDeg: squareAngle),
                    ),
                  ),

                  // Circular frosted-glass window. Its position and size stay
                  // fixed while the orange tile moves behind it.
                  Positioned(
                    left: 137,
                    top: 214,
                    child: Container(
                      width: 348,
                      height: 348,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.14),
                            blurRadius: 18,
                            spreadRadius: 1,
                            offset: const Offset(2, 4),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: BackdropFilter(
                          filter: ui.ImageFilter.blur(
                            sigmaX: 17,
                            sigmaY: 17,
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Container(
                                color: const Color(0xFFFDFDFD)
                                    .withValues(alpha: 0.65),
                              ),
                              CustomPaint(
                                painter: _FrostedSquarePainter(
                                  angleDeg: squareAngle,
                                  offsetX: -137,
                                  offsetY: -214,
                                ),
                              ),
                              Container(
                                color: Colors.white.withValues(alpha: 0.04),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(painter: _LensRingPainter()),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _MusicNotePainter(
                          dy: noteY,
                          tiltDeg: noteTilt,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SquarePainter extends CustomPainter {
  final double angleDeg;

  const _SquarePainter({required this.angleDeg});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(390, 306);
    canvas.rotate(angleDeg * math.pi / 180.0);
    canvas.translate(-390, -306);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(218.5, 134.5, 343, 343),
        const Radius.circular(52),
      ),
      Paint()
        ..color = const Color(0xFFFF7300)
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SquarePainter oldDelegate) =>
      oldDelegate.angleDeg != angleDeg;
}

class _FrostedSquarePainter extends CustomPainter {
  final double angleDeg;
  final double offsetX;
  final double offsetY;

  const _FrostedSquarePainter({
    required this.angleDeg,
    required this.offsetX,
    required this.offsetY,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Keep the blur layer in lens-local coordinates so its bounds do not
    // move or clip as the orange tile rocks behind the glass.
    canvas.saveLayer(
      Offset.zero & size,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: 17,
          sigmaY: 17,
          tileMode: TileMode.clamp,
        ),
    );

    canvas.save();
    canvas.translate(offsetX, offsetY);
    canvas.translate(390, 306);
    canvas.rotate(angleDeg * math.pi / 180.0);
    canvas.translate(-390, -306);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(218.5, 134.5, 343, 343),
        const Radius.circular(52),
      ),
      Paint()
        ..color = const Color(0xFFFF7300)
        ..isAntiAlias = true,
    );
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FrostedSquarePainter oldDelegate) =>
      oldDelegate.angleDeg != angleDeg ||
      oldDelegate.offsetX != offsetX ||
      oldDelegate.offsetY != offsetY;
}

class _LensRingPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      const Offset(311, 388),
      173,
      Paint()
        ..color = const Color(0xFFC9CEDE).withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(covariant _LensRingPainter oldDelegate) => false;
}

class _MusicNotePainter extends CustomPainter {
  final double dy;
  final double tiltDeg;

  const _MusicNotePainter({required this.dy, required this.tiltDeg});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(0, dy);
    canvas.translate(370, 372);
    canvas.rotate(tiltDeg * math.pi / 180.0);
    canvas.translate(-370, -372);

    final notePath = Path()
      ..addOval(
        Rect.fromCenter(
          center: const Offset(350, 408),
          width: 74,
          height: 70,
        ),
      )
      ..moveTo(371, 301)
      ..quadraticBezierTo(371, 290, 383, 293)
      ..lineTo(428, 303)
      ..quadraticBezierTo(437, 305, 437, 314)
      ..lineTo(437, 342)
      ..quadraticBezierTo(437, 352, 427, 350)
      ..lineTo(387, 341)
      ..lineTo(387, 408)
      ..lineTo(371, 408)
      ..close();

    canvas.save();
    canvas.translate(2, 4);
    canvas.drawPath(
      notePath,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3)
        ..isAntiAlias = true,
    );
    canvas.restore();

    canvas.drawPath(
      notePath,
      Paint()
        ..color = Colors.white
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MusicNotePainter oldDelegate) =>
      oldDelegate.dy != dy || oldDelegate.tiltDeg != tiltDeg;
}
