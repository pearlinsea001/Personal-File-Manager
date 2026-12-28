import 'dart:async';
import 'package:flutter/material.dart';
import 'look.dart';
import 'main.dart';

/// Ten dashes in the accent colour.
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

/// Scroll indicator. Style 0: bars, 1: battery, 2: line under the top bar.
class ScrollBars extends StatefulWidget {
  final Widget child;
  final bool enabled;
  const ScrollBars({super.key, required this.child, required this.enabled});
  @override
  State<ScrollBars> createState() => _ScrollBarsState();
}

class _ScrollBarsState extends State<ScrollBars> {
  double value = 0;
  bool shown = false, scrollable = false;
  Timer? timer;

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void read(ScrollMetrics m, bool moving) {
    if (m.axis != Axis.vertical) return;
    setState(() {
      scrollable = m.maxScrollExtent > 0;
      value = scrollable ? (m.pixels / m.maxScrollExtent).clamp(0.0, 1.0) : 0;
      if (moving) shown = scrollable;
    });
    if (!moving) return;
    timer?.cancel();
    timer = Timer(const Duration(seconds: 1), () {
      if (mounted) setState(() => shown = false);
    });
  }

  Widget battery() => Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 18,
          height: 34,
          padding: const EdgeInsets.all(2),
          alignment: Alignment.bottomCenter,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: accent, width: 2)),
          child: FractionallySizedBox(heightFactor: value, widthFactor: 1,
              child: DecoratedBox(decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(3)))),
        ),
        const SizedBox(width: 2),
        // The dot sits one third of the way down.
        Container(width: 4, height: 8, margin: const EdgeInsets.only(top: 7.3), decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(2))),
      ]);

  @override
  Widget build(BuildContext context) {
    final style = prefs.getInt('scroll') ?? 0;
    return Stack(children: [
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) {
          read(n.metrics, false);
          return false;
        },
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) {
            read(n.metrics, true);
            return false;
          },
          child: widget.child,
        ),
      ),
      if (widget.enabled && style == 2 && scrollable)
        Positioned(left: 0, right: 0, top: 0,
            child: LinearProgressIndicator(value: value, minHeight: 3, color: accent, backgroundColor: accent.withAlpha(30))),
      if (widget.enabled && style != 2)
        Positioned(
          right: 8,
          top: style == 0 ? 0 : null,
          bottom: style == 0 ? 0 : 12,
          child: IgnorePointer(
            child: Center(child: AnimatedOpacity(
              opacity: shown ? 1 : 0,
              duration: const Duration(milliseconds: 250),
              child: style == 0 ? BarColumn(value, fromTop: true) : battery(),
            )),
          ),
        ),
    ]);
  }
}
