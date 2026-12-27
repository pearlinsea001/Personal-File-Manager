import 'dart:io';
import 'dart:isolate';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

/// Our own text tool: type, drag into place, pick size and colour. Pops PNG bytes.
class TextAdd extends StatefulWidget {
  final String path;
  const TextAdd(this.path, {super.key});
  @override
  State<TextAdd> createState() => _TextAddState();
}

class _TextAddState extends State<TextAdd> {
  final key = GlobalKey();
  final input = TextEditingController();
  Offset at = const Offset(.1, .4);
  double size = 32, ratio = 1;
  int width = 1080;
  Color color = Colors.white;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    File(widget.path).readAsBytes().then(decodeImageFromList).then((i) {
      if (mounted) setState(() {
        ratio = i.width / i.height;
        width = i.width;
        ready = true;
      });
    });
  }

  Future<void> done() async {
    FocusScope.of(context).unfocus();
    final box = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await box.toImage(pixelRatio: width.clamp(1, 3000) / box.size.width);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (mounted) Navigator.pop(context, data!.buffer.asUint8List());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Add text'), actions: [
          if (ready) IconButton(icon: const Icon(Icons.save), onPressed: done),
        ]),
        body: !ready
            ? const Center(child: CircularProgressIndicator())
            : Column(children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: TextField(controller: input, autofocus: true, onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(hintText: 'Type here, then drag it on the photo', border: OutlineInputBorder())),
                ),
                Expanded(
                  child: Center(child: AspectRatio(aspectRatio: ratio, child: RepaintBoundary(
                    key: key,
                    child: LayoutBuilder(builder: (_, c) => Stack(fit: StackFit.expand, children: [
                          Image.file(File(widget.path), fit: BoxFit.fill),
                          Positioned(
                            left: at.dx * c.maxWidth,
                            top: at.dy * c.maxHeight,
                            child: GestureDetector(
                              onPanUpdate: (d) => setState(() => at = Offset(
                                  (at.dx + d.delta.dx / c.maxWidth).clamp(0.0, .9),
                                  (at.dy + d.delta.dy / c.maxHeight).clamp(0.0, .9))),
                              child: Text(input.text, style: TextStyle(fontSize: size, color: color, fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ])),
                  ))),
                ),
                Slider(value: size, min: 12, max: 96, onChanged: (v) => setState(() => size = v)),
                SafeArea(child: Wrap(children: [
                  for (final c in [Colors.white, Colors.black, Colors.red, Colors.orange, Colors.yellow, Colors.green, Colors.blue, Colors.purple])
                    IconButton(color: c, iconSize: 32, icon: Icon(color == c ? Icons.check_circle : Icons.circle), onPressed: () => setState(() => color = c)),
                ])),
              ]),
      );
}
