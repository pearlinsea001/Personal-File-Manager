import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'live.dart';
import 'tools.dart';
import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'db.dart';
import 'extras.dart';
import 'viewer.dart';
import 'index.dart';
import 'look.dart';
import 'ftp.dart';
import 'picker.dart';
import 'zip.dart';
import 'storage_card.dart';
import 'bars.dart';
import 'music.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'more.dart';
import 'screens.dart';
import 'types.dart';

const root = '/storage/emulated/0';
late SharedPreferences prefs;
final progress = ValueNotifier(0);

String nameOf(String p) => p.substring(p.lastIndexOf('/') + 1);
bool exists(String p) => FileSystemEntity.typeSync(p) != FileSystemEntityType.notFound;

/// Never overwrite: adds (1), (2)... to a taken name.
String unique(String p) {
  if (!exists(p)) return p;
  final dot = p.lastIndexOf('.');
  final cut = dot > p.lastIndexOf('/') + 1 && !FileSystemEntity.isDirectorySync(p);
  final a = cut ? p.substring(0, dot) : p, b = cut ? p.substring(dot) : '';
  var i = 1;
  while (exists('$a ($i)$b')) {
    i++;
  }
  return '$a ($i)$b';
}

String sizeText(int n) {
  if (n < 1024) return '$n B';
  if (n < 1048576) return '${(n / 1024).toStringAsFixed(1)} KB';
  if (n < 1073741824) return '${(n / 1048576).toStringAsFixed(1)} MB';
  return '${(n / 1073741824).toStringAsFixed(2)} GB';
}

Future<List<String>> listAll(String dir) => Isolate.run(() async => [await for (final e in walk(dir)) e.path]);

/// Recursive listing that skips folders Android blocks.
Stream<FileSystemEntity> walk(String dir) async* {
  List<FileSystemEntity> items;
  try {
    items = await Directory(dir).list(followLinks: false).toList();
  } catch (_) {
    return;
  }
  for (final e in items) {
    if (e.path == vault) continue;
    yield e;
    if (e is Directory) yield* walk(e.path);
  }
}

Future<void> copyTo(String from, String to, bool Function() stop) async {
  if (stop()) throw 'Cancelled';
  if (FileSystemEntity.isDirectorySync(from)) {
    await Directory(to).create();
    await for (final e in Directory(from).list(followLinks: false)) {
      await copyTo(e.path, '$to/${nameOf(e.path)}', stop);
    }
  } else {
    await File(from).copy(to);
    progress.value++;
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  prefs = await SharedPreferences.getInstance();
  await JustAudioBackground.init(
      androidNotificationChannelId: 'com.personal.folderly.music',
      androidNotificationChannelName: 'Music',
      androidNotificationOngoing: true);
  await Store.init();
  await FileIndex.init();
  runApp(ValueListenableBuilder(
    valueListenable: look,
    builder: (_, __, ___) => MaterialApp(
      title: 'Folderly',
      themeAnimationDuration: Duration.zero,
      debugShowCheckedModeBanner: false,
      theme: themeFor(Brightness.light),
      darkTheme: themeFor(Brightness.dark),
      themeMode: mode == 0 ? ThemeMode.system : mode == 1 ? ThemeMode.light : ThemeMode.dark,
      builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(prefs.getDouble('text') ?? 1)), child: child!),
      home: const Home(),
    ),
  ));
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;
  String dir = root;
  bool dash = true;
  String? cat, album, recentType;
  int days = 7, gen = 0;
  bool loading = false;
  Map<String, List<String>> albums = {};
  String? query, busy;
  bool stop = false, cut = false, allowed = false;
  List<String> items = [], clip = [];
  final selected = <String>{};

  List<String> saved(String k) => Store.list(k);
  String filter = 'All';
  bool get grid => prefs.getBool('grid') ?? false;
  bool get hidden => prefs.getBool('hidden') ?? false;
  String get sortKey => cat != null ? 'csort' : 'sort';
  String get sort => prefs.getString(sortKey) ?? (cat != null ? 'Date' : 'Name');

  @override
  void initState() {
    super.initState();
    ask();
  }

  Future<void> ask() async {
    allowed = await Permission.manageExternalStorage.request().isGranted ||
        await Permission.storage.request().isGranted;
    await Permission.notification.request();
    await load();
    if (allowed) {
      FileIndex.refresh().then((_) {
        if (mounted && cat != null) load();
      }).catchError(say);
    }
  }

  void say(Object m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$m')));
  }

  bool get desc => prefs.getBool('${sortKey}Desc') ?? sort != 'Name';

  PopupMenuItem<String> entry(String value, IconData icon, [bool on = false]) => PopupMenuItem(
        value: value,
        height: 36,
        child: Row(children: [
          Icon(icon, size: 18),
          const SizedBox(width: 10),
          Text(value),
          if (on) ...[const SizedBox(width: 10), const Icon(Icons.check, size: 16)],
        ]),
      );

  Future<void> sortBy(String v) async {
    if (v == 'Ascending' || v == 'Descending') {
      await prefs.setBool('${sortKey}Desc', v == 'Descending');
    } else {
      await prefs.setString(sortKey, v == 'Time' ? 'Date' : v);
      await prefs.remove('${sortKey}Desc');
    }
    await load();
  }

  Future<void> password(bool remove) async {
    final old = prefs.getString('pass');
    if (old != null && !await unlock(context)) return;
    await prefs.remove('pass');
    if (!remove && mounted && !await unlock(context, create: true) && old != null) await prefs.setString('pass', old);
    if (mounted) setState(() {});
  }

  static const typeIcons = {
    'All': Icons.apps, 'Images': Icons.image, 'Videos': Icons.movie, 'Audio': Icons.music_note,
    'Documents': Icons.description, 'Archives': Icons.folder_zip, 'Apps': Icons.android,
  };

  Future<String?> drop(List<PopupMenuEntry<String>> items) =>
      showMenu<String>(context: context, position: const RelativeRect.fromLTRB(1000, 80, 8, 0), items: items);

  Future<void> folderMenu(String a) async {
    if (a == 'Sort by') {
      final v = await drop([
        entry('Name', Icons.sort_by_alpha, sort == 'Name'),
        entry('Time', Icons.schedule, sort == 'Date'),
        entry('Size', Icons.data_usage, sort == 'Size'),
        const PopupMenuDivider(),
        entry('Ascending', Icons.arrow_upward, !desc),
        entry('Descending', Icons.arrow_downward, desc),
      ]);
      if (v != null) await sortBy(v);
    } else if (a == 'File type') {
      final v = await drop([for (final t in typeIcons.entries) entry(t.key, t.value, filter == t.key)]);
      if (v != null) {
        filter = v;
        await load();
      }
    } else if (a == 'Search') {
      final q = await input('Search this folder');
      if (q == null || q.isEmpty) return;
      query = q;
      await run('Searching', () async {});
    } else if (a == 'New text file') {
      var n = await input('New text file');
      if (!valid(n)) return;
      if (!n!.contains('.')) n = '$n.txt';
      final made = unique('$dir/$n');
      await File(made).create();
      await FileIndex.changed([], [made]);
      await load();
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => TextScreen(made)));
      await load();
    } else if (a == 'New folder') {
      final n = await input('New folder');
      if (!valid(n)) return;
      await run('Creating', () async => Directory(unique('$dir/$n')).create());
    } else {
      await analyse();
    }
  }

  int get minimum => prefs.getInt('min_$cat') ?? 0;

  Future<void> smallMenu() async {
    final video = cat == 'Videos';
    final v = await drop([
      for (final n in video ? [0, 5, 10, 30, 60] : [0, 50, 100, 500, 1024])
        entry(n == 0 ? 'Show all' : video ? '$n sec' : '$n KB', video ? Icons.timer : Icons.data_usage, minimum == n),
    ]);
    if (v == null) return;
    await prefs.setInt('min_$cat', v == 'Show all' ? 0 : int.parse(v.split(' ').first));
    await load();
  }

  bool searching = false, wasDash = false;
  final searchText = TextEditingController();
  Future<List<String>>? everything;
  Timer? typing;

  void startSearch() => setState(() {
        searching = true;
        wasDash = dash;
        dash = false;
        searchText.clear();
        everything = null;
        if (cat == null) items = [];
      });

  void endSearch() {
    typing?.cancel();
    searching = false;
    query = null;
    everything = null;
  }

  /// Waits for a pause in typing before searching.
  void typed(String text) {
    typing?.cancel();
    typing = Timer(const Duration(milliseconds: 350), () {
      query = text.trim().isEmpty ? null : text.trim();
      load();
    });
  }

  Future<void> go(int i) async {
    if (busy != null) return;
    if (i == 3 && tab != 3 && !await unlock(context)) return;
    setState(() {
      tab = i;
      endSearch();
      dash = true;
      cat = album = recentType = null;
      filter = 'All';
      query = null;
      selected.clear();
      items = [];
    });
    await load();
  }

  String note(String p, FileStat s) => sort == 'Date'
      ? dateText(s.modified)
      : s.type == FileSystemEntityType.directory ? 'Folder' : sizeText(s.size);

  Future<void> load() async {
    var found = <String>[];
    var groups = albums;
    final g = ++gen;
    setState(() => loading = true);
    try {
      if (tab == 1) {
        found = await recentlyAdded(days);
      } else if (tab == 2) {
        found = await sortPaths(saved('fav').where(exists).toList(), sort, desc);
      } else if (tab == 0 && cat != null) {
        if (FileIndex.paths.isEmpty) await FileIndex.refresh();
        final all = FileIndex.albums(cat!, hidden);
        final skip = prefs.getStringList('hiddenAlbums') ?? [];
        // The index is already newest first, so no file needs reading here.
        final every = [
          for (final p in FileIndex.paths)
            if (typeOf(p) == cat && all[p.substring(0, p.lastIndexOf('/'))] != null && (hidden || !p.contains('/.'))) p
        ];
        final small = await tooSmall(cat!, every, minimum);
        for (final l in all.values) {
          l.removeWhere(small.contains);
        }
        all.removeWhere((_, l) => l.isEmpty);
        if (album == null) groups = all;
        found = album == '*' || (searching && album == null && query != null)
            ? [for (final p in every) if (!small.contains(p) && !skip.contains(p.substring(0, p.lastIndexOf('/')))) p]
            : [...?all[album]];
        final q = query?.toLowerCase();
        if (q != null) found = found.where((p) => nameOf(p).toLowerCase().contains(q)).toList();
        if (sort != 'Date') {
          found = await sortPaths(found, sort, desc);
        } else if (!desc) {
          found = found.reversed.toList();
        }
      } else {
        final q = query?.toLowerCase();
        if (searching) {
          if (q != null) {
            final all = await (everything ??= listAll(dir));
            found = all
                .where((p) => nameOf(p).toLowerCase().contains(q) && (hidden || !p.substring(dir.length).contains('/.')))
                .take(500)
                .toList();
          }
        } else {
          await for (final e in Directory(dir).list()) {
            final n = nameOf(e.path);
            if (e.path != vault && (hidden || !n.startsWith('.')) &&
                (filter == 'All' || e is Directory || typeOf(n) == filter)) {
              found.add(e.path);
            }
          }
        }
        found = await sortPaths(found, sort, desc);
      }
    } catch (e) {
      say('Cannot open this folder: $e');
    }
    // A newer request has started: drop this older result.
    if (!mounted || g != gen) return;
    setState(() {
      items = found;
      albums = groups;
      loading = false;
    });
  }

  /// Runs a file task with a progress bar, then refreshes.
  Future<void> run(String label, Future<void> Function() task) async {
    setState(() {
      busy = label;
      progress.value = 0;
      stop = false;
    });
    try {
      await task();
    } catch (e) {
      say(e);
    }
    selected.clear();
    busy = null;
    await load();
  }

  Future<String?> input(String title, [String text = '']) {
    final c = TextEditingController(text: text);
    return showDialog<String>(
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
  }

  bool valid(String? n) => n != null && n.isNotEmpty && !n.contains('/') && n != '.' && n != '..';

  Future<String?> conflict(String name, bool canReplace) => showDialog<String>(
        context: context,
        builder: (x) => AlertDialog(
          title: Text('"$name" already exists'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(x), child: const Text('Skip')),
            TextButton(onPressed: () => Navigator.pop(x, 'Rename'), child: const Text('Rename')),
            if (canReplace) FilledButton(onPressed: () => Navigator.pop(x, 'Replace'), child: const Text('Replace')),
          ],
        ),
      );

  Future<void> paste() => run(cut ? 'Moving' : 'Copying', () async {
        final made = <String>[], gone = <String>[];
        for (final from in clip) {
          if ('$dir/'.startsWith('$from/')) throw 'A folder cannot go inside itself';
          if (cut && from == '$dir/${nameOf(from)}') continue;
          var to = '$dir/${nameOf(from)}';
          String? old;
          if (exists(to)) {
            final choice = await conflict(nameOf(from), from != to && !from.startsWith('$to/'));
            if (choice == null) continue;
            if (choice == 'Replace') {
              // Keep the old one aside until the new one is in place.
              old = '$to.replaced';
              FileSystemEntity.isDirectorySync(to) ? await Directory(to).rename(old) : await File(to).rename(old);
            } else {
              if (!mounted) break;
              final name = await askName(context, 'New name', nameOf(unique(to)));
              if (name == null) continue;
              to = unique('$dir/$name');
            }
          }
          final kept = old;
          Future<void> dropOld() async {
            final old = kept;
            if (old == null) return;
            FileSystemEntity.isDirectorySync(old) ? await Directory(old).delete(recursive: true) : await File(old).delete();
          }
          made.add(to);
          if (cut) gone.add(from);
          if (cut) {
            try {
              await FileSystemEntity.isDirectory(from) ? await Directory(from).rename(to) : await File(from).rename(to);
              await dropOld();
              continue;
            } on FileSystemException {
              // Different storage: copy, then delete the original.
            }
          }
          try {
            await copyTo(from, to, () => stop);
          } catch (_) {
            if (old != null) {
              if (exists(to)) {
                FileSystemEntity.isDirectorySync(to) ? await Directory(to).delete(recursive: true) : await File(to).delete();
              }
              FileSystemEntity.isDirectorySync(old) ? await Directory(old).rename(to) : await File(old).rename(to);
            }
            rethrow;
          }
          await dropOld();
          if (cut) {
            FileSystemEntity.isDirectorySync(from) ? await Directory(from).delete(recursive: true) : await File(from).delete();
          }
        }
        if (cut) clip = [];
        await FileIndex.changed(gone.where((p) => !exists(p)).toList(), made);
      });

  Future<void> action(String a) async {
    final paths = selected.toList();
    if (a == 'Copy' || a == 'Move') {
      setState(() {
        clip = paths;
        cut = a == 'Move';
        selected.clear();
        tab = 0;
        dash = false;
        cat = album = null;
        query = null;
      });
      await load();
    } else if (a == 'Share over Wi-Fi') {
      setState(() => selected.clear());
      await Navigator.push(context, MaterialPageRoute(builder: (_) => FtpScreen(paths.first)));
      await load();
    } else if (a == 'Details') {
      await showDetails(context, paths.first);
    } else if (a == 'Share') {
      final files = paths.where((p) => FileSystemEntity.isFileSync(p)).toList();
      if (files.isEmpty) return say('Select files to share');
      await share(files);
    } else if (a == 'Hide') {
      await run('Hiding', () async {
        for (final p in paths) {
          await hide(p);
        }
      });
    } else if (a == 'Merge videos') {
      await run('Merging', () async {
        await merge(paths);
      });
    } else if (a == 'Rename') {
      final old = paths.first;
      final n = await input('Rename', nameOf(old));
      if (!valid(n)) return;
      await run('Renaming', () async {
        final to = '${old.substring(0, old.lastIndexOf('/'))}/$n';
        if (exists(to)) throw 'That name is already used';
        FileSystemEntity.isDirectorySync(old) ? await Directory(old).rename(to) : await File(old).rename(to);
        await FileIndex.changed([old], [to]);
      });
    } else if (a == 'Delete') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (x) => AlertDialog(
          title: Text('Delete ${paths.length} item(s) permanently?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('Delete')),
          ],
        ),
      );
      if (ok != true) return;
      await run('Deleting', () async {
        for (final p in paths) {
          FileSystemEntity.isDirectorySync(p) ? await Directory(p).delete(recursive: true) : await File(p).delete();
          await FileIndex.changed([p], []);
        }
      });
    } else if (a == 'Favorite') {
      final all = paths.every(saved('fav').contains);
      for (final p in paths) {
        all ? await Store.remove('fav', p) : await Store.add('fav', p);
      }
      await run('Saving', () async {});
    } else if (a == 'Zip') {
      await run('Compressing', () async {
        final target = unique('$dir/Archive.zip');
        final zip = ZipFileEncoder()..create(target);
        for (final p in paths) {
          FileSystemEntity.isDirectorySync(p) ? await zip.addDirectory(Directory(p)) : await zip.addFile(File(p));
        }
        await zip.close();
        await FileIndex.changed([], [target]);
      });
    } else if (a == 'Unzip') {
      final p = paths.first;
      await run('Extracting', () async {
        if (!p.toLowerCase().endsWith('.zip')) throw 'Select a .zip file';
        final out = unique(p.substring(0, p.length - 4));
        await extractFileToDisk(p, out);
        await FileIndex.changed([], [out]);
      });
    }
  }

  /// Pull to refresh: full scan for files Android has not indexed.
  List<MapEntry<String, List<String>>> shownAlbums() {
    final skip = prefs.getStringList('hiddenAlbums') ?? [];
    return albums.entries.where((a) => !skip.contains(a.key)).toList();
  }

  /// Albums arrive newest first. Size means number of files here.
  List<MapEntry<String, List<String>>> sortedAlbums() {
    var list = shownAlbums();
    if (sort == 'Name') list.sort((a, b) => nameOf(a.key).toLowerCase().compareTo(nameOf(b.key).toLowerCase()));
    if (sort == 'Size') list.sort((a, b) => a.value.length.compareTo(b.value.length));
    if (sort == 'Date') list = list.reversed.toList();
    return desc ? list.reversed.toList() : list;
  }

  Future<void> deepScan() async {
    final found = await scanAlbums(cat!, hidden, album == '*' ? null : album);
    await FileIndex.changed([], [for (final l in found.values) ...l]);
    await load();
  }

  Future<void> open(String p) async {
    if (!exists(p)) {
      say('This file no longer exists');
      await FileIndex.changed([p], []);
      return load();
    }
    if (FileSystemEntity.isDirectorySync(p)) {
      setState(() {
        dir = p;
        endSearch();
        cat = album = null;
        dash = false;
        tab = 0;
        query = null;
      });
      return load();
    }
    if (!mounted) return;
    if (isMedia(p)) {
      // No file checks here: thousands of them would freeze the screen.
      var media = items.where(isMedia).toList();
      if (!media.contains(p)) media = [p];
      final before = FileIndex.paths;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => MediaViewer(media, media.indexOf(p))));
      // Rebuild the list only if something may have changed.
      if (tab != 0 || !identical(before, FileIndex.paths)) await load();
      return;
    }
    if (typeOf(p) == 'Audio') {
      var songs = items.where((x) => typeOf(x) == 'Audio' && exists(x)).toList();
      if (!songs.contains(p)) songs = [p];
      await Navigator.push(context, MaterialPageRoute(builder: (_) => AudioScreen(songs, songs.indexOf(p))));
      return;
    }
    final ext = p.split('.').last.toLowerCase();
    Widget? view;
    if (['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'].contains(ext)) {
      view = InteractiveViewer(child: Center(child: Image.file(File(p))));
    }
    if (ext == 'zip') {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => ZipScreen(p)));
      await load();
      return;
    }
    if (ext == 'apk' && !await Permission.requestInstallPackages.request().isGranted) {
      return say('Allow Folderly to install apps, then try again');
    }
    if (ext == 'pdf' || (isText(p) && File(p).lengthSync() < 2097152)) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => ext == 'pdf' ? PdfScreen(p) : TextScreen(p)));
      return;
    }
    if (view != null) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: Text(nameOf(p))), body: view)));
    } else {
      final res = await OpenFilex.open(p);
      if (res.type != ResultType.done) say(res.message);
    }
  }

  Future<void> analyse() => run('Measuring', () async {
        final sizes = <String, int>{};
        await for (final e in walk(dir)) {
          if (stop) throw 'Cancelled';
          if (e is File) {
            final top = e.path.substring(dir.length + 1).split('/').first;
            try {
              sizes[top] = (sizes[top] ?? 0) + await e.length();
            } catch (_) {}
          }
        }
        final list = sizes.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
        if (!mounted) return;
        showModalBottomSheet(
          context: context,
          builder: (_) => ListView(children: [
            ListTile(title: Text('Total: ${sizeText(sizes.values.fold(0, (a, b) => a + b))}')),
            for (final e in list) ListTile(title: Text(e.key), trailing: Text(sizeText(e.value))),
          ]),
        );
      });

  void up() {
    setState(() {
      if (selected.isNotEmpty) {
        selected.clear();
      } else if (searching) {
        endSearch();
        dash = wasDash;
      } else if (album != null) {
        album = null;
        dir = root;
      } else if (cat != null) {
        cat = null;
        dash = true;
      } else if (query != null) {
        if (query!.isEmpty) dash = true;
        query = null;
        filter = 'All';
      } else if (tab != 0) {
        tab = 0;
      } else if (dir == root) {
        dash = true;
      } else {
        dir = Directory(dir).parent.path;
      }
    });
    load();
  }

  Widget tile(String p) {
    final s = FileStat.statSync(p);
    final folder = s.type == FileSystemEntityType.directory;
    return ListTile(
      leading: fileIcon(p, iconSize),
      title: Text(nameOf(p), maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: cat != null ? null : Text(note(p, s)),
      selected: selected.contains(p),
      trailing: selected.contains(p)
          ? const Icon(Icons.check_circle)
          : saved('fav').contains(p) ? Icon(Icons.star, color: accent) : null,
      onLongPress: () => setState(() => selected.add(p)),
      onTap: () {
        if (selected.isEmpty) {
          open(p);
        } else {
          setState(() => selected.remove(p) || selected.add(p));
        }
      },
    );
  }

  Widget card(String p) => InkWell(
        onTap: () => selected.isEmpty ? open(p) : setState(() => selected.remove(p) || selected.add(p)),
        onLongPress: () => setState(() => selected.add(p)),
        child: Card(
          color: selected.contains(p) ? Theme.of(context).colorScheme.primary.withOpacity(selectAlpha) : null,
          child: Stack(alignment: Alignment.center, children: [
            if (saved('fav').contains(p)) Positioned(top: 4, right: 4, child: Icon(Icons.star, color: accent, size: 20)),
            Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            fileIcon(p, iconSize + 16),
            const SizedBox(height: 6),
            Text(nameOf(p), maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis),
            if (sort != 'Name' && cat == null) Text(note(p, FileStat.statSync(p)), maxLines: 1, style: const TextStyle(fontSize: 10)),
          ]),
          ]),
        ),
      );

  Widget head(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)));

  Widget menu() => Drawer(
        child: SafeArea(
          child: ListView(padding: const EdgeInsets.all(12), children: [
            Row(children: [
              ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.asset('assets/icon.png', width: 48, height: 48)),
              const SizedBox(width: 12),
              const Text('Folderly', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 16),
            for (final (icon, label, path) in [
              (Icons.phone_android, 'Internal storage', root),
              (Icons.download_rounded, 'Downloads', '$root/Download'),
              (Icons.photo_camera_rounded, 'Camera', '$root/DCIM'),
              (Icons.description_rounded, 'Documents', '$root/Documents'),
            ])
              if (Directory(path).existsSync())
                ListTile(leading: Icon(icon), title: Text(label), onTap: () {
                  Navigator.pop(context);
                  open(path);
                }),
            ListTile(leading: const Icon(Icons.pie_chart_rounded), title: const Text('Storage analysis'), onTap: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute(builder: (_) => const StorageScreen()));
            }),
            ListTile(leading: const Icon(Icons.diamond), title: const Text('Treasure'), onTap: () async {
              Navigator.pop(context);
              if (!await unlock(context) || !mounted) return;
              await Navigator.push(context, MaterialPageRoute(builder: (_) => HiddenScreen(open)));
              load();
            }),
            if (queue.isNotEmpty)
              ListTile(leading: const Icon(Icons.music_note), title: const Text('Now playing'), onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AudioScreen([], 0)));
              }),
            const Divider(),
            ListTile(leading: const Icon(Icons.wifi), title: const Text('Wi-Fi transfer (all storage)'), onTap: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute(builder: (_) => const FtpScreen(root)));
            }),
            UserShortcuts((p) {
              Navigator.pop(context);
              open(p);
            }),
          ]),
        ),
      );

  Widget folders(List<Widget> children) => GridView.extent(
      maxCrossAxisExtent: 130, childAspectRatio: .85, shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(), children: children);

  Widget recentView() {
    final groups = <String, List<String>>{};
    for (final p in items) {
      (groups[typeOf(p)] ??= []).add(p);
    }
    final list = recentType == null ? items : groups[recentType] ?? [];
    return CustomScrollView(slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            if (tab == 1) Wrap(spacing: 8, children: [
              for (final d in [1, 3, 7, 30])
                ChoiceChip(label: Text(d == 1 ? '1 day' : '$d days'), selected: days == d, onSelected: (_) {
                  setState(() {
                    days = d;
                    recentType = null;
                    selected.clear();
                  });
                  load();
                }),
            ]),
            folders([
              for (final t in [...types.keys, 'Other'])
                FolderTile(t, groups[t]?.first ?? root, groups[t]?.length ?? 0, () => setState(() => recentType = recentType == t ? null : t), active: recentType == t),
            ]),
            if (list.isEmpty) const ListTile(title: Text('Nothing here')),
          ]),
        ),
      ),
      SliverList.builder(itemCount: list.length, itemBuilder: (_, i) => tile(list[i])),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final home = selected.isEmpty && query == null && tab == 0 && dash;
    return PopScope(
      canPop: home && busy == null,
      onPopInvokedWithResult: (done, _) {
        if (!done && busy == null) up();
      },
      child: Scaffold(
        drawer: home && busy == null ? menu() : null,
        appBar: AppBar(
          leading: home ? null : BackButton(onPressed: busy == null ? up : null),
          bottom: searching && loading
              ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator())
              : null,
          title: searching && selected.isEmpty
              ? TextField(controller: searchText, autofocus: true, onChanged: typed,
                  decoration: const InputDecoration(hintText: 'Search', border: InputBorder.none))
              : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(selected.isNotEmpty
              ? '${selected.length} selected'
              : tab == 1 ? 'Recent' : tab == 2 ? 'Favorites' : tab == 3 ? 'Settings'
              : cat != null ? (album == null ? cat! : album == '*' ? 'All' : nameOf(album!)) : query != null ? 'Search: $query' : dash ? 'Folderly' : dir == root ? 'Internal storage' : nameOf(dir)),
            if (tab == 0 && !dash && cat == null && query == null && selected.isEmpty)
              Text('Internal storage${dir.substring(root.length).replaceAll('/', ' > ')}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.normal)),
          ]),
          actions: busy != null ? null : [
            if (searching && selected.isEmpty)
              IconButton(icon: const Icon(Icons.close), onPressed: up)
            else if (selected.isEmpty && tab == 0)
              IconButton(icon: const Icon(Icons.search), tooltip: 'Search', onPressed: startSearch),
            if (selected.isNotEmpty)
              IconButton(icon: const Icon(Icons.select_all), tooltip: 'Select all', onPressed: () => setState(() => selected.addAll(items))),
            if (selected.isEmpty && tab == 2)
              PopupMenuButton<String>(
                icon: const Icon(Icons.sort),
                tooltip: 'Sort by',
                onSelected: sortBy,
                itemBuilder: (_) => [
                  entry('Name', Icons.sort_by_alpha, sort == 'Name'),
                  entry('Time', Icons.schedule, sort == 'Date'),
                  entry('Size', Icons.data_usage, sort == 'Size'),
                  const PopupMenuDivider(),
                  entry('Ascending', Icons.arrow_upward, !desc),
                  entry('Descending', Icons.arrow_downward, desc),
                ],
              ),
            if (cat != null && selected.isEmpty)
              PopupMenuButton<String>(
                onSelected: (a) async {
                  if (a == 'Sort by') return folderMenu(a);
                  if (a.startsWith('Hide s')) return smallMenu();
                  if (!await unlock(context) || !mounted) return;
                  final p = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const AlbumsScreen()));
                  if (p != null) {
                    dir = album = p;
                    items = [];
                  }
                  load();
                },
                itemBuilder: (_) => [
                  entry('Sort by', Icons.sort),
                  if (cat == 'Images' || cat == 'Audio') entry('Hide small files', Icons.filter_alt),
                  if (cat == 'Videos') entry('Hide short videos', Icons.filter_alt),
                  entry('Albums', Icons.photo_album),
                ],
              ),
            if (selected.isNotEmpty)
              PopupMenuButton<String>(
                onSelected: (a) => action(a == 'Unfavorite' ? 'Favorite' : a),
                itemBuilder: (_) => [
                  for (final a in ['Share', 'Copy', 'Move', if (selected.length == 1) 'Rename', if (selected.length == 1) 'Details', if (selected.length == 1) 'Share over Wi-Fi', 'Delete', 'Hide',
                      selected.every(saved('fav').contains) ? 'Unfavorite' : 'Favorite',
                      if (selected.length > 1 && selected.every((p) => typeOf(p) == 'Videos')) 'Merge videos',
                      if (tab == 0) 'Zip', if (tab == 0 && selected.length == 1) 'Unzip'])
                    entry(a, const {
                      'Share': Icons.share, 'Copy': Icons.copy, 'Move': Icons.drive_file_move, 'Rename': Icons.edit,
                      'Delete': Icons.delete, 'Hide': Icons.visibility_off, 'Favorite': Icons.star, 'Unfavorite': Icons.star_border,
                      'Merge videos': Icons.merge, 'Share over Wi-Fi': Icons.wifi, 'Details': Icons.info_outline, 'Zip': Icons.folder_zip, 'Unzip': Icons.unarchive,
                    }[a]!),
                ],
              )
            else if (tab == 0 && !dash && cat == null && !searching)
              PopupMenuButton<String>(
                onSelected: folderMenu,
                itemBuilder: (_) => [
                  entry('Sort by', Icons.sort),
                  entry('File type', Icons.filter_list),
                  entry('New folder', Icons.create_new_folder),
                  entry('New text file', Icons.note_add),
                  entry('Storage use', Icons.pie_chart),
                ],
              ),
          ],
        ),
        body: ScrollBars(
            key: ValueKey('$tab $cat $album $dir $searching'),
            enabled: tab != 3 && !(tab == 0 && dash),
            child: busy != null
            ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                ValueListenableBuilder(valueListenable: progress, builder: (_, n, __) => Text(n == 0 ? busy! : '${busy!}: $n files')),
                if (['Copying', 'Moving', 'Measuring'].contains(busy))
                  TextButton(onPressed: () => stop = true, child: const Text('Cancel')),
              ]))
            : tab == 3
                ? ListView(children: [
                    head('Appearance'),
                    const Appearance(),
                    SwitchListTile(title: const Text('Category animations'), value: prefs.getBool('anim') ?? true, onChanged: (v) async {
                      await prefs.setBool('anim', v);
                      look.value++;
                      setState(() {});
                    }),
                    head('Storage tile style'),
                    Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
                      for (final (n, label) in storageStyles.indexed)
                        ChoiceChip(label: Text(label), selected: (prefs.getInt('storageStyle') ?? 0) == n, onSelected: (_) async {
                          await prefs.setInt('storageStyle', n);
                          setState(() {});
                        }),
                    ]),
                    head('Scroll indicator'),
                    Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
                      for (final (n, label) in ['Bars', 'Battery', 'Top line'].indexed)
                        ChoiceChip(label: Text(label), selected: (prefs.getInt('scroll') ?? 0) == n, onSelected: (_) async {
                          await prefs.setInt('scroll', n);
                          setState(() {});
                        }),
                    ]),
                    head('Navigation'),
                    SwitchListTile(title: const Text('Bottom bar'), value: prefs.getBool('bottom') ?? true, onChanged: (v) async {
                      await prefs.setBool('bottom', v);
                      setState(() {});
                    }),
                    head('Files and lists'),
                    SwitchListTile(title: const Text('Show hidden files'), value: hidden, onChanged: (v) async {
                      await prefs.setBool('hidden', v);
                      setState(() {});
                    }),
                    SwitchListTile(title: const Text('Grid view'), value: grid, onChanged: (v) async {
                      await prefs.setBool('grid', v);
                      setState(() {});
                    }),
                    head('Home screen'),
                    SwitchListTile(title: const Text('Grey tile backgrounds'), value: prefs.getBool('tiles') ?? true, onChanged: (v) async {
                      await prefs.setBool('tiles', v);
                      look.value++;
                      setState(() {});
                    }),
                    head('Security'),
                    ListTile(leading: const Icon(Icons.key), title: Text(prefs.getString('pass') == null ? 'Set password' : 'Change password'), onTap: () => password(false)),
                    if (prefs.getString('pass') != null)
                      ListTile(leading: const Icon(Icons.lock_open), title: const Text('Delete password'), onTap: () => password(true)),
                  ])
                : !allowed
                    ? Center(child: FilledButton(onPressed: () async {
                        await openAppSettings();
                        await ask();
                      }, child: const Text('Allow file access')))
                    : tab == 0 && dash && selected.isEmpty
                        ? Dashboard(
                            onBrowse: () => open(root),
                            extra: (prefs.getBool('bottom') ?? true)
                                ? const []
                                : [('Recent', Icons.history, () => go(1)), ('Favorites', Icons.star, () => go(2)), ('Settings', Icons.settings, () => go(3))],
                            onOpen: open,
                            onCategory: (k) {
                              cat = k;
                              album = null;
                              dash = false;
                              albums = {};
                              items = [];
                              load();
                            },
                            recent: const [],
                          )
                        : loading && cat != null && (album == null ? albums.isEmpty : items.isEmpty)
                            ? const Center(child: CircularProgressIndicator())
                        : tab == 1 || tab == 2
                            ? RefreshIndicator(onRefresh: load, child: recentView())
                            : tab == 0 && cat != null && album == null && query == null
                                ? RefreshIndicator(onRefresh: deepScan, child: GridView.extent(maxCrossAxisExtent: 180, padding: const EdgeInsets.all(12), children: [
                                    if (albums.isNotEmpty)
                                      FolderTile('All', shownAlbums().isEmpty ? root : shownAlbums().first.value.first,
                                          shownAlbums().fold(0, (n, a) => n + a.value.length), () {
                                        dir = root;
                                        album = '*';
                                        items = [];
                                        load();
                                      }),
                                    for (final a in sortedAlbums())
                                      GestureDetector(
                                        onLongPress: () async {
                                          final ok = await showDialog<bool>(context: context, builder: (x) => AlertDialog(
                                                title: Text('Hide album "${nameOf(a.key)}" from categories?'),
                                                actions: [
                                                  TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Cancel')),
                                                  FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('Hide')),
                                                ],
                                              ));
                                          if (ok != true) return;
                                          await prefs.setStringList('hiddenAlbums', [...?prefs.getStringList('hiddenAlbums'), a.key]);
                                          setState(() {});
                                        },
                                        child: FolderTile(nameOf(a.key), a.value.first, a.value.length, () {
                                          dir = album = a.key;
                                          items = [];
                                          load();
                                        }),
                                      ),
                                  ]))
                                : RefreshIndicator(
                        onRefresh: () async {
                          cat != null ? await deepScan() : await ask();
                        },
                        child: (grid || cat == 'Images' || cat == 'Videos') && items.isNotEmpty
                            ? GridView.builder(
                                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 130),
                                itemCount: items.length,
                                itemBuilder: (_, i) => card(items[i]))
                            : ListView.builder(
                          itemCount: items.isEmpty ? 1 : items.length,
                          itemBuilder: (_, i) => items.isEmpty ? const ListTile(title: Text('No files here')) : tile(items[i]),
                        ),
                      ),
        ),
        floatingActionButton: clip.isNotEmpty && tab == 0 && !dash && cat == null && busy == null && query == null
            ? FloatingActionButton.extended(onPressed: paste, icon: const Icon(Icons.paste), label: const Text('Paste here'))
            : null,
        bottomNavigationBar: !(prefs.getBool('bottom') ?? true) ? null : NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: go,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Home'),
            NavigationDestination(icon: Icon(Icons.history), label: 'Recent'),
            NavigationDestination(icon: Icon(Icons.star), label: 'Favorites'),
            NavigationDestination(icon: Icon(Icons.settings), label: 'Settings'),
          ],
        ),
      ),
    );
  }
}
