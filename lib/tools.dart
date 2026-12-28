import 'dart:io';
import 'dart:isolate';
import 'package:flutter/material.dart';
import 'main.dart';
import 'screens.dart';
import 'types.dart';

/// Sorting runs in the background so names appear without delay.
Future<List<String>> sortPaths(List<String> list, String by, bool desc) => Isolate.run(() {
      final stats = by == 'Name' ? <String, FileStat>{} : {for (final p in list) p: FileStat.statSync(p)};
      final folders = {for (final p in list) if (FileSystemEntity.isDirectorySync(p)) p};
      list.sort((a, b) {
        if (folders.contains(a) != folders.contains(b)) return folders.contains(a) ? -1 : 1;
        final c = by == 'Size'
            ? stats[a]!.size.compareTo(stats[b]!.size)
            : by == 'Date' ? stats[a]!.modified.compareTo(stats[b]!.modified) : nameOf(a).toLowerCase().compareTo(nameOf(b).toLowerCase());
        return desc ? -c : c;
      });
      return list;
    });

/// Files under the chosen size (KB) or, for videos, length (seconds).
Future<Set<String>> tooSmall(String cat, List<String> paths, int min) async {
  if (min <= 0) return {};
  if (cat == 'Videos') {
    final ms = await native.invokeMapMethod<String, int>('durations', {'path': root}) ?? {};
    return {for (final p in paths) if ((ms[p] ?? min * 1000) < min * 1000) p};
  }
  return Isolate.run(() => {for (final p in paths) if (FileStat.statSync(p).size < min * 1024) p});
}

String dateText(DateTime d) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String two(int n) => '$n'.padLeft(2, '0');
  return '${d.day} ${m[d.month - 1]} ${d.year}, ${two(d.hour)}:${two(d.minute)}';
}

Future<void> showDetails(BuildContext context, String p) async {
  final s = FileStat.statSync(p);
  final folder = s.type == FileSystemEntityType.directory;
  final rows = <String, String>{
    'Name': nameOf(p),
    'Kind': folder ? 'Folder' : typeOf(p),
    if (!folder && nameOf(p).contains('.')) 'Extension': p.split('.').last,
    'Location': p.substring(0, p.lastIndexOf('/')),
    'Modified': dateText(s.modified),
    'Changed': dateText(s.changed),
    'Last opened': dateText(s.accessed),
    'Permissions': s.modeString(),
  };
  try {
    if (folder) {
      var files = 0, folders = 0, size = 0;
      await for (final e in walk(p)) {
        if (e is File) {
          files++;
          size += await e.length();
        } else {
          folders++;
        }
      }
      rows.addAll({'Contains': '$files files, $folders folders', 'Size': sizeText(size)});
    } else {
      rows['Size'] = '${sizeText(s.size)} (${s.size} bytes)';
      rows.addAll(await native.invokeMapMethod<String, String>('info', {'path': p}) ?? {});
    }
  } catch (_) {}
  if (!context.mounted) return;
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .75),
      child: ListView(shrinkWrap: true, children: [
        for (final e in rows.entries) ListTile(dense: true, title: Text(e.key), subtitle: SelectableText(e.value)),
      ]),
    ),
  );
}

/// Asks for the words and colour; the editor then lets you pinch and drag them.
Future<Widget?> askText(BuildContext context) {
  final input = TextEditingController();
  var color = Colors.white;
  return showDialog<Widget>(
    context: context,
    builder: (x) => StatefulBuilder(
      builder: (x, set) => AlertDialog(
        title: const Text('Add text'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: input, autofocus: true, style: TextStyle(color: color)),
          Wrap(children: [
            for (final c in [Colors.white, Colors.black, Colors.red, Colors.orange, Colors.yellow, Colors.green, Colors.blue, Colors.purple])
              IconButton(color: c, icon: Icon(color == c ? Icons.check_circle : Icons.circle), onPressed: () => set(() => color = c)),
          ]),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(x), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(x, input.text.trim().isEmpty
                ? null
                : FittedBox(child: Text(input.text.trim(),
                    style: TextStyle(fontSize: 64, color: color, fontWeight: FontWeight.bold, decoration: TextDecoration.none)))),
            child: const Text('Add'),
          ),
        ],
      ),
    ),
  );
}
