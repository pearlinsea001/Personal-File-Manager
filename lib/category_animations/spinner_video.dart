// spinner video
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';



class SpinningDiscLoader extends StatefulWidget {
  final double size;
  const SpinningDiscLoader({super.key, this.size = 360.0});
  @override
  State<SpinningDiscLoader> createState() => _SpinningDiscLoaderState();
}

class _SpinningDiscLoaderState extends State<SpinningDiscLoader>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _elapsedMs = 0.0;
  static const double _durationMs = 3575.0;
  static const List<double> _angle = [
    21.0, 21.7, 16.7, 11.0, 6.7, 13.0, 18.0, 23.0, 23.0, 19.7, 13.7, 7.3,
    2.3, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 6.0, 13.7, 22.7, 25.0, 24.0,
    15.0, 9.7, 8.3, 17.0, 23.0, 26.7, 23.0, 14.0, 5.7, 0.7, 0.3, 0.0, 0.0,
    0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 9.3, 17.7, 24.3, 23.7, 15.3, 7.7, 4.7,
    12.0, 21.0, 25.3, 24.3, 19.0, 10.3, 4.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
    0.0, 0.0, 0.7, 5.7, 14.3, 22.3, 25.0, 24.3, 15.3, 7.7, 2.0, 10.3, 19.3,
    25.7, 23.7, 19.7, 11.0, 4.3, 0.0, 0.0, 0.0,
  ];
  static const List<double> _scale = [
    0.947, 0.957, 0.972, 0.985, 0.984, 0.971, 0.953, 0.946, 0.951, 0.972,
    0.987, 0.997, 1.000, 1.000, 1.000, 1.000, 0.999, 1.000, 0.996, 0.989,
    0.973, 0.961, 0.951, 0.956, 0.968, 0.986, 0.989, 0.984, 0.958, 0.941,
    0.933, 0.956, 0.981, 0.999, 1.000, 1.000, 1.000, 1.000, 0.999, 1.000,
    0.996, 0.994, 0.986, 0.980, 0.967, 0.957, 0.961, 0.971, 0.989, 0.994,
    0.990, 0.968, 0.943, 0.932, 0.943, 0.971, 0.991, 1.000, 0.999, 1.000,
    0.999, 1.000, 0.999, 1.000, 1.000, 0.996, 0.985, 0.970, 0.960, 0.956,
    0.963, 0.973, 0.986, 0.991, 0.992, 0.970, 0.947, 0.936, 0.951, 0.972,
    0.987, 0.995, 0.999, 0.999, 1.000,
  ];

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      setState(() => _elapsedMs = elapsed.inMicroseconds / 1000.0);
    })..start();
  }
  @override
  void dispose() { _ticker.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final count = math.min(_angle.length, _scale.length);
    final p = ((_elapsedMs % _durationMs) / _durationMs) * count;
    final i = p.floor() % count;
    final j = (i + 1) % count;
    final f = p - p.floor();
    final angleDeg = _angle[i] + (_angle[j] - _angle[i]) * f;
    final discScale = _scale[i] + (_scale[j] - _scale[i]) * f;
    return SizedBox(
      width: widget.size, height: widget.size,
      child: CustomPaint(painter: _SpinningDiscPainter(angleDeg: angleDeg, discScale: discScale)),
    );
  }
}

class _SpinningDiscPainter extends CustomPainter {
  final double angleDeg, discScale;
  _SpinningDiscPainter({required this.angleDeg, required this.discScale});

  @override
  void paint(Canvas canvas, Size size) {
    final scaleX = size.width / 520.0;
    final scaleY = size.height / 504.0;
    final scale = math.min(scaleX, scaleY);
    final offsetX = (size.width - 520.0 * scale) / 2.0;
    final offsetY = (size.height - 504.0 * scale) / 2.0;
    canvas.save();
    canvas.translate(offsetX, offsetY);
    canvas.scale(scale, scale);
    canvas.save();
    canvas.translate(228.0, 265.0);
    canvas.scale(discScale, discScale);
    canvas.translate(-228.0, -265.0);
    final discPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addOval(Rect.fromCircle(center: const Offset(228, 265), radius: 129))
      ..addOval(Rect.fromCircle(center: const Offset(228, 265), radius: 24));
    canvas.drawPath(discPath, Paint()..color = const Color(0xFF2C46FF)..isAntiAlias = true);
    canvas.restore();

    canvas.save();
    canvas.translate(228.0, 265.0);
    canvas.rotate(angleDeg * math.pi / 180.0);
    canvas.translate(-228.0, -265.0);
    final wedgePath = Path()
      ..moveTo(241, 97)..quadraticBezierTo(241, 79, 259, 82)
      ..cubicTo(335, 95, 392, 152, 405, 229)
      ..quadraticBezierTo(408, 247, 390, 247)..lineTo(257, 247)
      ..quadraticBezierTo(241, 247, 241, 231)..close();
    final glassShader = ui.Gradient.radial(
      const Offset(241, 247), 168.0,
      const [Color(0xFF5064FF), Color(0xFF5A6DFF), Color(0xFF8C98FF), Color(0xFFD3D7FF)],
      const [0.0, 0.45, 0.75, 1.0],
    );
    canvas.drawPath(wedgePath, Paint()..shader = glassShader
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.0)..isAntiAlias = true);
    canvas.restore();
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _SpinningDiscPainter oldDelegate) =>
      oldDelegate.angleDeg != angleDeg || oldDelegate.discScale != discScale;
}
