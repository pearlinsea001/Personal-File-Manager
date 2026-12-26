import 'dart:io';
import 'dart:isolate';
import 'package:sqflite/sqflite.dart';
import 'extras.dart';
import 'main.dart';
import 'more.dart';
import 'screens.dart';
import 'types.dart';

/// Saved list of category files, so categories open without a storage scan.
class FileIndex {
  static List<String> paths = [];
  static final _added = <String>{};
  static Future<void>? _running;

  static Future<File> _file() async => File('${await getDatabasesPath()}/index.txt');

  static Future<void> init() async {
    try {
      paths = await (await _file()).readAsLines();
    } catch (_) {}
  }

  static Future<void> _save() async => (await _file()).writeAsString(paths.join('\n'));

  /// Reads Android's media index; only one refresh runs at a time.
  static Future<void> refresh() => _running ??= _refresh().whenComplete(() => _running = null);

  static Future<void> _refresh() async {
    _added.clear();
    final media = await native.invokeListMethod<String>('index', {'path': root}) ?? [];
    paths = await _merge(media, List.of(paths));
    paths = {...paths, ..._added}.toList();
    await _save();
  }

  static Future<List<String>> _merge(List<String> media, List<String> old) => Isolate.run(() => {...media, ...old}
      .where((p) => !p.contains('\n') && typeOf(p) != 'Other' && File(p).existsSync())
      .toList());

  static Map<String, List<String>> albums(String type, bool hidden) {
    final out = <String, List<String>>{};
    for (final p in paths) {
      if (typeOf(p) == type && !p.startsWith('$vault/') && (hidden || !p.contains('/.'))) {
        (out[p.substring(0, p.lastIndexOf('/'))] ??= []).add(p);
      }
    }
    return out;
  }

  /// Call after changing files: updates the list and Android's index.
  static Future<void> changed(List<String> gone, List<String> made) async {
    final old = paths.where((p) => gone.any((g) => p == g || p.startsWith('$g/'))).toSet();
    final fresh = <String>[];
    for (final m in made) {
      if (File(m).existsSync()) fresh.add(m);
      if (Directory(m).existsSync()) {
        await for (final e in walk(m)) {
          if (e is File) fresh.add(e.path);
        }
      }
    }
    final add = fresh.where((p) => typeOf(p) != 'Other').toList();
    final known = paths.toSet();
    _added.addAll(add);
    paths = [...add.where((p) => !known.contains(p)), ...paths.where((p) => !old.contains(p))];
    clearThumbs();
    await _save();
    // Not awaited: Android can take a while to re-index.
    native.invokeMethod('scan', {'paths': [...gone, ...old, ...fresh]});
  }
}
