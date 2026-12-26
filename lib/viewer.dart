import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens.dart';
import 'package:pro_image_editor/pro_image_editor.dart';
import 'package:pro_video_editor/pro_video_editor.dart' as pv;
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';
import 'db.dart';
import 'extras.dart';
import 'index.dart';
import 'look.dart';
import 'music.dart';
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
  late final chrome = ValueNotifier(typeOf(widget.files[widget.start]) == 'Videos');
  bool zoomed = false;
  int version = 0;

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
    final ext = p.split('.').last.toLowerCase();
    final png = ext == 'png' || ext == 'webp';
    Uint8List? result;
    await Navigator.push(context, MaterialPageRoute(builder: (x) => ProImageEditor.file(
          File(p),
          configs: ProImageEditorConfigs(
            mainEditor: const MainEditorConfigs(icons: MainEditorIcons(doneIcon: Icons.save), tools: [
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
              result = bytes;
            },
            onCloseEditor: (_) => Navigator.pop(x),
          ),
        )));
    if (result == null || !mounted) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      builder: (x) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (icon, label) in [(Icons.save, 'Save'), (Icons.copy, 'Save as copy'), (Icons.close, 'Discard')])
            ListTile(leading: Icon(icon), title: Text(label), onTap: () => Navigator.pop(x, label)),
        ]),
      ),
    );
    if (choice == null || choice == 'Discard') return;
    final copy = choice == 'Save as copy';
    final type = png ? 'png' : 'jpg';
    final same = ['jpg', 'jpeg', 'png'].contains(ext);
    final out = copy ? unique('${stem(p)}_edited.$type') : same ? p : unique('${stem(p)}.$type');
    try {
      // Write fully first, so a failure never damages the original.
      final temp = File('$out.tmp');
      await temp.writeAsBytes(result!, flush: true);
      await temp.rename(out);
      if (!copy && out != p) await File(p).delete();
      await FileImage(File(out)).evict();
      await FileIndex.changed(!copy && out != p ? [p] : [], [out]);
      if (mounted) {
        setState(() {
          if (!copy) files[i] = out;
          version++;
        });
      }
      say('Saved: ${nameOf(out)}');
    } catch (e) {
      say('Not saved: $e');
    }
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

  PopupMenuItem<String> item(String label, IconData icon) => PopupMenuItem(
      value: label, height: 38, child: Row(children: [Icon(icon, size: 18), const SizedBox(width: 10), Text(label)]));

  Future<void> choose(String a, String p) async {
    if (a == 'Share') await share([p]);
    if (a == 'Edit') await edit(p);
    if (a == 'Details') details(p);
    if (a == 'Delete') await delete(p);
    if (a == 'Hide') {
      try {
        await hide(p);
        drop(p);
      } catch (e) {
        say(e);
      }
    }
  }

  Widget button(IconData icon, String label, VoidCallback tap) =>
      TextButton(onPressed: tap, child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon), Text(label)]));

  @override
  Widget build(BuildContext context) {
    if (files.isEmpty) return const Scaffold();
    final p = files[i];
    final video = typeOf(p) == 'Videos';
    final own = !p.startsWith(vault);
    final fav = Store.list('fav').contains(p);
    return ValueListenableBuilder<bool>(
      valueListenable: chrome,
      builder: (_, shown, __) => Scaffold(
        backgroundColor: Colors.black,
        extendBodyBehindAppBar: true,
        extendBody: true,
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(kToolbarHeight),
          child: IgnorePointer(
            ignoring: !shown,
            child: AnimatedOpacity(
              opacity: shown ? 1 : 0,
              duration: const Duration(milliseconds: 250),
              child: AppBar(
                backgroundColor: Colors.black54,
                foregroundColor: Colors.white,
                title: Text(nameOf(p), style: const TextStyle(fontSize: 16, color: Colors.white)),
                actions: [
                  IconButton(icon: Icon(fav ? Icons.star : Icons.star_border, color: fav ? accent : Colors.white), onPressed: () async {
                    fav ? await Store.remove('fav', p) : await Store.add('fav', p);
                    setState(() {});
                  }),
                  if (own || video)
                    PopupMenuButton<String>(
                      onSelected: (a) => choose(a, p),
                      itemBuilder: (_) => [
                        if (video) item('Share', Icons.share),
                        if (video && own) item('Edit', Icons.edit),
                        if (video) item('Details', Icons.info_outline),
                        if (video && own) item('Delete', Icons.delete_outline),
                        if (own) item('Hide', Icons.visibility_off),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        body: PageView.builder(
          controller: pages,
          // Photos scroll only while the options are away.
          physics: zoomed || (shown && !video) ? const NeverScrollableScrollPhysics() : null,
          itemCount: files.length,
          onPageChanged: (n) {
            chrome.value = typeOf(files[n]) == 'Videos';
            setState(() => i = n);
          },
          itemBuilder: (_, n) => typeOf(files[n]) == 'Videos'
              ? Player(files[n], chrome, key: ValueKey('${files[n]}$version'))
              : GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => chrome.value = !chrome.value,
                  child: Zoom(files[n], (z) => setState(() => zoomed = z), key: ValueKey('${files[n]}$version')),
                ),
        ),
        bottomNavigationBar: !shown || video ? null : Container(
          color: Colors.black54,
          child: SafeArea(
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              button(Icons.share, 'Share', () => share([p])),
              if (own) button(Icons.edit, 'Edit', () => edit(p)),
              button(Icons.info_outline, 'Details', () => details(p)),
              if (own) button(Icons.delete_outline, 'Delete', () => delete(p)),
            ]),
          ),
        ),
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
  final ValueNotifier<bool> chrome;
  const Player(this.path, this.chrome, {super.key});
  @override
  State<Player> createState() => _PlayerState();
}

class _PlayerState extends State<Player> {
  late final v = VideoPlayerController.file(File(widget.path));
  bool soundOnly = false, wide = false;
  double volume = .5, light = .5;
  String? slider, error;
  Timer? hideBars, hideSlider;

  @override
  void initState() {
    super.initState();
    music.pause();
    v.addListener(() {
      if (mounted) setState(() {});
    });
    v.initialize().then((_) => poke()).catchError((_) {
      error = 'This file cannot be played';
    });
    native.invokeMethod<double>('volume').then((x) => volume = x ?? .5);
  }

  /// Shows the controls, then fades them after 3 quiet seconds.
  void poke() {
    if (!mounted) return;
    widget.chrome.value = true;
    hideBars?.cancel();
    hideBars = Timer(const Duration(seconds: 3), () {
      if (mounted) widget.chrome.value = false;
    });
  }

  void showSlider(String which) {
    setState(() => slider = which);
    hideSlider?.cancel();
    hideSlider = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => slider = null);
    });
  }

  void change(String which, double x) {
    final value = x.clamp(0.0, 1.0).toDouble();
    if (which == 'volume') {
      volume = value;
      native.invokeMethod('volume', {'value': value});
    } else {
      light = value;
      native.invokeMethod('brightness', {'value': value < .02 ? .02 : value});
    }
    showSlider(which);
  }

  @override
  void dispose() {
    hideBars?.cancel();
    hideSlider?.cancel();
    v.dispose();
    if (wide) SystemChrome.setPreferredOrientations([]);
    native.invokeMethod('brightness', {'value': -1.0});
    super.dispose();
  }

  String time(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  Widget white(IconData icon, VoidCallback tap, [double size = 26]) => IconButton(
      color: Colors.white, iconSize: size, icon: Icon(icon), onPressed: () {
        poke();
        tap();
      });

  @override
  Widget build(BuildContext context) {
    if (error != null) return Center(child: Text(error!, style: const TextStyle(color: Colors.white)));
    if (!v.value.isInitialized) return const Center(child: CircularProgressIndicator());
    final shown = widget.chrome.value;
    final width = MediaQuery.of(context).size.width;
    var right = true;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: poke,
      onVerticalDragStart: (d) => right = d.globalPosition.dx > width / 2,
      onVerticalDragUpdate: (d) {
        final which = right ? 'volume' : 'light';
        change(which, (right ? volume : light) - d.delta.dy / 250);
      },
      child: Stack(children: [
        Center(
          child: soundOnly
              ? const Icon(Icons.headphones, size: 120, color: Colors.white)
              : AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v)),
        ),
        for (final which in ['light', 'volume'])
          Positioned(
            left: which == 'light' ? 8 : null,
            right: which == 'volume' ? 8 : null,
            top: 90,
            bottom: 150,
            child: IgnorePointer(
              ignoring: slider != which,
              child: AnimatedOpacity(
                opacity: slider == which ? 1 : 0,
                duration: const Duration(milliseconds: 250),
                child: Column(children: [
                  Expanded(child: RotatedBox(quarterTurns: 3, child: Slider(value: which == 'volume' ? volume : light, onChanged: (x) => change(which, x)))),
                  Icon(which == 'volume' ? Icons.volume_up : Icons.brightness_6, color: Colors.white),
                ]),
              ),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            ignoring: !shown,
            child: AnimatedOpacity(
              opacity: shown ? 1 : 0,
              duration: const Duration(milliseconds: 250),
              child: Container(
                color: Colors.black54,
                child: SafeArea(
                  top: false,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Listener(onPointerDown: (_) => poke(), child: VideoProgressIndicator(v, allowScrubbing: true, padding: const EdgeInsets.all(12))),
                    Text('${time(v.value.position)} / ${time(v.value.duration)}', style: const TextStyle(color: Colors.white)),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                      white(v.value.isPlaying ? Icons.pause_circle : Icons.play_circle, () => v.value.isPlaying ? v.pause() : v.play(), 40),
                      white(Icons.brightness_6, () => showSlider('light')),
                      white(Icons.volume_up, () => showSlider('volume')),
                      white(Icons.screen_rotation, () {
                        wide = !wide;
                        SystemChrome.setPreferredOrientations([wide ? DeviceOrientation.landscapeLeft : DeviceOrientation.portraitUp]);
                      }),
                      white(soundOnly ? Icons.videocam : Icons.headphones, () => setState(() => soundOnly = !soundOnly)),
                      PopupMenuButton<double>(
                        icon: const Icon(Icons.speed, color: Colors.white),
                        onOpened: poke,
                        onSelected: v.setPlaybackSpeed,
                        itemBuilder: (_) => [
                          for (final x in [0.5, 1.0, 1.5, 2.0])
                            PopupMenuItem(value: x, height: 38, child: Row(children: [const Icon(Icons.speed, size: 18), const SizedBox(width: 10), Text('${x}x')])),
                        ],
                      ),
                    ]),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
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
