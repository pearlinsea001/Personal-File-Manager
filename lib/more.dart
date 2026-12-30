import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'look.dart';
import 'main.dart';
import 'screens.dart';
import 'types.dart';

final _thumbs = <String, Future<Uint8List?>>{};

/// Scans in the background so the screen never freezes.
/// With [dir] set, only that folder is read.
Future<Map<String, List<String>>> scanAlbums(String type, bool hidden, String? dir) => Isolate.run(() async {
      final groups = <String, List<String>>{};
      final times = <String, DateTime>{};
      Stream<FileSystemEntity> src = dir == null ? walk(root) : Directory(dir).list();
      await for (final e in src) {
        if (e is File && typeOf(e.path) == type && (hidden || !e.path.contains('/.'))) {
          (groups[e.parent.path] ??= []).add(e.path);
          times[e.path] = FileStat.statSync(e.path).modified;
        }
      }
      for (final l in groups.values) {
        l.sort((a, b) => times[b]!.compareTo(times[a]!));
      }
      return groups;
    });

void clearThumbs() => _thumbs.clear();

Widget mediaThumb(String p, double size, Widget fallback) => _Thumb(p, size, fallback, key: ValueKey(p));

/// Newest requests run first; tiles scrolled past are dropped from the line.
final _waiting = <_ThumbState>[];
int _working = 0;

void _next() {
  while (_working < 3 && _waiting.isNotEmpty) {
    final tile = _waiting.removeLast();
    final path = tile.widget.path;
    _working++;
    final job = _thumbs[path] ??= native.invokeMethod<Uint8List>('thumb', {'path': path});
    job.then(tile.show, onError: (_) {}).whenComplete(() {
      _working--;
      _next();
    });
  }
}

class _Thumb extends StatefulWidget {
  final String path;
  final double size;
  final Widget fallback;
  const _Thumb(this.path, this.size, this.fallback, {super.key});
  @override
  State<_Thumb> createState() => _ThumbState();
}

class _ThumbState extends State<_Thumb> {
  Uint8List? data;

  @override
  void initState() {
    super.initState();
    if (_thumbs.length > 600) _thumbs.clear();
    final ready = _thumbs[widget.path];
    if (ready != null) {
      ready.then(show, onError: (_) {});
    } else {
      _waiting.add(this);
      _next();
    }
  }

  void show(Uint8List? bytes) {
    if (mounted) setState(() => data = bytes);
  }

  @override
  void dispose() {
    _waiting.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => data == null
      ? widget.fallback
      : ClipRRect(
          borderRadius: BorderRadius.circular(radius * .6),
          child: Image.memory(data!, width: widget.size, height: widget.size, fit: BoxFit.cover, gaplessPlayback: true));
}

Future<List<String>> recentlyAdded(int days) async {
  final l = await native.invokeListMethod<String>('recent', {'path': root, 'days': days});
  return (l ?? []).where((p) => FileSystemEntity.isFileSync(p)).toList();
}

class FolderTile extends StatelessWidget {
  final String title, preview;
  final int count;
  final bool active;
  final VoidCallback onTap;
  const FolderTile(this.title, this.preview, this.count, this.onTap, {super.key, this.active = false});

  @override
  Widget build(BuildContext context) => Card(
        color: active ? Theme.of(context).colorScheme.primaryContainer : null,
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(children: [
              Expanded(child: LayoutBuilder(builder: (_, c) => Center(child: fileIcon(preview, c.biggest.shortestSide)))),
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text('$count', style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ),
      );
}

final shortcutsChanged = ValueNotifier(0);

class UserShortcuts extends StatelessWidget {
  final void Function(String) onOpen;
  const UserShortcuts(this.onOpen, {super.key});

  Future<void> save(List<String> l) async {
    await prefs.setStringList('shortcuts', l);
    shortcutsChanged.value++;
  }

  Future<String?> pick(BuildContext context) {
    var dir = root;
    return showDialog<String>(
      context: context,
      builder: (x) => StatefulBuilder(builder: (x, set) {
        var subs = <String>[];
        try {
          subs = Directory(dir).listSync().whereType<Directory>().map((e) => e.path).where((p) => !nameOf(p).startsWith('.')).toList()..sort();
        } catch (_) {}
        return AlertDialog(
          title: Text(dir == root ? 'Internal storage' : nameOf(dir)),
          content: SizedBox(
            width: 320,
            height: 360,
            child: ListView(children: [
              if (dir != root) ListTile(leading: const Icon(Icons.arrow_upward), title: const Text('Back'), onTap: () => set(() => dir = Directory(dir).parent.path)),
              for (final p in subs) ListTile(leading: const Icon(Icons.folder_rounded), title: Text(nameOf(p)), onTap: () => set(() => dir = p)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(x), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(x, dir), child: const Text('Add this folder')),
          ],
        );
      }),
    );
  }

  Future<void> remove(BuildContext context, List<String> list, String p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (x) => AlertDialog(
        title: Text('Remove shortcut "${nameOf(p)}"?'),
        content: const Text('The folder and its files stay on your phone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok == true) await save([...list]..remove(p));
  }

  Widget cell(IconData icon, String label, VoidCallback tap, [VoidCallback? hold]) => Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: tap,
          onLongPress: hold,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 32),
            const SizedBox(height: 6),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: shortcutsChanged,
        builder: (_, __, ___) {
          final list = prefs.getStringList('shortcuts') ?? [];
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.fromLTRB(4, 16, 4, 8), child: Text('Shortcuts', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              children: [
                for (final p in list)
                  cell(Icons.folder_special_rounded, nameOf(p), () {
                    if (Directory(p).existsSync()) {
                      onOpen(p);
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This folder no longer exists')));
                    }
                  }, () => remove(context, list, p)),
                cell(Icons.add_rounded, 'Add', () async {
                  final p = await pick(context);
                  if (p != null && !list.contains(p)) await save([...list, p]);
                }),
              ],
            ),
          ]);
        },
      );
}
