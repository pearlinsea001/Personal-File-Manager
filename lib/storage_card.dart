import 'dart:math';
import 'package:flutter/material.dart';
import 'look.dart';
import 'main.dart';
import 'screens.dart';

const storageStyles = ['Classic', 'Ring', 'Wave', 'Blocks'];

/// The Home storage tile, in the style chosen in Settings.
class StorageCard extends StatefulWidget {
  final VoidCallback onTap;
  const StorageCard(this.onTap, {super.key});
  @override
  State<StorageCard> createState() => _StorageCardState();
}

class _StorageCardState extends State<StorageCard> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(seconds: 4));
  late final space = native.invokeListMethod<int>('space', {'path': root});

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = prefs.getInt('storageStyle') ?? 0;
    final moving = style == 2 && (prefs.getBool('anim') ?? true);
    if (!moving) {
      c.stop();
    } else if (!c.isAnimating) {
      c.repeat();
    }
    final s = Theme.of(context).colorScheme;
    final white = TextStyle(color: s.onPrimary);
    return FutureBuilder<List<int>?>(
      future: space,
      builder: (_, snap) {
        final d = snap.data;
        final used = d == null ? 0.0 : 1 - d[1] / d[0];
        final info = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Internal storage', style: white.copyWith(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(d == null ? 'Tap to browse' : '${sizeText(d[1])} free of ${sizeText(d[0])}', style: white),
        ]);
        Widget child = info;
        if (style == 0) {
          child = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            info,
            const SizedBox(height: 16),
            LinearProgressIndicator(value: used, minHeight: 10, borderRadius: BorderRadius.circular(8), color: s.onPrimary, backgroundColor: s.onPrimary.withAlpha(60)),
          ]);
        } else if (style == 1) {
          child = Row(children: [
            Expanded(child: info),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: used),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => Stack(alignment: Alignment.center, children: [
                SizedBox(width: 80, height: 80, child: CircularProgressIndicator(value: v, strokeWidth: 10, strokeCap: StrokeCap.round, color: s.onPrimary, backgroundColor: s.onPrimary.withAlpha(60))),
                Text('${(v * 100).round()}%', style: white.copyWith(fontWeight: FontWeight.bold)),
              ]),
            ),
          ]);
        } else if (style == 3) {
          child = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            info,
            const SizedBox(height: 16),
            Row(children: [
              for (var n = 0; n < 12; n++)
                Expanded(child: AnimatedContainer(
                  duration: Duration(milliseconds: 300 + n * 70),
                  height: 24,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(color: n < (used * 12).round() ? s.onPrimary : s.onPrimary.withAlpha(60), borderRadius: BorderRadius.circular(5)),
                )),
            ]),
          ]);
        }
        return InkWell(
          onTap: widget.onTap,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: Container(
              height: 130,
              decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [s.primary, s.tertiary])),
              child: Stack(fit: StackFit.expand, children: [
                if (style == 2)
                  AnimatedBuilder(animation: c, builder: (_, __) => CustomPaint(painter: _Wave(used, c.value, s.onPrimary.withAlpha(55)))),
                Padding(padding: const EdgeInsets.all(20), child: Center(child: child)),
              ]),
            ),
          ),
        );
      },
    );
  }
}

class _Wave extends CustomPainter {
  final double level, phase;
  final Color color;
  _Wave(this.level, this.phase, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height * (1 - level);
    final path = Path()..moveTo(0, size.height);
    // Equal steps that finish exactly on the right edge.
    for (var i = 0; i <= 80; i++) {
      final x = size.width * i / 80;
      path.lineTo(x, y + sin(i / 80 * 2 * pi + phase * 2 * pi) * 8);
    }
    path..lineTo(size.width, size.height)..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Wave old) => old.phase != phase || old.level != level;
}
