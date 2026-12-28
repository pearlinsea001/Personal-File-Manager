import 'dart:async';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'main.dart';
import 'viewer.dart';

/// One player for the whole app, so music continues in the background.
final music = AudioPlayer();
List<String> queue = [];

class AudioScreen extends StatefulWidget {
  final List<String> files;
  final int start;
  final Duration from;
  const AudioScreen(this.files, this.start, {super.key, this.from = Duration.zero});
  @override
  State<AudioScreen> createState() => _AudioState();
}

class _AudioState extends State<AudioScreen> {
  final subs = <StreamSubscription>[];

  @override
  void initState() {
    super.initState();
    void refresh(_) {
      if (mounted) setState(() {});
    }
    subs.add(music.playerStateStream.listen(refresh));
    subs.add(music.positionStream.listen(refresh));
    if (widget.files.isNotEmpty) begin();
  }

  Future<void> begin() async {
    queue = [...widget.files];
    try {
      await music.setAudioSources(
          [for (final p in queue) AudioSource.uri(Uri.file(p), tag: MediaItem(id: p, title: nameOf(p)))],
          initialIndex: widget.start, initialPosition: widget.from);
      music.play();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This file cannot be played')));
    }
  }

  @override
  void dispose() {
    for (final s in subs) {
      s.cancel();
    }
    super.dispose();
  }

  String time(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final i = music.currentIndex ?? 0;
    final p = i < queue.length ? queue[i] : '';
    final total = music.duration ?? Duration.zero;
    final at = music.position > total ? total : music.position;
    return Scaffold(
      appBar: AppBar(title: const Text('Music'), actions: [
        if (p.isNotEmpty) IconButton(icon: const Icon(Icons.share), onPressed: () => share([p])),
      ]),
      body: SafeArea(
        child: Column(children: [
          Expanded(child: Icon(Icons.music_note_rounded, size: 140, color: Theme.of(context).colorScheme.primary)),
          Padding(padding: const EdgeInsets.all(16), child: Text(nameOf(p), textAlign: TextAlign.center)),
          Slider(
              value: at.inMilliseconds.toDouble(),
              max: total.inMilliseconds.toDouble(),
              onChanged: (v) => music.seek(Duration(milliseconds: v.round()))),
          Text('${time(at)} / ${time(total)}'),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(iconSize: 40, icon: const Icon(Icons.skip_previous), onPressed: music.hasPrevious ? music.seekToPrevious : null),
            IconButton(iconSize: 64, icon: Icon(music.playing ? Icons.pause_circle : Icons.play_circle), onPressed: () => music.playing ? music.pause() : music.play()),
            IconButton(iconSize: 40, icon: const Icon(Icons.skip_next), onPressed: music.hasNext ? music.seekToNext : null),
          ]),
        ]),
      ),
    );
  }
}
