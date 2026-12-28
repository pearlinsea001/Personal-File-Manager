import 'dart:math';
import 'package:flutter/material.dart';
import 'main.dart';

/// A small looping animation that suits the kind of item. Can be switched off.
class LiveIcon extends StatefulWidget {
  final String kind;
  final IconData icon;
  final Color color;
  final double size;
  const LiveIcon(this.kind, this.icon, this.color, this.size, {super.key});
  @override
  State<LiveIcon> createState() => _LiveIconState();
}

class _LiveIconState extends State<LiveIcon> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(seconds: 3));

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = prefs.getBool('anim') ?? true;
    if (on && !c.isAnimating) c.repeat();
    if (!on) c.stop();
    Widget icon(IconData i) => Icon(i, color: widget.color, size: widget.size);
    if (!on) return icon(widget.icon);
    return AnimatedBuilder(
      animation: c,
      builder: (_, __) {
        final t = c.value;
        final wave = sin(t * pi);
        if (widget.kind == 'Videos') return Transform.rotate(angle: t * 2 * pi, child: icon(widget.icon));
        if (widget.kind == 'Images' || widget.kind == 'Audio') {
          final music = widget.kind == 'Audio';
          return Stack(clipBehavior: Clip.none, children: [
            icon(widget.icon),
            Positioned(
              right: -widget.size * .25,
              top: music ? -widget.size * .5 * t : -widget.size * .2,
              child: Opacity(
                opacity: wave,
                child: Icon(music ? Icons.graphic_eq : Icons.auto_awesome, size: widget.size * .5, color: music ? widget.color : Colors.amber),
              ),
            ),
          ]);
        }
        final open = t > .5;
        return icon(open ? (widget.kind == 'Folder' ? Icons.folder_open_rounded : Icons.folder_open_outlined) : widget.icon);
      },
    );
  }
}
