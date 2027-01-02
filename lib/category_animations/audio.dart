import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Folderly Audio category animation.
///
/// Replace lib/category_animations/audio.dart with this file.
/// It keeps the existing AudioIconAnimation(size: 48) API used by look.dart.
class AudioIconAnimation extends StatefulWidget {
  final double size;

  const AudioIconAnimation({
    super.key,
    this.size = 360,
  });

  @override
  State<AudioIconAnimation> createState() => _AudioIconAnimationState();
}

class _AudioIconAnimationState extends State<AudioIconAnimation>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _elapsedSeconds = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      setState(() {
        _elapsedSeconds = elapsed.inMicroseconds / 1000000;
      });
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final phase = _elapsedSeconds * 2 * math.pi / 2.8;
    final guitarAngle = 25 + 3 * math.sin(phase);
    final guitarLift = 3.5 * (1 + math.sin(phase - .7)) / 2;
    final noteBounce = 5.5 * math.sin(phase * 1.35);

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: CustomPaint(
        painter: _GuitarPainter(
          guitarAngle: guitarAngle,
          guitarLift: guitarLift,
          noteBounce: noteBounce,
          phase: phase,
        ),
      ),
    );
  }
}

class _GuitarPainter extends CustomPainter {
  final double guitarAngle;
  final double guitarLift;
  final double noteBounce;
  final double phase;

  const _GuitarPainter({
    required this.guitarAngle,
    required this.guitarLift,
    required this.noteBounce,
    required this.phase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width, size.height) / 300;
    canvas.save();
    canvas.translate(
      (size.width - 300 * scale) / 2,
      (size.height - 300 * scale) / 2,
    );
    canvas.scale(scale);

    // Guitar is tilted so its neck points upper-right at about 65°
    // above the right-facing horizontal.
    canvas.save();
    canvas.translate(150, 150 + guitarLift);
    canvas.rotate(guitarAngle * math.pi / 180);
    canvas.translate(-150, -150);
    _drawGuitar(canvas);
    canvas.restore();

    _drawMusicNote(
      canvas,
      const Offset(225, 91 + 0),
      0.82,
      .15 * math.sin(phase),
    );
    _drawMusicNote(
      canvas,
      Offset(91, 205 + noteBounce),
      .68,
      -.18 * math.sin(phase + .8),
    );
    _drawMusicNote(
      canvas,
      Offset(192, 245 - noteBounce * .45),
      .53,
      .12 * math.sin(phase + 1.4),
    );

    _drawSparkle(canvas, const Offset(220, 145), .8 + .2 * math.sin(phase));
    _drawSparkle(canvas, const Offset(78, 133), .65 + .2 * math.sin(phase + 1));
    _drawSparkle(canvas, const Offset(176, 53), .7 + .2 * math.sin(phase + 2));

    canvas.restore();
  }

  void _drawGuitar(Canvas canvas) {
    // Soft cast shadow behind the guitar.
    final shadowPath = _guitarBodyPath().shift(const Offset(2, 5));
    canvas.drawPath(
      shadowPath,
      Paint()
        ..color = const Color(0x332D170D)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    // Neck and fretboard.
    final neckRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(137, 34, 26, 157),
      const Radius.circular(9),
    );
    canvas.drawRRect(
      neckRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFF71351F),
            Color(0xFFC77A43),
            Color(0xFF71351F),
          ],
        ).createShader(const Rect.fromLTWH(137, 34, 26, 157)),
    );

    final fretboardRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(141, 35, 18, 156),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      fretboardRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFF202632),
            Color(0xFF59616D),
            Color(0xFF202632),
          ],
        ).createShader(const Rect.fromLTWH(141, 35, 18, 156)),
    );

    final fretPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF9AA2AC), Color(0xFFFFFFFF), Color(0xFF8B929A)],
      ).createShader(const Rect.fromLTWH(141, 35, 18, 156))
      ..strokeWidth = 1.4;

    for (int i = 1; i <= 8; i++) {
      final y = 35 + i * 17.0;
      canvas.drawLine(Offset(141, y), Offset(159, y), fretPaint);
    }

    // Headstock.
    final head = RRect.fromRectAndRadius(
      const Rect.fromLTWH(130, 19, 40, 34),
      const Radius.circular(11),
    );
    canvas.drawRRect(
      head,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFFC477),
            Color(0xFFFF861F),
            Color(0xFFB83C0B),
          ],
        ).createShader(const Rect.fromLTWH(130, 19, 40, 34)),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(134, 22, 10, 25),
        const Radius.circular(5),
      ),
      Paint()..color = const Color(0x55FFFFFF),
    );

    for (final p in const [
      Offset(130, 27),
      Offset(130, 44),
      Offset(170, 27),
      Offset(170, 44),
    ]) {
      canvas.drawCircle(
        p,
        3.2,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFFFFFFFF), Color(0xFF929DA8)],
          ).createShader(Rect.fromCircle(center: p, radius: 3.2)),
      );
    }

    // Orange glossy guitar body.
    final bodyPath = _guitarBodyPath();
    canvas.drawPath(
      bodyPath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFFC16D),
            Color(0xFFFF8B24),
            Color(0xFFF15B0B),
            Color(0xFFB93208),
          ],
          stops: [0, .27, .7, 1],
        ).createShader(const Rect.fromLTWH(88, 155, 124, 123)),
    );

    // Gloss highlight.
    canvas.save();
    canvas.clipPath(bodyPath);
    canvas.drawOval(
      const Rect.fromLTWH(103, 162, 49, 28),
      Paint()
        ..color = const Color(0x66FFFFFF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.drawOval(
      const Rect.fromLTWH(94, 184, 20, 48),
      Paint()..color = const Color(0x22FFFFFF),
    );
    canvas.restore();

    // Pale pickguard and sound hole.
    final pickguard = Path()
      ..moveTo(151, 190)
      ..cubicTo(176, 185, 190, 204, 185, 226)
      ..cubicTo(180, 246, 160, 249, 146, 236)
      ..cubicTo(157, 224, 158, 207, 151, 190)
      ..close();
    canvas.drawPath(
      pickguard,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFFF5E4), Color(0xFFE5C9A5)],
        ).createShader(const Rect.fromLTWH(145, 185, 45, 65)),
    );

    canvas.drawCircle(
      const Offset(150, 211),
      10,
      Paint()..color = const Color(0xFF6B3820),
    );
    canvas.drawCircle(
      const Offset(150, 211),
      7,
      Paint()..color = const Color(0xFF211B19),
    );

    // Bridge.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(137, 251, 27, 7),
        const Radius.circular(3),
      ),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFFFFFF), Color(0xFF9FA7AE)],
        ).createShader(const Rect.fromLTWH(137, 251, 27, 7)),
    );

    // Six fine strings, from headstock to bridge.
    final stringPaint = Paint()
      ..color = const Color(0xFFEFE4D2)
      ..strokeWidth = .8;
    for (int i = 0; i < 6; i++) {
      final x = 143 + i * 2.8;
      canvas.drawLine(Offset(x, 36), Offset(139 + i * 4.4, 254), stringPaint);
    }
  }

  Path _guitarBodyPath() {
    return Path()
      ..moveTo(145, 157)
      ..cubicTo(119, 147, 94, 161, 91, 184)
      ..cubicTo(88, 199, 100, 207, 100, 219)
      ..cubicTo(100, 236, 88, 246, 94, 264)
      ..cubicTo(101, 286, 132, 288, 150, 273)
      ..cubicTo(168, 288, 199, 286, 206, 264)
      ..cubicTo(212, 246, 200, 236, 200, 219)
      ..cubicTo(200, 207, 212, 199, 209, 184)
      ..cubicTo(206, 161, 181, 147, 155, 157)
      ..close();
  }

  void _drawMusicNote(Canvas canvas, Offset center, double scale, double tilt) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(tilt);
    canvas.scale(scale);

    final note = Path()
      ..addOval(
        Rect.fromCenter(
          center: const Offset(-7, 12),
          width: 19,
          height: 15,
        ),
      )
      ..moveTo(1, 10)
      ..lineTo(1, -17)
      ..quadraticBezierTo(1, -21, 5, -20)
      ..lineTo(22, -16)
      ..lineTo(22, -8)
      ..lineTo(7, -12)
      ..lineTo(7, 10)
      ..close();

    canvas.drawPath(
      note,
      Paint()
        ..color = const Color(0x33B94B0A)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.drawPath(
      note,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFB65C), Color(0xFFFF7918), Color(0xFFE94C08)],
        ).createShader(const Rect.fromLTWH(-18, -22, 42, 40)),
    );

    canvas.restore();
  }

  void _drawSparkle(Canvas canvas, Offset center, double scale) {
    final radius = 2.2 * scale;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFFFFB35B).withValues(alpha: .55 + .4 * scale)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawCircle(
      center,
      radius * .55,
      Paint()..color = const Color(0xFFFFD49A),
    );
  }

  @override
  bool shouldRepaint(covariant _GuitarPainter oldDelegate) {
    return oldDelegate.guitarAngle != guitarAngle ||
        oldDelegate.guitarLift != guitarLift ||
        oldDelegate.noteBounce != noteBounce ||
        oldDelegate.phase != phase;
  }
}
