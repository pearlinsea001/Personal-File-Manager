// image
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';



class GalleryIconAnimation extends StatefulWidget {
  final double size;
  const GalleryIconAnimation({super.key, this.size = 360.0});
  @override
  State<GalleryIconAnimation> createState() => _GalleryIconAnimationState();
}

class _GalleryIconAnimationState extends State<GalleryIconAnimation> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _elapsedMs = 0.0;
  static const List<double> _turn = [-45, -43, -36, -32, -28, -21, -17, -10, -5, -1, 0, 0, 0, 0, 0, 2, 5, 8, 14, 19, 25, 31, 36, 43, 45];
  static const List<List<double>> _tilt = [[0, 0], [3, 0], [5, 24], [8, -4], [10, 0], [27, 0], [29, -22], [32, 5], [34, 0], [48, 0]];
  @override
  void initState() { super.initState(); _ticker = createTicker((elapsed) { setState(() => _elapsedMs = elapsed.inMicroseconds / 1000.0); })..start(); }
  @override
  void dispose() { _ticker.dispose(); super.dispose(); }
  double _interpolateTurn(double f) {
    final g = f % 24.0; final i = g.floor(); final frac = g - i;
    return _turn[i] + (_turn[(i + 1) % _turn.length] - _turn[i]) * frac;
  }
  double _interpolateTilt(double f) {
    final t = f % 48.0; int j = _tilt.indexWhere((p) => p[0] > t); if (j <= 0) j = _tilt.length - 1;
    final f0 = _tilt[j - 1][0], v0 = _tilt[j - 1][1], f1 = _tilt[j][0], v1 = _tilt[j][1];
    final denom = (f1 - f0) == 0 ? 1.0 : (f1 - f0);
    return v0 + (v1 - v0) * (t - f0) / denom;
  }
  double _strokeDrawProgress(double f) {
    final t = f % 48.0;
    if (t >= 3.0 && t <= 11.0) return Curves.easeOutCubic.transform((t - 3.0) / 8.0);
    if (t >= 27.0 && t <= 35.0) return Curves.easeOutCubic.transform((t - 27.0) / 8.0);
    return 1.0;
  }
  @override
  Widget build(BuildContext context) {
    final f = (_elapsedMs / 1000.0) * 12.0;
    final angleDeg = _interpolateTurn(f);
    final cos2 = math.cos(2.0 * angleDeg * math.pi / 180.0);
    final glassScale = 1.0 + 0.11 * cos2 * cos2;
    final tiltDeg = _interpolateTilt(f);
    final drawProgress = _strokeDrawProgress(f);

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: 582,
          height: 564,
          child: Stack(
            children: [
              Positioned(
                left: 141,
                top: 133,
                child: Transform.rotate(
                  angle: -7.0 * math.pi / 180.0,
                  child: Container(
                    width: 300,
                    height: 300,
                    decoration: BoxDecoration(
                      color: const Color(0xFF66D15E),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 141,
                top: 133,
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..rotateZ(angleDeg * math.pi / 180.0)
                    ..scale(glassScale, glassScale),
                  child: Container(
                    width: 300,
                    height: 300,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.16),
                          blurRadius: 24,
                          spreadRadius: 2,
                          offset: const Offset(0, 8),
                        ),
                        BoxShadow(
                          color: const Color(0xFF287A24).withValues(alpha: 0.16),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFFDCF3E8).withValues(alpha: 0.42),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.6),
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _GalleryIconStrokePainter(
                    tiltDeg: tiltDeg,
                    drawProgress: drawProgress,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

}

class _GalleryIconStrokePainter extends CustomPainter {
  final double tiltDeg, drawProgress;
  _GalleryIconStrokePainter({required this.tiltDeg, required this.drawProgress});
  double _segmentProgress(double start, double end) {
    if (drawProgress <= start) return 0.0; if (drawProgress >= end) return 1.0;
    return (drawProgress - start) / (end - start);
  }
  void _drawTrimmedPath(Canvas canvas, Path source, Paint paint, double progress) {
    if (progress <= 0.0) return;
    if (progress >= 1.0) { canvas.drawPath(source, paint); return; }
    final trimmed = Path();
    for (final metric in source.computeMetrics()) { trimmed.addPath(metric.extractPath(0.0, metric.length * progress), Offset.zero); }
    canvas.drawPath(trimmed, paint);
  }
  @override
  void paint(Canvas canvas, Size size) {
    final liftY = -tiltDeg.abs() * 0.8;
    canvas.save(); canvas.translate(0.0, liftY); canvas.translate(291.0, 287.0); canvas.rotate(tiltDeg * math.pi / 180.0); canvas.translate(-291.0, -287.0);
    final strokePaint = Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 11.0..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round..isAntiAlias = true;
    final framePath = Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(237, 209, 151, 117), const Radius.circular(25)));
    final backEdgePath = Path()..moveTo(220, 248)..quadraticBezierTo(200, 253, 200, 276)..lineTo(200, 338)..quadraticBezierTo(200, 364, 226, 364)..lineTo(312, 364);
    final sunSquarePath = Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(258, 232, 18, 18), const Radius.circular(4)));
    final mountainsPath = Path()..moveTo(254, 323)..lineTo(309, 268)..lineTo(331, 294)..lineTo(347, 281)..lineTo(386, 319);
    _drawTrimmedPath(canvas, framePath, strokePaint, _segmentProgress(0.0, 0.45));
    _drawTrimmedPath(canvas, backEdgePath, strokePaint, _segmentProgress(0.20, 0.65));
    _drawTrimmedPath(canvas, sunSquarePath, strokePaint, _segmentProgress(0.45, 0.78));
    _drawTrimmedPath(canvas, mountainsPath, strokePaint, _segmentProgress(0.60, 1.0));
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _GalleryIconStrokePainter oldDelegate) => oldDelegate.tiltDeg != tiltDeg || oldDelegate.drawProgress != drawProgress;
}
