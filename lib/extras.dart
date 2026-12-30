import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'index.dart';
import 'main.dart';
import 'look.dart';

const vault = '$root/.folderly_hidden';

/// Asks for the password; the first time, creates it. True when correct.
Future<bool> unlock(BuildContext context, {bool create = false}) async {
  final saved = prefs.getString('pass');
  // Nothing is locked until a password is set in Settings.
  if (saved == null && !create) return true;
  final a = TextEditingController(), b = TextEditingController();
  Widget field(TextEditingController c, String label) =>
      TextField(controller: c, obscureText: true, decoration: InputDecoration(labelText: label));
  final ok = await showDialog<bool>(
    context: context,
    builder: (x) => AlertDialog(
      title: Text(saved == null ? 'Create a password' : 'Enter password'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        field(a, 'Password'),
        if (saved == null) field(b, 'Repeat password'),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('OK')),
      ],
    ),
  );
  if (ok != true) return false;
  final hash = sha256.convert(utf8.encode('folderly:${a.text}')).toString();
  if (saved == null && a.text.length >= 4 && a.text == b.text) {
    await prefs.setString('pass', hash);
    return true;
  }
  if (saved == hash) return true;
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(saved == null ? 'Use 4 or more characters, typed the same twice' : 'Wrong password')));
  }
  return false;
}

Map<String, dynamic> _origins() => jsonDecode(prefs.getString('origins') ?? '{}');

Future<void> _move(String from, String to) async =>
    FileSystemEntity.isDirectorySync(from) ? await Directory(from).rename(to) : await File(from).rename(to);

/// Moves a file or folder into the concealed folder (not encrypted).
Future<void> hide(String p) async {
  await Directory(vault).create();
  await File('$vault/.nomedia').create();
  final to = unique('$vault/${nameOf(p)}');
  await _move(p, to);
  await prefs.setString('origins', jsonEncode(_origins()..[to] = p));
  await FileIndex.changed([p], []);
}

Future<void> unhide(String p) async {
  final back = (_origins()[p] as String?) ?? '$root/Download/${nameOf(p)}';
  await Directory(back.substring(0, back.lastIndexOf('/'))).create(recursive: true);
  final to = unique(back);
  await _move(p, to);
  await prefs.setString('origins', jsonEncode(_origins()..remove(p)));
  await FileIndex.changed([], [to]);
}

class HiddenScreen extends StatefulWidget {
  final Future<void> Function(String) onOpen;
  const HiddenScreen(this.onOpen, {super.key});
  @override
  State<HiddenScreen> createState() => _HiddenState();
}

class _HiddenState extends State<HiddenScreen> {
  @override
  Widget build(BuildContext context) {
    final list = Directory(vault).existsSync()
        ? Directory(vault).listSync().map((e) => e.path).where((p) => nameOf(p) != '.nomedia').toList()
        : <String>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Treasure')),
      body: ListView(children: [
        if (list.isEmpty) const ListTile(title: Text('Your treasure is empty')),
        for (final p in list)
          ListTile(
            leading: fileIcon(p, 48),
            title: Text(nameOf(p)),
            onTap: FileSystemEntity.isDirectorySync(p) ? null : () => widget.onOpen(p),
            trailing: IconButton(
              icon: const Icon(Icons.visibility),
              tooltip: 'Unhide',
              onPressed: () async {
                try {
                  await unhide(p);
                } catch (e) {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                }
                if (mounted) setState(() {});
              },
            ),
          ),
      ]),
    );
  }
}

/// Albums hidden from the category view only. Returns the one to open.
class AlbumsScreen extends StatefulWidget {
  const AlbumsScreen({super.key});
  @override
  State<AlbumsScreen> createState() => _AlbumsState();
}

class _AlbumsState extends State<AlbumsScreen> {
  @override
  Widget build(BuildContext context) {
    final list = prefs.getStringList('hiddenAlbums') ?? [];
    return Scaffold(
      appBar: AppBar(title: const Text('Hidden albums')),
      body: ListView(children: [
        if (list.isEmpty) const ListTile(title: Text('No hidden albums')),
        for (final p in list)
          ListTile(
            leading: const Icon(Icons.folder_off),
            title: Text(nameOf(p)),
            subtitle: Text(p),
            onTap: () => Navigator.pop(context, p),
            trailing: TextButton(
              child: const Text('Restore'),
              onPressed: () async {
                await prefs.setStringList('hiddenAlbums', [...list]..remove(p));
                setState(() {});
              },
            ),
          ),
      ]),
    );
  }
}
