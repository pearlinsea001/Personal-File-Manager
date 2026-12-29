import 'dart:io';
import 'package:flutter/material.dart';
import 'category_animation.dart';
import 'category_animations/documents.dart';
import 'category_animations/spinner_video.dart';
import 'category_animations/image.dart';
import 'category_animations/app.dart';
import 'category_animations/audio.dart';
import 'main.dart';
import 'live.dart';
import 'more.dart';
import 'screens.dart';
import 'types.dart';

final look = ValueNotifier(0);
const accents = [
  Color(0xFF5B5BD6), Color(0xFF0A84FF), Color(0xFF00A88F), Color(0xFFE5484D), Color(0xFFF76B15), Color(0xFFD6409F),
  Color(0xFF8E4EC6), Color(0xFF30A46C), Color(0xFFFFB224), Color(0xFF00A2C7), Color(0xFF978365), Color(0xFF64748B),
];
Color shade(int i, bool soft) => soft ? Color.lerp(accents[i], Colors.white, .45)! : accents[i];
const kinds = {
  'Images': (Icons.image_rounded, Color(0xFF8E4EC6)),
  'Videos': (Icons.play_circle_rounded, Color(0xFFE5484D)),
  'Audio': (Icons.music_note_rounded, Color(0xFFF76B15)),
  'Documents': (Icons.description_rounded, Color(0xFF0A84FF)),
  'Archives': (Icons.folder_zip_rounded, Color(0xFFAD7F00)),
  'Apps': (Icons.android_rounded, Color(0xFF30A46C)),
};

double get selectAlpha => prefs.getDouble('alpha') ?? .35;
Color get accent => shade(prefs.getInt('color') ?? 0, prefs.getBool('soft') ?? false);
int get mode => prefs.getInt('mode') ?? 0;
double get radius => prefs.getDouble('radius') ?? 20;
double get iconSize => prefs.getDouble('icon') ?? 48;

ThemeData themeFor(Brightness b) {
  var c = ColorScheme.fromSeed(seedColor: accent, brightness: b);
  c = c.copyWith(primary: accent, onPrimary: accent.computeLuminance() > .4 ? Colors.black : Colors.white);
  if (mode == 3 && b == Brightness.dark) c = c.copyWith(surface: Colors.black);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
  return ThemeData(
    colorScheme: c,
    scaffoldBackgroundColor: c.surface,
    appBarTheme: AppBarTheme(backgroundColor: c.surface, scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: c.onSurface)),
    cardTheme: CardThemeData(elevation: 0, color: (prefs.getBool('tiles') ?? true) ? c.surfaceContainerHigh : Colors.transparent, shape: shape),
    listTileTheme: ListTileThemeData(shape: shape, selectedTileColor: c.primary.withOpacity(selectAlpha)),
    navigationBarTheme: NavigationBarThemeData(height: 68, backgroundColor: c.surfaceContainer),
  );
}

Widget fileIcon(String p, double size) {
  final folder = FileSystemEntity.isDirectorySync(p);
  final t = typeOf(p);
  final (icon, col) = folder
      ? (Icons.folder_rounded, accent)
      : kinds[t] ?? (Icons.insert_drive_file_rounded, Colors.blueGrey);
  final box = Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: col.withAlpha(36), borderRadius: BorderRadius.circular(radius * .6)),
    child: Center(child: LiveIcon(folder ? 'Folder' : t, icon, col, size * .6)),
  );
  if (!folder && (t == 'Images' || t == 'Videos' || t == 'Audio')) return mediaThumb(p, size, box);
  return box;
}

class Dashboard extends StatelessWidget {
  final void Function(String) onCategory;
  final VoidCallback onBrowse;
  final List<Widget> recent;
  final void Function(String) onOpen;
  final List<(String, IconData, VoidCallback)> extra;
  const Dashboard({super.key, required this.onCategory, required this.onBrowse, required this.recent, required this.onOpen, required this.extra});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    const head = TextStyle(fontSize: 18, fontWeight: FontWeight.w700);
    return ListView(padding: const EdgeInsets.all(16), children: [
      InkWell(
        onTap: onBrowse,
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [c.primary, c.tertiary]),
          ),
          child: FutureBuilder<List<int>?>(
            future: native.invokeListMethod<int>('space', {'path': root}),
            builder: (_, s) {
              final d = s.data;
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Internal storage', style: TextStyle(color: c.onPrimary, fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(d == null ? 'Tap to browse' : '${sizeText(d[1])} free of ${sizeText(d[0])}', style: TextStyle(color: c.onPrimary)),
                const SizedBox(height: 16),
                LinearProgressIndicator(value: d == null ? 0 : 1 - d[1] / d[0], minHeight: 10,
                    borderRadius: BorderRadius.circular(8), color: c.onPrimary, backgroundColor: c.onPrimary.withAlpha(60)),
              ]);
            },
          ),
        ),
      ),
      const SizedBox(height: 24),
      const Text('Categories', style: head),
      GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          for (final (i, k) in kinds.entries.indexed)
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.82, end: 1.0),
              duration: Duration(milliseconds: 420 + i * 65),
              curve: Curves.easeOutBack,
              builder: (context, scale, child) => Opacity(
                opacity: ((scale - 0.82) / 0.18).clamp(0.0, 1.0).toDouble(),
                child: Transform.scale(scale: scale, child: child),
              ),
              child: Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(radius),
                  onTap: () => onCategory(k.key),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    ValueListenableBuilder<int>(
                      valueListenable: look,
                      builder: (context, _, __) {
                        final enabled = prefs.getBool('anim') ?? true;
                        return TickerMode(
                          enabled: enabled,
                          child: switch (k.key) {
                            'Images' => const GalleryIconAnimation(size: 48),
                            'Videos' => const SpinningDiscLoader(size: 48),
                            'Audio' => const AudioIconAnimation(size: 48),
                            'Documents' => const DocumentsPencilAnimation(size: 48),
                            'Archives' => const ZipFolderAnimation(size: 48),
                            'Apps' => const WavingAndroidMascot(size: 48),
                            _ => LiveIcon(k.key, k.value.$1, k.value.$2, 34),
                          },
                        );
                      },
                    ),
                    const SizedBox(height: 6),
                    Text(k.key, maxLines: 1),
                  ]),
                ),
              ),
            ),
        ],
      ),
      if (extra.isNotEmpty)
        Row(children: [
          for (final (n, e) in extra.indexed)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(radius),
                onTap: e.$3,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Column(children: [
                    // Coloured icon only, with no tile behind it.
                    ShaderMask(
                      shaderCallback: (box) => LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: const [
                        [Color(0xFF0A84FF), Color(0xFF00C2D7)],
                        [Color(0xFFFFB224), Color(0xFFF76B15)],
                        [Color(0xFF8E4EC6), Color(0xFFD6409F)],
                      ][n % 3]).createShader(box),
                      child: Icon(e.$2, color: Colors.white, size: 40),
                    ),
                    const SizedBox(height: 6),
                    Text(e.$1, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
            ),
        ]),
      UserShortcuts(onOpen),
      if (recent.isNotEmpty) ...[const SizedBox(height: 16), const Text('Recent', style: head), ...recent],
    ]);
  }
}

class Appearance extends StatelessWidget {
  const Appearance({super.key});

  Future<void> set(Future<bool> save) async {
    await save;
    look.value++;
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: look, builder: (_, __, ___) => Card(
        margin: const EdgeInsets.all(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Theme'),
            Wrap(spacing: 8, children: [
              for (final (i, n) in ['System', 'Light', 'Dark', 'Black'].indexed)
                ChoiceChip(label: Text(n), selected: mode == i, onSelected: (_) => set(prefs.setInt('mode', i))),
            ]),
            const SizedBox(height: 16),
            const Text('Accent color'),
            Wrap(children: [
              for (var i = 0; i < accents.length; i++)
                Column(children: [
                  for (final soft in [false, true])
                    IconButton(
                      iconSize: 32,
                      color: shade(i, soft),
                      icon: Icon((prefs.getInt('color') ?? 0) == i && (prefs.getBool('soft') ?? false) == soft ? Icons.check_circle : Icons.circle),
                      onPressed: () async {
                        await prefs.setBool('soft', soft);
                        await set(prefs.setInt('color', i));
                      },
                    ),
                ]),
            ]),
            const Text('Corner roundness'),
            Slider(value: radius, max: 32, onChanged: (v) => set(prefs.setDouble('radius', v))),
            const Text('Selection transparency'),
            Slider(value: selectAlpha, min: .1, max: .8, onChanged: (v) => set(prefs.setDouble('alpha', v))),
            const Text('Text size'),
            Slider(value: prefs.getDouble('text') ?? 1, min: .85, max: 1.3, onChanged: (v) => set(prefs.setDouble('text', v))),
            const Text('Icon size'),
            Slider(value: iconSize, min: 36, max: 64, onChanged: (v) => set(prefs.setDouble('icon', v))),
          ]),
        ),
      ));
}
