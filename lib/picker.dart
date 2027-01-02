import 'dart:io';
import 'package:flutter/material.dart';
import 'extras.dart';
import 'main.dart';

/// Browse the phone and pick a folder, or a file when [file] is true.
Future<String?> pickPath(BuildContext context, {bool file = false, String? title}) {
  var dir = root;
  return showDialog<String>(
    context: context,
    builder: (x) => StatefulBuilder(builder: (x, set) {
      var list = <FileSystemEntity>[];
      try {
        list = Directory(dir).listSync().where((e) => (file || e is Directory) && e.path != vault && !nameOf(e.path).startsWith('.')).toList()
          ..sort((a, b) => a is Directory == b is Directory ? nameOf(a.path).compareTo(nameOf(b.path)) : a is Directory ? -1 : 1);
      } catch (_) {}
      return AlertDialog(
        title: Text(title ?? (file ? 'Choose a file' : 'Choose a folder')),
        content: SizedBox(
          width: 320,
          height: 380,
          child: ListView(children: [
            if (dir != root) ListTile(leading: const Icon(Icons.arrow_upward), title: Text(nameOf(dir)), onTap: () => set(() => dir = Directory(dir).parent.path)),
            for (final e in list)
              ListTile(
                leading: Icon(e is Directory ? Icons.folder_rounded : Icons.insert_drive_file),
                title: Text(nameOf(e.path)),
                onTap: () => e is Directory ? set(() => dir = e.path) : Navigator.pop(x, e.path),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(x), child: const Text('Cancel')),
          if (!file) FilledButton(onPressed: () => Navigator.pop(x, dir), child: const Text('Save here')),
        ],
      );
    }),
  );
}

Future<String?> askName(BuildContext context, String title, [String text = '']) async {
  final c = TextEditingController(text: text);
  final n = await showDialog<String>(
    context: context,
    builder: (x) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, autofocus: true),
      actions: [
        TextButton(onPressed: () => Navigator.pop(x), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(x, c.text.trim()), child: const Text('OK')),
      ],
    ),
  );
  if (n == null || n.isEmpty || n == '.' || n == '..' || n.contains('/')) return null;
  return n;
}
