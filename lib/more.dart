import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'look.dart';
import 'main.dart';
import 'screens.dart';

final _thumbs = <String, Future<Uint8List?>>{};

Widget mediaThumb(String p, double size, Widget fallback) => FutureBuilder<Uint8List?>(
      future: _thumbs[p] ??= native.invokeMethod<Uint8List>('thumb', {'path': p}),
      builder: (_, s) => s.data == null
          ? fallback
          : ClipRRect(
              borderRadius: BorderRadius.circular(radius * .6),
              child: Image.memory(s.data!, width: size, height: size, fit: BoxFit.cover)),
    );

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

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: shortcutsChanged,
        builder: (_, __, ___) {
          final list = prefs.getStringList('shortcuts') ?? [];
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.fromLTRB(4, 16, 4, 8), child: Text('Shortcuts', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
            for (final p in list)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.folder_special_rounded),
                  title: Text(nameOf(p)),
                  onTap: () {
                    if (Directory(p).existsSync()) {
                      onOpen(p);
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This folder no longer exists')));
                    }
                  },
                  trailing: IconButton(icon: const Icon(Icons.delete_outline), tooltip: 'Remove shortcut', onPressed: () => save([...list]..remove(p))),
                ),
              ),
            OutlinedButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Add shortcut'),
              onPressed: () async {
                final p = await pick(context);
                if (p != null && !list.contains(p)) await save([...list, p]);
              },
            ),
          ]);
        },
      );
}
