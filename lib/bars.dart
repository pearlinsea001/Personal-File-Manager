import 'dart:async';
import 'package:flutter/material.dart';
import 'look.dart';

/// The app's bar column: ten dashes, filled in the accent colour.
class BarColumn extends StatelessWidget {
  final double value;
  final bool fromTop;
  const BarColumn(this.value, {super.key, this.fromTop = false});

  @override
  Widget build(BuildContext context) {
    final filled = (value.clamp(0.0, 1.0) * 10).round();
    return Column(mainAxisSize: MainAxisSize.min, children: [
      for (var n = 0; n < 10; n++)
        Container(
          width: 28,
          height: 5,
          margin: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: (fromTop ? n < filled : n >= 10 - filled) ? accent : Colors.grey.withAlpha(140),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
    ]);
  }
}

/// Shows the bar column for a moment while a page is scrolled.
class ScrollBars extends StatefulWidget {
  final Widget child;
  const ScrollBars({super.key, required this.child});
  @override
  State<ScrollBars> createState() => _ScrollBarsState();
}

class _ScrollBarsState extends State<ScrollBars> {
  double value = 0;
  bool shown = false;
  Timer? timer;

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  bool seen(ScrollNotification n) {
    final m = n.metrics;
    if (n is ScrollUpdateNotification && m.axis == Axis.vertical && m.maxScrollExtent > 0) {
      setState(() {
        value = m.pixels / m.maxScrollExtent;
        shown = true;
      });
      timer?.cancel();
      timer = Timer(const Duration(seconds: 1), () {
        if (mounted) setState(() => shown = false);
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        NotificationListener<ScrollNotification>(onNotification: seen, child: widget.child),
        Positioned(
          right: 4,
          top: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Center(child: AnimatedOpacity(
              opacity: shown ? 1 : 0,
              duration: const Duration(milliseconds: 250),
              child: BarColumn(value, fromTop: true),
            )),
          ),
        ),
      ]);
}
