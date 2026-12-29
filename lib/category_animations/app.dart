// app
import 'dart:math' as math;
import 'package:flutter/material.dart';



class WavingAndroidMascot extends StatefulWidget {
  final double size;
  const WavingAndroidMascot({super.key, this.size = 300.0});
  @override
  State<WavingAndroidMascot> createState() => _WavingAndroidMascotState();
}

class _WavingAndroidMascotState extends State<WavingAndroidMascot> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat();
  }
  @override
  void dispose() { _controller.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(animation: _controller, builder: (context, child) {
      final progress = _controller.value;
      double armAngle = 0.0;
      if (progress >= 0.15 && progress <= 0.90) {
        final double t = (progress - 0.15) / 0.75;
        if (t < 0.2) {
          final double ease = Curves.easeInOut.transform(t / 0.2);
          armAngle = math.sin(ease * math.pi / 2) * (-135 * math.pi / 180);
        } else if (t < 0.4) {
          final double ease = Curves.easeInOut.transform((t - 0.2) / 0.2);
          armAngle = (-135 + ease * 30) * math.pi / 180;
        } else if (t < 0.6) {
          final double ease = Curves.easeInOut.transform((t - 0.4) / 0.2);
          armAngle = (-105 - ease * 33) * math.pi / 180;
        } else if (t < 0.8) {
          final double ease = Curves.easeInOut.transform((t - 0.6) / 0.2);
          armAngle = (-138 + ease * 28) * math.pi / 180;
        } else {
          final double ease = Curves.easeInOut.transform((t - 0.8) / 0.2);
          armAngle = (-110 + ease * 110) * math.pi / 180;
        }
      }
      double bodyTilt = 0.0;
      if (progress >= 0.15 && progress <= 0.30) {
        final double t = (progress - 0.15) / 0.15;
        bodyTilt = Curves.easeInOut.transform(t) * (-4.5 * math.pi / 180);
      } else if (progress > 0.30 && progress <= 0.75) {
        bodyTilt = -4.5 * math.pi / 180;
      } else if (progress > 0.75 && progress <= 0.90) {
        final double t = (progress - 0.75) / 0.15;
        bodyTilt = (1.0 - Curves.easeInOut.transform(t)) * (-4.5 * math.pi / 180);
      }
      bool eyesOn = true;
      if ((progress >= 0.40 && progress <= 0.45) || (progress >= 0.82 && progress <= 0.87)) eyesOn = false;
      final double earCycle = (_controller.value * 2600 / 450) % 1.0;
      final double earVibration = math.sin(earCycle * 2 * math.pi) * (4.5 * math.pi / 180);
      return SizedBox(width: widget.size, height: widget.size, child: CustomPaint(
        painter: AndroidMascotPainter(armAngle: armAngle, bodyTilt: bodyTilt, eyesOn: eyesOn, earVibration: earVibration),
      ));
    });
  }
}

class AndroidMascotPainter extends CustomPainter {
  final double armAngle, bodyTilt, earVibration;
  final bool eyesOn;
  AndroidMascotPainter({required this.armAngle, required this.bodyTilt, required this.eyesOn, required this.earVibration});
  @override
  void paint(Canvas canvas, Size size) {
    final paintGreen = Paint()..color = const Color(0xFF7FB31D)..isAntiAlias = true;
    final paintWhite = Paint()..color = Colors.white..isAntiAlias = true;
    final antennaStroke = Paint()..color = const Color(0xFF7FB31D)..strokeWidth = 11.0 * (size.width / 400.0)..strokeCap = StrokeCap.round..style = PaintingStyle.stroke..isAntiAlias = true;
    final scale = size.width / 400.0;
    canvas.save(); canvas.scale(scale, scale); canvas.translate(200, 366); canvas.rotate(bodyTilt); canvas.translate(-200, -366);
    canvas.save(); canvas.translate(145, 112); canvas.rotate(-earVibration); canvas.drawLine(const Offset(0, 0), const Offset(-27, -46), antennaStroke); canvas.restore();
    canvas.save(); canvas.translate(255, 112); canvas.rotate(earVibration); canvas.drawLine(const Offset(0, 0), const Offset(27, -46), antennaStroke); canvas.restore();
    canvas.drawArc(const Rect.fromLTRB(112, 74, 288, 250), math.pi, math.pi, true, paintGreen);
    if (eyesOn) { canvas.drawCircle(const Offset(160, 128), 10, paintWhite); canvas.drawCircle(const Offset(240, 128), 10, paintWhite); }
    final torsoPath = Path()..moveTo(112, 174)..lineTo(288, 174)..lineTo(288, 286)..quadraticBezierTo(288, 302, 272, 302)..lineTo(128, 302)..quadraticBezierTo(112, 302, 112, 286)..close();
    canvas.drawPath(torsoPath, paintGreen);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(62, 176, 38, 106), const Radius.circular(19)), paintGreen);
    canvas.save(); canvas.translate(319, 195); canvas.rotate(armAngle); canvas.translate(-319, -195);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(300, 176, 38, 106), const Radius.circular(19)), paintGreen); canvas.restore();
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(140, 294, 38, 72), const Radius.circular(19)), paintGreen);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(222, 294, 38, 72), const Radius.circular(19)), paintGreen);
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant AndroidMascotPainter oldDelegate) => oldDelegate.armAngle != armAngle || oldDelegate.bodyTilt != bodyTilt || oldDelegate.eyesOn != eyesOn || oldDelegate.earVibration != earVibration;
}
