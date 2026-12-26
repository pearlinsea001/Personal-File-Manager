import 'dart:io';
import 'package:flutter/material.dart';
import 'package:pro_video_editor/pro_video_editor.dart' as pv;
import 'package:video_player/video_player.dart';
import 'index.dart';
import 'look.dart';
import 'main.dart';
import 'viewer.dart';

/// Pops with the saved file's path.
class VideoEdit extends StatefulWidget {
  final String path;
  const VideoEdit(this.path, {super.key});
  @override
  State<VideoEdit> createState() => _VideoEditState();
}

class _VideoEditState extends State<VideoEdit> {
  late final v = VideoPlayerController.file(File(widget.path));
  RangeValues? range;
  Rect crop = const Rect.fromLTRB(0, 0, 1, 1);
  double speed = 1;
  int turns = 0;
  bool audio = true, flip = false, saving = false, cropping = false;

  @override
  void initState() {
    super.initState();
    v.initialize().then((_) {
      if (mounted) setState(() => range = RangeValues(0, v.value.duration.inMilliseconds.toDouble()));
    });
  }

  @override
  void dispose() {
    v.dispose();
    super.dispose();
  }

  Future<void> save(bool copy) async {
    final m = ScaffoldMessenger.of(context);
    setState(() => saving = true);
    v.pause();
    final p = widget.path;
    final temp = '${stem(p)}.saving.mp4', first = '${stem(p)}.cropping.mp4';
    try {
      final cut = crop != const Rect.fromLTRB(0, 0, 1, 1);
      final turn = turns != 0 || flip;
      final size = v.value.size;
      int even(double x) => (x / 2).floor() * 2;
      final area = pv.ExportTransform(
          x: even(crop.left * size.width), y: even(crop.top * size.height),
          width: even(crop.width * size.width), height: even(crop.height * size.height));
      final turned = pv.ExportTransform(rotateTurns: turns, flipX: flip);
      // Crop first, then rotate or mirror, so the result matches the preview.
      await pv.ProVideoEditor.instance.renderVideoToFile(cut && turn ? first : temp, pv.VideoRenderData(
        videoSegments: [pv.VideoSegment(
          video: pv.EditorVideo.file(File(p)),
          startTime: Duration(milliseconds: range!.start.round()),
          endTime: Duration(milliseconds: range!.end.round()),
          playbackSpeed: speed,
        )],
        enableAudio: audio,
        transform: cut ? area : turned,
      ));
      if (cut && turn) {
        await pv.ProVideoEditor.instance.renderVideoToFile(temp, pv.VideoRenderData(
          videoSegments: [pv.VideoSegment(video: pv.EditorVideo.file(File(first)))],
          transform: turned,
        ));
        await File(first).delete();
      }
      final mp4 = p.toLowerCase().endsWith('.mp4');
      final out = copy ? unique('${stem(p)}_edited.mp4') : mp4 ? p : unique('${stem(p)}.mp4');
      await File(temp).rename(out);
      if (!copy && out != p) await File(p).delete();
      await FileIndex.changed(!copy && out != p ? [p] : [], [out]);
      m.showSnackBar(SnackBar(content: Text('Saved: ${nameOf(out)}')));
      if (mounted) Navigator.pop(context, copy ? p : out);
      return;
    } catch (e) {
      for (final t in [temp, first]) {
        if (exists(t)) await File(t).delete();
      }
      m.showSnackBar(SnackBar(content: Text('Could not save: $e')));
    }
    if (mounted) setState(() => saving = false);
  }

  Widget cropBox() => LayoutBuilder(builder: (_, c) {
        final w = c.maxWidth, h = c.maxHeight;
        final r = Rect.fromLTRB(crop.left * w, crop.top * h, crop.right * w, crop.bottom * h);
        Widget handle(Offset at, void Function(double, double) move) => Positioned(
              left: (at.dx - 18).clamp(0.0, w - 36).toDouble(),
              top: (at.dy - 18).clamp(0.0, h - 36).toDouble(),
              child: GestureDetector(
                onPanUpdate: (d) => setState(() => move(d.delta.dx / w, d.delta.dy / h)),
                child: Container(width: 36, height: 36, decoration: BoxDecoration(color: accent, shape: BoxShape.circle)),
              ),
            );
        double fit(double x, double low, double high) => x.clamp(low, high).toDouble();
        return Stack(children: [
          Positioned.fromRect(rect: r, child: Container(decoration: BoxDecoration(border: Border.all(color: accent, width: 2)))),
          handle(r.topLeft, (x, y) => crop = Rect.fromLTRB(fit(crop.left + x, 0, crop.right - .2), fit(crop.top + y, 0, crop.bottom - .2), crop.right, crop.bottom)),
          handle(r.bottomRight, (x, y) => crop = Rect.fromLTRB(crop.left, crop.top, fit(crop.right + x, crop.left + .2, 1), fit(crop.bottom + y, crop.top + .2, 1))),
        ]);
      });

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !saving,
        child: Scaffold(
          appBar: AppBar(title: const Text('Edit video'), actions: [
            if (range != null && !saving)
              PopupMenuButton<bool>(
                icon: const Icon(Icons.save),
                onSelected: save,
                itemBuilder: (_) => const [
                  PopupMenuItem(value: false, child: Row(children: [Icon(Icons.save), SizedBox(width: 10), Text('Save')])),
                  PopupMenuItem(value: true, child: Row(children: [Icon(Icons.copy), SizedBox(width: 10), Text('Save as copy')])),
                ],
              ),
          ]),
          body: range == null || saving
              ? const Center(child: CircularProgressIndicator())
              : Column(children: [
                  Expanded(
                    child: Center(child: RotatedBox(quarterTurns: turns, child: Transform.flip(flipX: flip,
                        child: AspectRatio(aspectRatio: v.value.aspectRatio, child: Stack(fit: StackFit.expand, children: [
                          GestureDetector(onTap: () => v.value.isPlaying ? v.pause() : v.play(), child: VideoPlayer(v)),
                          if (cropping) cropBox(),
                        ]))))),
                  ),
                  Text('Trim: ${(range!.start / 1000).toStringAsFixed(1)}s to ${(range!.end / 1000).toStringAsFixed(1)}s'),
                  RangeSlider(values: range!, max: v.value.duration.inMilliseconds.toDouble(), onChanged: (r) {
                    if (r.end - r.start < 500) return;
                    v.seekTo(Duration(milliseconds: (r.start != range!.start ? r.start : r.end).round()));
                    setState(() => range = r);
                  }),
                  Wrap(spacing: 6, alignment: WrapAlignment.center, children: [
                    FilterChip(label: const Text('Crop'), selected: cropping, onSelected: (x) => setState(() => cropping = x)),
                    ActionChip(avatar: const Icon(Icons.rotate_right), label: const Text('Rotate'), onPressed: () => setState(() => turns = (turns + 1) % 4)),
                    FilterChip(label: const Text('Mirror'), selected: flip, onSelected: (x) => setState(() => flip = x)),
                    FilterChip(label: const Text('Sound'), selected: audio, onSelected: (x) => setState(() => audio = x)),
                    ActionChip(label: const Text('Reset crop'), onPressed: () => setState(() => crop = const Rect.fromLTRB(0, 0, 1, 1))),
                    for (final s in [0.5, 1.0, 1.5, 2.0])
                      ChoiceChip(label: Text('${s}x'), selected: speed == s, onSelected: (_) => setState(() => speed = s)),
                  ]),
                  const SizedBox(height: 12),
                ]),
        ),
      );
}
