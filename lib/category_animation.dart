// Zip
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';



class ZipFolderAnimation extends StatefulWidget {
  final double size;
  const ZipFolderAnimation({super.key, this.size = 360.0});
  @override
  State<ZipFolderAnimation> createState() => _ZipFolderAnimationState();
}

class _ZipFolderAnimationState extends State<ZipFolderAnimation> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _elapsedSec = 0.0;
  static const double _cycle = 2.1;
  static const Map<String, List<List<double>>> _keys = {
    'light': [[0, 0], [1, 0], [1.2, 8], [1.3, -72], [1.45, -75], [1.6, 0], [2.1, 0]],
    'blue': [[0, 0], [1.5, 0], [1.7, -68], [1.85, -70], [2.05, 0], [2.1, 0]],
    'scale': [[0, 0.97], [0.2, 0.93], [0.4, 1.1], [0.6, 1.02], [1, 0.95], [1.2, 0.91], [1.4, 1.12], [1.6, 1.02], [2.1, 0.97]],
    'tilt': [[0, 0], [0.9, 0], [1.15, 14], [1.35, -10], [1.6, 6], [1.8, 0], [2.1, 0]],
    'dip': [[0, 0], [0.9, 0], [1.05, 7], [1.25, 0], [2.1, 0]],
  };
  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) { setState(() => _elapsedSec = elapsed.inMicroseconds / 1e6); })..start();
  }
  @override
  void dispose() { _ticker.dispose(); super.dispose(); }
  double _at(String key, double t) {
    final arr = _keys[key]!;
    int i = arr.indexWhere((p) => p[0] > t);
    if (i <= 0) i = arr.length - 1;
    final t0 = arr[i - 1][0], v0 = arr[i - 1][1], t1 = arr[i][0], v1 = arr[i][1];
    final f = (t - t0) / (t1 - t0);
    return v0 + (v1 - v0) * f * f * (3 - 2 * f);
  }
  @override
  Widget build(BuildContext context) {
    final t = _elapsedSec % _cycle;
    return SizedBox(width: widget.size, height: widget.size,
      child: CustomPaint(painter: ZipFolderPainter(
        lightY: _at('light', t), blueY: _at('blue', t), dipY: _at('dip', t),
        badgeScale: _at('scale', t), badgeTiltDeg: _at('tilt', t),
        zipY: 253.0 + 215.0 * (1.0 - math.cos(2.0 * math.pi * t / _cycle)) / 2.0,
      )),
    );
  }
}

class ZipFolderPainter extends CustomPainter {
  final double lightY, blueY, dipY, badgeScale, badgeTiltDeg, zipY;
  ZipFolderPainter({required this.lightY, required this.blueY, required this.dipY, required this.badgeScale, required this.badgeTiltDeg, required this.zipY});

  @override
  void paint(Canvas canvas, Size size) {
    final scaleX = size.width / 720.0, scaleY = size.height / 702.0;
    final scale = math.min(scaleX, scaleY);
    final offsetX = (size.width - 720.0 * scale) / 2.0, offsetY = (size.height - 702.0 * scale) / 2.0;
    canvas.save(); canvas.translate(offsetX, offsetY); canvas.scale(scale, scale); canvas.translate(0, dipY);
    final folderGradient = const LinearGradient(begin: Alignment(-0.85, 0.8), end: Alignment(0.85, -0.8), colors: [Color(0xFF1FC0FF), Color(0xFF0D5CFF)]).createShader(const Rect.fromLTWH(135, 241, 470, 269));
    final sheetGradient = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF22BFFF), Color(0xFF1590FF)]).createShader(const Rect.fromLTWH(168, 155, 404, 150));
    final paleSheetGradient = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFC4E6FF), Color(0xFF4FCAFF)]).createShader(const Rect.fromLTWH(171, 201, 399, 110));
    final paleBadgeGradient = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFC4E6FF), Color(0xFF4FCAFF)]).createShader(Rect.fromCircle(center: const Offset(513, 417), radius: 97));

    canvas.drawRect(const Rect.fromLTWH(150, 175, 440, 100), Paint()..color = const Color(0xFF0B57FF));
    canvas.save(); canvas.translate(0, blueY);
    canvas.drawRect(const Rect.fromLTWH(168, 155, 404, 150), Paint()..shader = sheetGradient); canvas.restore();
    canvas.save(); canvas.translate(0, lightY);
    canvas.drawRect(const Rect.fromLTWH(171, 201, 399, 110), Paint()..shader = paleSheetGradient); canvas.restore();
    final folderFront = Path()..moveTo(135, 241)..lineTo(605, 241)..lineTo(558, 510)..lineTo(182, 510)..close();
    canvas.drawPath(folderFront, Paint()..shader = folderGradient);
    final teethPath = Path()..moveTo(263, 241)..lineTo(263, 510)..moveTo(265, 275)..lineTo(290, 275)..moveTo(236, 302)..lineTo(262, 302)..moveTo(265, 343)..lineTo(290, 343)..moveTo(236, 370)..lineTo(262, 370)..moveTo(265, 410)..lineTo(290, 410)..moveTo(236, 437)..lineTo(262, 437)..moveTo(265, 478)..lineTo(290, 478);
    canvas.drawPath(teethPath, Paint()..color = Colors.white.withValues(alpha: 0.3)..style = PaintingStyle.stroke..strokeWidth = 10.0);
    canvas.save(); canvas.clipRect(Rect.fromLTWH(220, 241, 90, math.max(0.0, zipY - 241)));
    canvas.drawPath(teethPath, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 10.0); canvas.restore();
    canvas.save(); canvas.translate(0, zipY);
    final whiteFill = Paint()..color = Colors.white;
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(246, -12, 34, 26), const Radius.circular(7)), whiteFill);
    final pullTab = Path()..moveTo(256, 10)..lineTo(270, 10)..lineTo(274, 44)..quadraticBezierTo(263, 52, 252, 44)..close();
    canvas.drawPath(pullTab, whiteFill); canvas.restore();
    canvas.save(); canvas.translate(513, 417); canvas.rotate(badgeTiltDeg * math.pi / 180.0); canvas.scale(badgeScale, badgeScale); canvas.translate(-513, -417);
    canvas.drawCircle(const Offset(513, 417), 97, Paint()..shader = paleBadgeGradient);
    final zipTextPath = Path()..moveTo(447, 388)..lineTo(491, 388)..lineTo(446, 447)..lineTo(492, 447)..moveTo(513, 384)..lineTo(513, 450)..moveTo(538, 450)..lineTo(538, 388)..lineTo(558, 388)..cubicTo(581, 388, 581, 420, 558, 420)..lineTo(538, 420);
    canvas.drawPath(zipTextPath, Paint()..color = const Color(0xFF1467F5)..style = PaintingStyle.stroke..strokeWidth = 10.0);
    canvas.restore(); canvas.restore();
  }
  @override
  bool shouldRepaint(covariant ZipFolderPainter oldDelegate) => oldDelegate.lightY != lightY || oldDelegate.blueY != blueY || oldDelegate.dipY != dipY || oldDelegate.badgeScale != badgeScale || oldDelegate.badgeTiltDeg != badgeTiltDeg || oldDelegate.zipY != zipY;
}
