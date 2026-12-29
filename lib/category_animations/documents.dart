// documents
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';



class DocumentsPencilAnimation extends StatefulWidget {
  final double size;

  const DocumentsPencilAnimation({super.key, this.size = 360.0});

  @override
  State<DocumentsPencilAnimation> createState() =>
      _DocumentsPencilAnimationState();
}

class _DocumentsPencilAnimationState extends State<DocumentsPencilAnimation>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _elapsedSec = 0.0;

  static const double _cycle = 59.0; // frames at 12 fps

  // Pencil position [x, y, angleDeg] for each frame
  static const List<List<double>> _pose = [
    [253, 372, 23], [253, 372, 23], [249, 368, 23], [237, 347, 26],
    [237, 347, 26], [369, 174, 127], [398, 212, 151], [403, 250, 169],
    [397, 280, 182], [387, 302, 192], [372, 327, 202], [369, 333, 204],
    [369, 335, 205], [370, 335, 205], [371, 336, 205], [373, 337, 206],
    [376, 338, 206], [381, 340, 207], [399, 349, 210], [413, 357, 214],
    [420, 368, 218], [422, 376, 222], [423, 384, 225], [424, 386, 226],
    [424, 388, 227], [424, 389, 227], [424, 389, 228], [422, 391, 228],
    [416, 395, 228], [407, 400, 226], [384, 405, 215], [370, 399, 206],
    [371, 382, 192], [393, 362, 174], [366, 269, 116], [315, 264, 78],
    [276, 313, 46], [260, 356, 29], [253, 372, 23],
  ];

  static const List<List<double>> _head = [
    [0, 0], [1, 0], [3, 30], [5, 95], [7, 130], [10, 164], [59, 164],
  ];
  static const List<List<double>> _tail = [
    [0, 0], [8, 0], [10, 90], [29, 100], [35, 152], [36, 164], [59, 164],
  ];
  static const List<List<double>> _right = [
    [0, 0], [14, 0], [17, 229], [20, 292], [22, 313], [59, 313],
  ];
  static const List<List<double>> _left = [
    [0, 224], [44, 224], [49, 313], [59, 313],
  ];

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      setState(() => _elapsedSec = elapsed.inMicroseconds / 1e6);
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  double _at(List<List<double>> a, double f) {
    int i = a.indexWhere((p) => p[0] > f);
    if (i <= 0) i = a.length - 1;
    final f0 = a[i - 1][0];
    final v0 = a[i - 1][1];
    final f1 = a[i][0];
    final v1 = a[i][1];
    return v0 + (v1 - v0) * (f - f0) / (f1 - f0);
  }

  @override
  Widget build(BuildContext context) {
    final f = (_elapsedSec * 12.0) % _cycle;
    final i = f.floor();
    final k = f - i;
    final a = _pose[math.min(i, _pose.length - 1)];
    final b = _pose[i + 1 < _pose.length ? i + 1 : _pose.length - 1];
    final x = a[0] + (b[0] - a[0]) * k;
    final y = a[1] + (b[1] - a[1]) * k;
    final angleDelta = ((b[2] - a[2] + 540.0) % 360.0) - 180.0;
    final angleDeg = a[2] + angleDelta * k;

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: CustomPaint(
        painter: _DocumentsPencilPainter(
          pencilX: x,
          pencilY: y,
          pencilAngleDeg: angleDeg,
          tickHead: _at(_head, f),
          tickTail: _at(_tail, f),
          lineLeft: _at(_left, f),
          lineRight: _at(_right, f),
          showLine: _at(_right, f) > _at(_left, f) && f < 49.0,
        ),
      ),
    );
  }
}

class _DocumentsPencilPainter extends CustomPainter {
  final double pencilX, pencilY, pencilAngleDeg;
  final double tickHead, tickTail, lineLeft, lineRight;
  final bool showLine;

  _DocumentsPencilPainter({
    required this.pencilX,
    required this.pencilY,
    required this.pencilAngleDeg,
    required this.tickHead,
    required this.tickTail,
    required this.lineLeft,
    required this.lineRight,
    required this.showLine,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final scaleX = size.width / 580.0;
    final scaleY = size.height / 572.0;
    final scale = math.min(scaleX, scaleY);
    final offsetX = (size.width - 580.0 * scale) / 2.0;
    final offsetY = (size.height - 572.0 * scale) / 2.0;
    canvas.save();
    canvas.translate(offsetX, offsetY);
    canvas.scale(scale, scale);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(159, 121, 308, 340),
        const Radius.circular(35),
      ),
      Paint()..color = const Color(0xFFB1D6FF)..isAntiAlias = true,
    );

    final whiteLinePaint = Paint()
      ..color = const Color(0xFFFDFDFD)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 20.0
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawLine(const Offset(219, 192), const Offset(402, 192), whiteLinePaint);
    if (showLine) {
      canvas.drawLine(Offset(lineLeft, 268), Offset(lineRight, 268), whiteLinePaint);
    }

    if (tickHead - tickTail > 0.5) {
      final tickPath = Path()
        ..moveTo(320, 312)
        ..lineTo(340, 340)
        ..lineTo(432, 254);
      final tickPaint = Paint()
        ..color = const Color(0xFF0F7DFD)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 20.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true;
      for (final metric in tickPath.computeMetrics()) {
        final start = tickTail.clamp(0.0, metric.length);
        final end = tickHead.clamp(0.0, metric.length);
        if (end > start) canvas.drawPath(metric.extractPath(start, end), tickPaint);
      }
    }

    canvas.save();
    canvas.translate(pencilX, pencilY);
    canvas.rotate(pencilAngleDeg * math.pi / 180.0);
    final pencilPath = Path()
      ..moveTo(-142, -30)..lineTo(125, -30)..lineTo(164, -5)
      ..lineTo(164, 5)..lineTo(125, 30)..lineTo(-142, 30)..close();
    const pencilColor = Color(0xFF00224E);
    canvas.drawPath(pencilPath, Paint()..color = pencilColor..isAntiAlias = true);
    canvas.drawPath(
      pencilPath,
      Paint()..color = pencilColor..style = PaintingStyle.stroke
        ..strokeWidth = 16.0..strokeJoin = StrokeJoin.round..isAntiAlias = true,
    );
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DocumentsPencilPainter oldDelegate) =>
      oldDelegate.pencilX != pencilX || oldDelegate.pencilY != pencilY ||
      oldDelegate.pencilAngleDeg != pencilAngleDeg || oldDelegate.tickHead != tickHead ||
      oldDelegate.tickTail != tickTail || oldDelegate.lineLeft != lineLeft ||
      oldDelegate.lineRight != lineRight || oldDelegate.showLine != showLine;
}
