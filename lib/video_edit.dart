import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pro_video_editor/pro_video_editor.dart' as pv;
import 'package:video_player/video_player.dart';
import 'index.dart';
import 'look.dart';
import 'main.dart';
import 'screens.dart';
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
  final frames = <Future<Uint8List?>>[];
  RangeValues? range;
  Rect crop = const Rect.fromLTRB(0, 0, 1, 1);
  double speed = 1;
  int turns = 0;
  String tool = 'Trim';
  bool audio = true, flip = false, saving = false, cutOut = false;

  @override
  void initState() {
    super.initState();
    v.addListener(() {
      if (mounted) setState(() {});
    });
    v.initialize().then((_) {
      final length = v.value.duration.inMilliseconds;
      for (var n = 0; n < 8; n++) {
        frames.add(native.invokeMethod<Uint8List>('frame', {'path': widget.path, 'ms': length * n ~/ 8, 'width': 160}));
      }
      if (mounted) setState(() => range = RangeValues(0, length.toDouble()));
    });
  }

  @override
  void dispose() {
    v.dispose();
    super.dispose();
  }

  void say(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> photo() async {
    try {
      final bytes = await native.invokeMethod<Uint8List>('frame', {'path': widget.path, 'ms': v.value.position.inMilliseconds, 'width': 0});
      final out = unique('${stem(widget.path)}_frame.jpg');
      await File(out).writeAsBytes(bytes!);
      await FileIndex.changed([], [out]);
      say('Photo saved: ${nameOf(out)}');
    } catch (e) {
      say('Could not save the photo');
    }
  }

  Future<void> save(bool copy) async {
    final length = v.value.duration;
    final start = Duration(milliseconds: range!.start.round()), end = Duration(milliseconds: range!.end.round());
    final parts = cutOut
        ? [if (start.inMilliseconds > 100) (Duration.zero, start), if ((length - end).inMilliseconds > 100) (end, length)]
        : [(start, end)];
    if (parts.isEmpty) return say('Select a smaller part to cut out');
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
        videoSegments: [
          for (final (from, to) in parts)
            pv.VideoSegment(video: pv.EditorVideo.file(File(p)), startTime: from, endTime: to, playbackSpeed: speed),
        ],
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
      say('Saved: ${nameOf(out)}');
      if (mounted) Navigator.pop(context, copy ? p : out);
      return;
    } catch (e) {
      for (final t in [temp, first]) {
        if (exists(t)) await File(t).delete();
      }
      say('Could not save: $e');
    }
    if (mounted) setState(() => saving = false);
  }

  /// Largest centred area with the chosen shape.
  void shape(double? wanted) {
    if (wanted == null) {
      setState(() => crop = const Rect.fromLTRB(0, 0, 1, 1));
      return;
    }
    final have = v.value.aspectRatio;
    final w = wanted < have ? wanted / have : 1.0, h = wanted < have ? 1.0 : have / wanted;
    setState(() => crop = Rect.fromLTWH((1 - w) / 2, (1 - h) / 2, w, h));
  }

  Widget cropBox() => LayoutBuilder(builder: (_, c) {
        final w = c.maxWidth, h = c.maxHeight;
        final r = Rect.fromLTRB(crop.left * w, crop.top * h, crop.right * w, crop.bottom * h);
        double fit(double x, double low, double high) => x.clamp(low, high).toDouble();
        Widget handle(Offset at, void Function(double, double) move) => Positioned(
              left: fit(at.dx - 16, 0, w - 32),
              top: fit(at.dy - 16, 0, h - 32),
              child: GestureDetector(
                onPanUpdate: (d) => setState(() => move(d.delta.dx / w, d.delta.dy / h)),
                child: Container(width: 32, height: 32, decoration: BoxDecoration(color: accent, shape: BoxShape.circle)),
              ),
            );
        return Stack(children: [
          Positioned.fromRect(rect: r, child: Container(decoration: BoxDecoration(border: Border.all(color: accent, width: 2)))),
          handle(r.topLeft, (x, y) => crop = Rect.fromLTRB(fit(crop.left + x, 0, crop.right - .2), fit(crop.top + y, 0, crop.bottom - .2), crop.right, crop.bottom)),
          handle(r.bottomRight, (x, y) => crop = Rect.fromLTRB(crop.left, crop.top, fit(crop.right + x, crop.left + .2, 1), fit(crop.bottom + y, crop.top + .2, 1))),
        ]);
      });

  Widget panel() {
    Widget chips(List<(String, bool, VoidCallback)> list) => Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
          for (final (label, on, tap) in list) ChoiceChip(label: Text(label), selected: on, onSelected: (_) => tap()),
        ]);
    if (tool == 'Speed') {
      return chips([for (final s in [0.25, 0.5, 1.0, 1.5, 2.0, 4.0]) ('${s}x', speed == s, () {
        v.setPlaybackSpeed(s);
        setState(() => speed = s);
      })]);
    }
    if (tool == 'Crop') {
      return chips([
        ('Original', false, () => shape(null)),
        ('1:1', false, () => shape(1)),
        ('9:16', false, () => shape(9 / 16)),
        ('16:9', false, () => shape(16 / 9)),
      ]);
    }
    return chips([
      ('Keep selected', !cutOut, () => setState(() => cutOut = false)),
      ('Cut out selected', cutOut, () => setState(() => cutOut = true)),
    ]);
  }

  Widget item(IconData icon, String label, VoidCallback tap, [bool on = false]) => InkWell(
        onTap: tap,
        child: SizedBox(width: 72, child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: on ? accent : Colors.white),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(fontSize: 12, color: on ? accent : Colors.white)),
        ])),
      );

  String time(double ms) => '${ms ~/ 60000}:${(ms / 1000 % 60).floor().toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => Theme(
        data: ThemeData.dark().copyWith(colorScheme: ColorScheme.dark(primary: accent, secondaryContainer: accent)),
        child: PopScope(
          canPop: !saving,
          child: Scaffold(
            backgroundColor: const Color(0xFF151515),
            appBar: AppBar(backgroundColor: Colors.transparent, actions: [
              if (range != null && !saving)
                PopupMenuButton<bool>(
                  onSelected: save,
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: false, child: Row(children: [Icon(Icons.save), SizedBox(width: 10), Text('Save')])),
                    PopupMenuItem(value: true, child: Row(children: [Icon(Icons.copy), SizedBox(width: 10), Text('Save as copy')])),
                  ],
                  child: Container(
                    margin: const EdgeInsets.only(right: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                    decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(8)),
                    child: const Text('SAVE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                ),
            ]),
            body: range == null || saving
                ? const Center(child: CircularProgressIndicator())
                : SafeArea(child: Column(children: [
                    Expanded(
                      child: Center(child: RotatedBox(quarterTurns: turns, child: Transform.flip(flipX: flip,
                          child: AspectRatio(aspectRatio: v.value.aspectRatio, child: Stack(fit: StackFit.expand, children: [
                            VideoPlayer(v),
                            if (tool == 'Crop' || crop != const Rect.fromLTRB(0, 0, 1, 1)) cropBox(),
                          ]))))),
                    ),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      IconButton(icon: Icon(v.value.isPlaying ? Icons.pause : Icons.play_arrow), onPressed: () => v.value.isPlaying ? v.pause() : v.play()),
                      Text('${time(range!.start)} to ${time(range!.end)}'),
                      Padding(padding: const EdgeInsets.only(right: 12),
                          child: Text('${time(v.value.position.inMilliseconds.toDouble())} / ${time(v.value.duration.inMilliseconds.toDouble())}')),
                    ]),
                    SizedBox(height: 56, child: Stack(alignment: Alignment.center, children: [
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Row(children: [
                        for (final f in frames)
                          Expanded(child: FutureBuilder<Uint8List?>(future: f, builder: (_, s) => s.data == null
                              ? Container(color: Colors.white10)
                              : Image.memory(s.data!, height: 48, fit: BoxFit.cover))),
                      ])),
                      RangeSlider(values: range!, max: v.value.duration.inMilliseconds.toDouble(), onChanged: (r) {
                        if (r.end - r.start < 500) return;
                        v.seekTo(Duration(milliseconds: (r.start != range!.start ? r.start : r.end).round()));
                        setState(() => range = r);
                      }),
                    ])),
                    SizedBox(height: 56, child: Center(child: panel())),
                    SizedBox(height: 60, child: ListView(scrollDirection: Axis.horizontal, children: [
                      item(Icons.content_cut, 'Trim', () => setState(() => tool = 'Trim'), tool == 'Trim'),
                      item(Icons.crop, 'Crop', () => setState(() => tool = 'Crop'), tool == 'Crop'),
                      item(Icons.speed, 'Speed', () => setState(() => tool = 'Speed'), tool == 'Speed'),
                      item(audio ? Icons.volume_up : Icons.volume_off, audio ? 'Mute' : 'Unmute', () {
                        v.setVolume(audio ? 0 : 1);
                        setState(() => audio = !audio);
                      }, !audio),
                      item(Icons.rotate_right, 'Rotate', () => setState(() => turns = (turns + 1) % 4)),
                      item(Icons.flip, 'Mirror', () => setState(() => flip = !flip), flip),
                      item(Icons.photo_camera, 'Snapshot', photo),
                    ])),
                  ])),
          ),
        ),
      );
}
