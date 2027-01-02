import 'dart:io';
import 'dart:isolate';
import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:sqflite/sqflite.dart';
import 'index.dart';
import 'main.dart';
import 'picker.dart';
import 'screens.dart';
import 'types.dart';

/// Opens a zip like a folder. Changes are written back to the zip.
class ZipScreen extends StatefulWidget {
  final String path;
  const ZipScreen(this.path, {super.key});
  @override
  State<ZipScreen> createState() => _ZipState();
}

class _ZipState extends State<ZipScreen> {
  String work = '', dir = '';
  bool busy = true, ready = false;
  final selected = <String>{};

  @override
  void initState() {
    super.initState();
    run(() async {
      work = '${await getDatabasesPath()}/zip_${DateTime.now().millisecondsSinceEpoch}';
      await Directory(work).create(recursive: true);
      await extractFileToDisk(widget.path, work);
      dir = work;
      ready = true;
    });
  }

  @override
  void dispose() {
    if (work.isNotEmpty) Directory(work).delete(recursive: true).catchError((_) => Directory(work));
    super.dispose();
  }

  Future<void> run(Future<void> Function() task) async {
    setState(() => busy = true);
    try {
      await task();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Zip error: $e')));
    }
    selected.clear();
    if (mounted) setState(() => busy = false);
  }

  /// Writes a new zip first, so a failure never damages the original.
  Future<void> pack() async {
    final temp = '${widget.path}.saving';
    final zip = ZipFileEncoder()..create(temp);
    for (final e in Directory(work).listSync()) {
      e is Directory ? await zip.addDirectory(e) : await zip.addFile(File(e.path));
    }
    await zip.close();
    await File(temp).rename(widget.path);
  }

  Future<void> extract(List<String> items, bool all) async {
    final target = await pickPath(context, title: 'Extract to');
    if (target == null || !mounted) return;
    var base = target;
    if (all) {
      final n = await askName(context, 'Main folder name', nameOf(widget.path).replaceAll(RegExp(r'\.zip$', caseSensitive: false), ''));
      if (n == null) return;
      base = unique('$target/$n');
    }
    await run(() async {
      if (all) await Directory(base).create();
      final made = <String>[];
      for (final p in items) {
        final to = unique('$base/${nameOf(p)}');
        await copyTo(p, to, () => false);
        made.add(to);
      }
      await FileIndex.changed([], made);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Extracted to ${nameOf(base)}')));
    });
  }

  Future<void> add() async {
    final from = await pickPath(context, file: true, title: 'Add file to zip');
    if (from == null) return;
    await run(() async {
      await File(from).copy(unique('$dir/${nameOf(from)}'));
      await pack();
    });
  }

  Future<void> act(String a, String p) async {
    final folder = FileSystemEntity.isDirectorySync(p);
    if (a == 'Extract') return extract([p], false);
    if (a == 'Replace') {
      final from = await pickPath(context, file: true, title: 'Replace with');
      if (from == null) return;
      return run(() async {
        await File(from).copy(p);
        await pack();
      });
    }
    if (a == 'Rename') {
      final n = await askName(context, 'Rename', nameOf(p));
      if (n == null) return;
      return run(() async {
        final to = '${p.substring(0, p.lastIndexOf('/'))}/$n';
        if (exists(to)) throw 'That name is already used';
        folder ? await Directory(p).rename(to) : await File(p).rename(to);
        await pack();
      });
    }
    if (a == 'Delete') {
      return run(() async {
        folder ? await Directory(p).delete(recursive: true) : await File(p).delete();
        await pack();
      });
    }
  }

  Future<void> open(String p) async {
    if (FileSystemEntity.isDirectorySync(p)) return setState(() => dir = p);
    if (isText(p)) {
      final before = File(p).lastModifiedSync();
      await Navigator.push(context, MaterialPageRoute(builder: (_) => TextScreen(p)));
      if (File(p).lastModifiedSync() != before) await run(pack);
    } else {
      await OpenFilex.open(p);
    }
  }

  @override
  Widget build(BuildContext context) {
    final top = dir == work;
    final list = !ready || busy ? <String>[] : Directory(dir).listSync().map((e) => e.path).toList()
      ..sort();
    return PopScope(
      canPop: !busy && top && selected.isEmpty,
      onPopInvokedWithResult: (done, _) {
        if (done || busy) return;
        setState(() => selected.isNotEmpty ? selected.clear() : dir = Directory(dir).parent.path);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(selected.isNotEmpty ? '${selected.length} selected' : top ? nameOf(widget.path) : nameOf(dir)),
          actions: busy || !ready ? null : [
            if (selected.isNotEmpty)
              IconButton(icon: const Icon(Icons.unarchive), tooltip: 'Extract selected', onPressed: () => extract(selected.toList(), false))
            else ...[
              IconButton(icon: const Icon(Icons.note_add), tooltip: 'Add file', onPressed: add),
              IconButton(icon: const Icon(Icons.unarchive), tooltip: 'Extract all', onPressed: () => extract(Directory(work).listSync().map((e) => e.path).toList(), true)),
            ],
          ],
        ),
        body: busy
            ? const Center(child: CircularProgressIndicator())
            : ListView(children: [
                if (list.isEmpty) const ListTile(title: Text('Nothing here')),
                for (final p in list)
                  ListTile(
                    contentPadding: const EdgeInsets.only(left: 16),
                    leading: Icon(FileSystemEntity.isDirectorySync(p) ? Icons.folder_rounded : Icons.insert_drive_file),
                    title: Text(nameOf(p)),
                    selected: selected.contains(p),
                    onLongPress: () => setState(() => selected.add(p)),
                    onTap: () => selected.isEmpty ? open(p) : setState(() => selected.remove(p) || selected.add(p)),
                    trailing: PopupMenuButton<String>(
                      onSelected: (a) => act(a, p),
                      itemBuilder: (_) => [
                        for (final (a, icon) in [('Extract', Icons.unarchive), ('Rename', Icons.edit), if (!FileSystemEntity.isDirectorySync(p)) ('Replace', Icons.swap_horiz), ('Delete', Icons.delete)])
                          PopupMenuItem(value: a, child: Row(children: [Icon(icon, size: 18), const SizedBox(width: 10), Text(a)])),
                      ],
                    ),
                  ),
              ]),
      ),
    );
  }
}
