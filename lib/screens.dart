import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'main.dart';
import 'types.dart';

const native = MethodChannel('files/native');

class StorageScreen extends StatelessWidget {
  const StorageScreen({super.key});

  Future<(List<int>, Map<String, int>)> measure() async {
    final space = (await native.invokeListMethod<int>('space', {'path': root}))!;
    final by = <String, int>{};
    await for (final e in walk(root)) {
      if (e is File) {
        try {
          final t = typeOf(e.path);
          by[t] = (by[t] ?? 0) + await e.length();
        } catch (_) {}
      }
    }
    return (space, by);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Storage')),
        body: FutureBuilder(
          future: measure(),
          builder: (_, s) {
            if (s.hasError) return Center(child: Text('${s.error}'));
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final (space, by) = s.data!;
            final used = space[0] - space[1];
            return ListView(padding: const EdgeInsets.all(16), children: [
              Text('${sizeText(used)} used of ${sizeText(space[0])}'),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: used / space[0], minHeight: 12),
              for (final e in by.entries) ListTile(title: Text(e.key), trailing: Text(sizeText(e.value))),
            ]);
          },
        ),
      );
}

class PdfScreen extends StatelessWidget {
  final String path;
  const PdfScreen(this.path, {super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(nameOf(path))),
        body: FutureBuilder<int?>(
          future: native.invokeMethod<int>('pages', {'path': path}),
          builder: (_, s) {
            if (s.hasError) return const Center(child: Text('This PDF is damaged or password protected.'));
            return ListView.builder(
              itemCount: s.data ?? 0,
              itemBuilder: (_, i) => FutureBuilder<Uint8List?>(
                future: native.invokeMethod<Uint8List>('page', {'path': path, 'page': i}),
                builder: (_, p) => p.hasData
                    ? InteractiveViewer(child: Image.memory(p.data!))
                    : const SizedBox(height: 400, child: Center(child: CircularProgressIndicator())),
              ),
            );
          },
        ),
      );
}

class TextScreen extends StatefulWidget {
  final String path;
  const TextScreen(this.path, {super.key});
  @override
  State<TextScreen> createState() => _TextScreenState();
}

class _TextScreenState extends State<TextScreen> {
  final text = TextEditingController();
  bool ready = false;

  @override
  void initState() {
    super.initState();
    File(widget.path).readAsString().then((s) {
      text.text = s;
      setState(() => ready = true);
    }).catchError((_) {
      text.text = 'This file is not readable text.';
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(nameOf(widget.path)), actions: [
          if (ready)
            IconButton(icon: const Icon(Icons.save), tooltip: 'Save', onPressed: () async {
              final m = ScaffoldMessenger.of(context);
              try {
                await File(widget.path).writeAsString(text.text);
                m.showSnackBar(const SnackBar(content: Text('Saved')));
              } catch (e) {
                m.showSnackBar(SnackBar(content: Text('Not saved: $e')));
              }
            }),
        ]),
        body: TextField(controller: text, readOnly: !ready, maxLines: null, expands: true,
            decoration: const InputDecoration(contentPadding: EdgeInsets.all(16), border: InputBorder.none)),
      );
}
