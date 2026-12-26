import 'dart:io';
import 'package:flutter/material.dart';
import 'package:pro_image_editor/pro_image_editor.dart';
import 'package:pro_video_editor/pro_video_editor.dart' as pv;
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';
import 'db.dart';
import 'extras.dart';
import 'index.dart';
import 'main.dart';
import 'types.dart';

bool isMedia(String p) => typeOf(p) == 'Images' || typeOf(p) == 'Videos';

Future<void> share(List<String> paths) =>
    SharePlus.instance.share(ShareParams(files: [for (final p in paths) XFile(p)]));

String stem(String p) => p.substring(0, p.lastIndexOf('.'));

class MediaViewer extends StatefulWidget {
  final List<String> files;
  final int start;
  const MediaViewer(this.files, this.start, {super.key});
  @override
  State<MediaViewer> createState() => _ViewerState();
}

class _ViewerState extends State<MediaViewer> {
  late final files = [...widget.files];
  late int i = widget.start;
  late final pages = PageController(initialPage: widget.start);
  bool bars = true, zoomed = false;

  void say(Object m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$m')));
  }

  void drop(String p) {
    if (!mounted) return;
    setState(() {
      files.remove(p);
      if (i >= files.length) i = files.length - 1;
      zoomed = false;
    });
    if (files.isEmpty) Navigator.pop(context);
  }

  Future<void> edit(String p) async {
    if (typeOf(p) == 'Videos') {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => VideoEdit(p)));
      return;
    }
    final png = p.toLowerCase().endsWith('.png');
    await Navigator.push(context, MaterialPageRoute(builder: (x) => ProImageEditor.file(
          File(p),
          configs: ProImageEditorConfigs(
            mainEditor: const MainEditorConfigs(tools: [
              SubEditorMode.cropRotate, SubEditorMode.tune, SubEditorMode.paint,
              SubEditorMode.text, SubEditorMode.blur, SubEditorMode.emoji,
            ]),
            imageGeneration: ImageGenerationConfigs(
              outputFormat: png ? OutputFormat.png : OutputFormat.jpg,
              jpegQuality: 95,
              maxOutputSize: const Size(8000, 8000),
            ),
          ),
          callbacks: ProImageEditorCallbacks(
            onImageEditingComplete: (bytes) async {
              final out = unique('${stem(p)}_edited.${png ? 'png' : 'jpg'}');
              await File(out).writeAsBytes(bytes);
              await FileIndex.changed([], [out]);
              say('Saved a copy: ${nameOf(out)}');
            },
            onCloseEditor: (_) => Navigator.pop(x),
          ),
        )));
  }

  Future<void> delete(String p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (x) => AlertDialog(
        title: const Text('Delete permanently?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await File(p).delete();
      await FileIndex.changed([p], []);
      drop(p);
    } catch (e) {
      say(e);
    }
  }

  void details(String p) {
    final s = File(p).statSync();
    showModalBottomSheet(context: context, builder: (_) => Padding(
          padding: const EdgeInsets.all(20),
          child: SelectableText('${nameOf(p)}\n\n${sizeText(s.size)}\nModified ${s.modified}\n\n$p'),
        ));
  }

  Widget button(IconData icon, String label, VoidCallback tap) =>
      TextButton(onPressed: tap, child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon), Text(label)]));

  @override
  Widget build(BuildContext context) {
    if (files.isEmpty) return const Scaffold();
    final p = files[i];
    final fav = Store.list('fav').contains(p);
    return Scaffold(
      appBar: !bars ? null : AppBar(title: Text(nameOf(p), style: const TextStyle(fontSize: 16)), actions: [
        IconButton(icon: Icon(fav ? Icons.star : Icons.star_border), onPressed: () async {
          fav ? await Store.remove('fav', p) : await Store.add('fav', p);
          setState(() {});
        }),
        if (!p.startsWith(vault))
          PopupMenuButton<String>(
            onSelected: (_) async {
              try {
                await hide(p);
                drop(p);
              } catch (e) {
                say(e);
              }
            },
            itemBuilder: (_) => const [PopupMenuItem(value: 'hide', child: Text('Hide'))],
          ),
      ]),
      body: GestureDetector(
        onTap: () => setState(() => bars = !bars),
        child: PageView.builder(
          controller: pages,
          physics: zoomed ? const NeverScrollableScrollPhysics() : null,
          itemCount: files.length,
          onPageChanged: (n) => setState(() => i = n),
          itemBuilder: (_, n) => typeOf(files[n]) == 'Videos'
              ? Player(files[n], key: ValueKey(files[n]))
              : Zoom(files[n], (z) => setState(() => zoomed = z), key: ValueKey(files[n])),
        ),
      ),
      bottomNavigationBar: !bars ? null : SafeArea(
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          button(Icons.share, 'Share', () => share([p])),
          if (!p.startsWith(vault)) button(Icons.edit, 'Edit', () => edit(p)),
          button(Icons.info_outline, 'Details', () => details(p)),
          if (!p.startsWith(vault)) button(Icons.delete_outline, 'Delete', () => delete(p)),
        ]),
      ),
    );
  }
}

class Zoom extends StatefulWidget {
  final String path;
  final void Function(bool) onZoom;
  const Zoom(this.path, this.onZoom, {super.key});
  @override
  State<Zoom> createState() => _ZoomState();
}

class _ZoomState extends State<Zoom> {
  final t = TransformationController();
  bool zoomed = false;

  @override
  Widget build(BuildContext context) => InteractiveViewer(
        transformationController: t,
        panEnabled: zoomed,
        maxScale: 6,
        onInteractionEnd: (_) {
          setState(() => zoomed = t.value.getMaxScaleOnAxis() > 1.05);
          widget.onZoom(zoomed);
        },
        child: Center(child: Image.file(File(widget.path), errorBuilder: (_, __, ___) => const Text('This picture cannot be shown'))),
      );
}

class Player extends StatefulWidget {
  final String path;
  const Player(this.path, {super.key});
  @override
  State<Player> createState() => _PlayerState();
}

class _PlayerState extends State<Player> {
  late final v = VideoPlayerController.file(File(widget.path));
  String? error;

  @override
  void initState() {
    super.initState();
    v.addListener(() {
      if (mounted) setState(() {});
    });
    v.initialize().catchError((_) {
      error = 'This video cannot be played';
    });
  }

  @override
  void dispose() {
    v.dispose();
    super.dispose();
  }

  String time(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    if (error != null) return Center(child: Text(error!));
    if (!v.value.isInitialized) return const Center(child: CircularProgressIndicator());
    return Column(children: [
      Expanded(child: Center(child: AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v)))),
      VideoProgressIndicator(v, allowScrubbing: true, padding: const EdgeInsets.all(12)),
      Row(children: [
        IconButton(icon: Icon(v.value.isPlaying ? Icons.pause : Icons.play_arrow), onPressed: () => v.value.isPlaying ? v.pause() : v.play()),
        Text('${time(v.value.position)} / ${time(v.value.duration)}'),
        const Spacer(),
        IconButton(icon: Icon(v.value.volume == 0 ? Icons.volume_off : Icons.volume_up), onPressed: () => v.setVolume(v.value.volume == 0 ? 1 : 0)),
        PopupMenuButton<double>(
          icon: const Icon(Icons.speed),
          onSelected: v.setPlaybackSpeed,
          itemBuilder: (_) => [for (final s in [0.5, 1.0, 1.5, 2.0]) PopupMenuItem(value: s, child: Text('${s}x'))],
        ),
      ]),
    ]);
  }
}

/// Saves several videos joined together, in the order given.
Future<String> merge(List<String> paths) async {
  final out = unique('${stem(paths.first)}_merged.mp4');
  await pv.ProVideoEditor.instance.renderVideoToFile(out, pv.VideoRenderData(
      videoSegments: [for (final p in paths) pv.VideoSegment(video: pv.EditorVideo.file(File(p)))]));
  await FileIndex.changed([], [out]);
  return out;
}

class VideoEdit extends StatefulWidget {
  final String path;
  const VideoEdit(this.path, {super.key});
  @override
  State<VideoEdit> createState() => _VideoEditState();
}

class _VideoEditState extends State<VideoEdit> {
  late final v = VideoPlayerController.file(File(widget.path));
  RangeValues? range;
  double speed = 1;
  int turns = 0;
  bool audio = true, flip = false, saving = false;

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

  Future<void> save() async {
    final m = ScaffoldMessenger.of(context);
    setState(() => saving = true);
    v.pause();
    try {
      final out = unique('${stem(widget.path)}_edited.mp4');
      await pv.ProVideoEditor.instance.renderVideoToFile(out, pv.VideoRenderData(
        videoSegments: [pv.VideoSegment(
          video: pv.EditorVideo.file(File(widget.path)),
          startTime: Duration(milliseconds: range!.start.round()),
          endTime: Duration(milliseconds: range!.end.round()),
          playbackSpeed: speed,
        )],
        enableAudio: audio,
        transform: pv.ExportTransform(rotateTurns: turns, flipX: flip),
      ));
      await FileIndex.changed([], [out]);
      m.showSnackBar(SnackBar(content: Text('Saved a copy: ${nameOf(out)}')));
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('Could not save: $e')));
    }
    if (mounted) setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !saving,
        child: Scaffold(
          appBar: AppBar(title: const Text('Edit video'), actions: [
            if (range != null && !saving) IconButton(icon: const Icon(Icons.save), onPressed: save),
          ]),
          body: range == null || saving
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.all(16), children: [
                  SizedBox(
                    height: 300,
                    child: Center(child: GestureDetector(
                      onTap: () => v.value.isPlaying ? v.pause() : v.play(),
                      child: RotatedBox(quarterTurns: turns, child: Transform.flip(flipX: flip,
                          child: AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v)))),
                    )),
                  ),
                  Text('Trim: ${(range!.start / 1000).toStringAsFixed(1)}s to ${(range!.end / 1000).toStringAsFixed(1)}s'),
                  RangeSlider(values: range!, max: v.value.duration.inMilliseconds.toDouble(), onChanged: (r) {
                    if (r.end - r.start < 500) return;
                    v.seekTo(Duration(milliseconds: (r.start != range!.start ? r.start : r.end).round()));
                    setState(() => range = r);
                  }),
                  Wrap(spacing: 8, children: [
                    for (final s in [0.5, 1.0, 1.5, 2.0])
                      ChoiceChip(label: Text('${s}x'), selected: speed == s, onSelected: (_) => setState(() => speed = s)),
                  ]),
                  SwitchListTile(title: const Text('Sound'), value: audio, onChanged: (x) => setState(() => audio = x)),
                  SwitchListTile(title: const Text('Mirror'), value: flip, onChanged: (x) => setState(() => flip = x)),
                  ListTile(title: const Text('Rotate'), trailing: const Icon(Icons.rotate_right), onTap: () => setState(() => turns = (turns + 1) % 4)),
                ]),
        ),
      );
}
