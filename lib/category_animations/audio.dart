// audio
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';



class AudioIconAnimation extends StatefulWidget {
  final double size;
  const AudioIconAnimation({super.key, this.size = 360.0});
  @override
  State<AudioIconAnimation> createState() => _AudioIconAnimationState();
}

class _AudioIconAnimationState extends State<AudioIconAnimation> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _elapsedMs = 0.0;
  static const double _cycleMs = 1510.0;
  static const List<double> _turn = [0, 27, 70, 78, 83, 89, 93, 101, 135, 168, 173, 179, 180, 180, 180, 180, 180, 180, 180, 180, 180, 180, 180, 180];
  static const List<List<double>> _hop = [
    [11, 4, 9], [13, 5, 10], [-22, -89, -17], [-34, -108, -27], [-37, -111, -29],
    [-39, -105, -31], [-32, -9, -25], [-32, -9, -25], [-11, -2, -9], [-8, -1, -7], [-3, -1, -3], [-1, 0, -2],
  ];
  static final List<List<double>> _note = [...List.generate(11, (_) => const [0.0, 0.0, 0.0]), ..._hop, const [0.0, 0.0, 0.0]];
  @override
  void initState() { super.initState(); _ticker = createTicker((elapsed) { setState(() => _elapsedMs = elapsed.inMicroseconds / 1000.0); })..start(); }
  @override
  void dispose() { _ticker.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final p = ((_elapsedMs % _cycleMs) / _cycleMs) * 23.0;
    final i = p.floor().clamp(0, 22), f = p - p.floor();
    double mix(double a, double b) => a + (b - a) * f;
    final spinDeg = mix(_turn[i], _turn[i + 1]);
    final noteA = _note[i], noteB = _note[i + 1];
    final noteX = mix(noteA[0], noteB[0]), noteY = mix(noteA[1], noteB[1]), noteTiltDeg = mix(noteA[2], noteB[2]);
    return SizedBox(width: widget.size, height: widget.size, child: FittedBox(fit: BoxFit.contain,
      child: SizedBox(width: 646, height: 654, child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _SquarePainter(angleDeg: spinDeg, color: const Color(0xFFFF7300)))),
        Positioned(left: 311 - 174, top: 388 - 174, child: Container(width: 348, height: 348,
          decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.14), blurRadius: 18, spreadRadius: 1, offset: const Offset(2, 4))]),
          child: ClipOval(child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 17, sigmaY: 17), child: Stack(fit: StackFit.expand, children: [
            Container(color: const Color(0xFFFDFDFD).withValues(alpha: 0.65)),
            CustomPaint(painter: _FrostedSquarePainter(angleDeg: spinDeg, offsetX: -(311.0 - 174.0), offsetY: -(388.0 - 174.0))),
            Container(color: Colors.white.withValues(alpha: 0.04)),
          ]))),
        )),
        Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _LensRingPainter()))),
        Positioned.fill(child: CustomPaint(painter: _MusicNotePainter(dx: noteX, dy: noteY, tiltDeg: noteTiltDeg))),
      ]))),
    );
  }
}

class _SquarePainter extends CustomPainter {
  final double angleDeg; final Color color;
  _SquarePainter({required this.angleDeg, required this.color});
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save(); canvas.translate(390, 306); canvas.rotate(angleDeg * math.pi / 180.0); canvas.translate(-390, -306);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(218.5, 134.5, 343, 343), const Radius.circular(52)), Paint()..color = color..isAntiAlias = true);
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _SquarePainter oldDelegate) => oldDelegate.angleDeg != angleDeg || oldDelegate.color != color;
}

class _FrostedSquarePainter extends CustomPainter {
  final double angleDeg, offsetX, offsetY;
  _FrostedSquarePainter({required this.angleDeg, required this.offsetX, required this.offsetY});
  @override
  void paint(Canvas canvas, Size size) {
    // Create the blur layer in the lens' local coordinates first. Applying
    // the offset before saveLayer shifted its bounds with the drawing
    // transform and could clip the moving orange square at some angles.
    canvas.save();
    canvas.saveLayer(
      Offset.zero & size,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: 17.0,
          sigmaY: 17.0,
          tileMode: TileMode.clamp,
        ),
    );

    // Map the square's fixed home coordinates into the lens and rotate
    // around the same centre used by _SquarePainter. These transforms are
    // recalculated from angleDeg on every frame; they never accumulate.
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

    // Restore the filtered layer and the painter's transform state.
    canvas.restore();
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _FrostedSquarePainter oldDelegate) => oldDelegate.angleDeg != angleDeg || oldDelegate.offsetX != offsetX || oldDelegate.offsetY != offsetY;
}

class _LensRingPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) => canvas.drawCircle(const Offset(311, 388), 173, Paint()..color = const Color(0xFFC9CEDE).withValues(alpha: 0.55)..style = PaintingStyle.stroke..strokeWidth = 3.0..isAntiAlias = true);
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MusicNotePainter extends CustomPainter {
  final double dx, dy, tiltDeg;
  _MusicNotePainter({required this.dx, required this.dy, required this.tiltDeg});
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save(); canvas.translate(dx, dy); canvas.translate(370, 372); canvas.rotate(tiltDeg * math.pi / 180.0); canvas.translate(-370, -372);
    final notePath = Path()..addOval(Rect.fromCenter(center: const Offset(350, 408), width: 74, height: 70))
      ..moveTo(371, 301)..quadraticBezierTo(371, 290, 383, 293)..lineTo(428, 303)..quadraticBezierTo(437, 305, 437, 314)
      ..lineTo(437, 342)..quadraticBezierTo(437, 352, 427, 350)..lineTo(387, 341)..lineTo(387, 408)..lineTo(371, 408)..close();
    canvas.save(); canvas.translate(2, 4);
    canvas.drawPath(notePath, Paint()..color = Colors.black.withValues(alpha: 0.14)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0)..isAntiAlias = true);
    canvas.restore();
    canvas.drawPath(notePath, Paint()..color = Colors.white..isAntiAlias = true);
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _MusicNotePainter oldDelegate) => oldDelegate.dx != dx || oldDelegate.dy != dy || oldDelegate.tiltDeg != tiltDeg;
}
