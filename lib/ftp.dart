import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'picker.dart';
import 'extras.dart';
import 'main.dart';

/// A small passive-mode FTP server limited to one folder or one file.
class FtpServer {
  static ServerSocket? server;
  static final clients = <Socket>{};
  static String base = root, password = '';
  static String? onlyFile;
  static String shared = root, ip = '';
  static final running = ValueNotifier(false);
  static const service = MethodChannel('files/share');

  static String get address => 'ftp://$ip:2121';

  static Future<void> start(String path) async {
    await stop();
    final isFile = FileSystemEntity.isFileSync(path);
    onlyFile = isFile ? path : null;
    base = isFile ? File(path).parent.path : path;
    password = '${100000 + Random.secure().nextInt(900000)}';
    server = await ServerSocket.bind(InternetAddress.anyIPv4, 2121);
    server!.listen((c) => _Session(c).serve());
    shared = path;
    final nets = await NetworkInterface.list(type: InternetAddressType.IPv4);
    final wifi = [
      for (final n in nets)
        if (n.name.startsWith('wlan') || n.name.startsWith('ap') || n.name.startsWith('swlan'))
          for (final a in n.addresses) a.address
    ];
    if (wifi.isEmpty) {
      await stop();
      throw 'Connect to Wi-Fi or turn on your hotspot first';
    }
    ip = wifi.first;
    service.setMethodCallHandler((call) async {
      if (call.method == 'stopped') await stop();
    });
    try {
      await service.invokeMethod('start', {'text': address});
    } catch (_) {
      await stop();
      rethrow;
    }
    running.value = true;
  }

  static Future<void> stop() async {
    await server?.close();
    server = null;
    for (final c in clients.toList()) {
      c.destroy();
    }
    clients.clear();
    running.value = false;
    try {
      await service.invokeMethod('stop');
    } catch (_) {}
  }
}

class _Session {
  final Socket control;
  _Session(this.control);
  String cwd = '/', user = '';
  String? renameFrom;
  bool loggedIn = false;
  int tries = 0;
  ServerSocket? passive;
  Future<Socket>? data;

  void reply(String s) => control.write('$s\r\n');

  /// The real path for a client path, or null when outside the share.
  String? real(String arg) {
    final parts = <String>[];
    for (final s in (arg.startsWith('/') ? arg : '$cwd/$arg').split('/')) {
      if (s == '..') {
        if (parts.isNotEmpty) parts.removeLast();
      } else if (s.isNotEmpty && s != '.') {
        parts.add(s);
      }
    }
    final p = parts.isEmpty ? FtpServer.base : '${FtpServer.base}/${parts.join('/')}';
    if (p == vault || p.startsWith('$vault/')) return null;
    final only = FtpServer.onlyFile;
    return only == null || p == only || p == FtpServer.base ? p : null;
  }

  Future<void> serve() async {
    FtpServer.clients.add(control);
    control.done.catchError((_) {});
    reply('220 Folderly FTP');
    try {
      await for (final line in control.cast<List<int>>().transform(const Utf8Decoder(allowMalformed: true)).transform(const LineSplitter())) {
        final i = line.indexOf(' ');
        final cmd = (i < 0 ? line : line.substring(0, i)).toUpperCase();
        final arg = i < 0 ? '' : line.substring(i + 1);
        try {
          await handle(cmd, arg);
        } catch (_) {
          reply('550 Failed');
        }
        if (cmd == 'QUIT') break;
      }
    } catch (_) {}
    await passive?.close();
    FtpServer.clients.remove(control);
    control.destroy();
  }

  Future<void> send(Future<void> Function(Socket) work) async {
    if (data == null) return reply('425 Use passive mode');
    reply('150 Opening connection');
    final s = await data!.timeout(const Duration(seconds: 15));
    try {
      await work(s);
      await s.flush();
      await s.close();
      reply('226 Done');
    } finally {
      s.destroy();
      await passive?.close();
      data = null;
    }
  }

  Future<void> handle(String cmd, String arg) async {
    if (cmd == 'USER') {
      user = arg;
      return reply('331 Password required');
    }
    if (cmd == 'PASS') {
      loggedIn = user == 'folderly' && arg == FtpServer.password;
      if (!loggedIn && ++tries >= 3) {
        await FtpServer.stop();
        return;
      }
      return reply(loggedIn ? '230 Logged in' : '530 Wrong password');
    }
    if (cmd == 'QUIT') return reply('221 Bye');
    if (!loggedIn) return reply('530 Log in first');
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final p = real(arg.startsWith('-') ? '' : arg);
    switch (cmd) {
      case 'SYST':
        reply('215 UNIX Type: L8');
      case 'FEAT':
        reply('211-Features\r\n UTF8\r\n SIZE\r\n211 End');
      case 'OPTS' || 'TYPE' || 'NOOP':
        reply('200 OK');
      case 'PWD':
        reply('257 "$cwd"');
      case 'CWD' || 'CDUP':
        final to = real(cmd == 'CDUP' ? '..' : arg);
        if (to == null || !Directory(to).existsSync()) return reply('550 No such folder');
        cwd = to == FtpServer.base ? '/' : to.substring(FtpServer.base.length);
        reply('250 OK');
      case 'PASV' || 'EPSV':
        await passive?.close();
        passive = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
        data = passive!.first;
        final port = passive!.port;
        if (cmd == 'EPSV') return reply('229 Passive (|||$port|)');
        final ip = control.address.address.replaceAll('::ffff:', '').replaceAll('.', ',');
        reply('227 Passive ($ip,${port >> 8},${port & 255})');
      case 'LIST' || 'NLST':
        if (p == null) return reply('550 Not allowed');
        await send((s) async {
          final entries = FtpServer.onlyFile != null ? [File(FtpServer.onlyFile!)] : Directory(p).listSync();
          for (final e in entries) {
            if (e.path == vault) continue;
            final st = e.statSync();
            final d = st.modified;
            final when = '${months[d.month - 1]} ${d.day} ${d.year}';
            s.add(utf8.encode(cmd == 'NLST'
                ? '${nameOf(e.path)}\r\n'
                : '${e is Directory ? 'd' : '-'}rw-rw-rw- 1 a a ${st.size} $when ${nameOf(e.path)}\r\n'));
          }
        });
      case 'SIZE':
        reply(p != null && File(p).existsSync() ? '213 ${File(p).lengthSync()}' : '550 No such file');
      case 'RETR':
        if (p == null || !File(p).existsSync()) return reply('550 No such file');
        await send((s) => s.addStream(File(p).openRead()));
      case 'STOR':
        if (p == null || FtpServer.onlyFile != null) return reply('550 Not allowed');
        await send((s) async {
          final part = File('$p.part');
          await s.cast<List<int>>().pipe(part.openWrite());
          await part.rename(p);
        });
      case 'DELE' || 'RMD' || 'MKD' || 'RNFR' || 'RNTO':
        if (p == null || p == FtpServer.base || FtpServer.onlyFile != null) return reply('550 Not allowed');
        if (cmd == 'DELE') await File(p).delete();
        if (cmd == 'RMD') await Directory(p).delete();
        if (cmd == 'MKD') await Directory(p).create();
        if (cmd == 'RNFR') {
          renameFrom = p;
          return reply('350 Ready');
        }
        if (cmd == 'RNTO') {
          if (renameFrom == null || exists(p)) return reply('550 Failed');
          FileSystemEntity.isDirectorySync(renameFrom!) ? await Directory(renameFrom!).rename(p) : await File(renameFrom!).rename(p);
        }
        reply(cmd == 'MKD' ? '257 Created' : '250 OK');
      default:
        reply('502 Not supported');
    }
  }
}

class FtpScreen extends StatefulWidget {
  final String path;
  const FtpScreen(this.path, {super.key});
  @override
  State<FtpScreen> createState() => _FtpState();
}

class _FtpState extends State<FtpScreen> {
  late String path = FtpServer.running.value && widget.path == root ? FtpServer.shared : widget.path;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    // Chosen from the selection menu: start straight away.
    if (widget.path != root) toggle(true);
  }

  Future<void> toggle(bool on) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      on ? await FtpServer.start(path) : await FtpServer.stop();
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> choose(String? folder) async {
    if (folder == null || !mounted) return;
    path = folder;
    FtpServer.running.value ? await toggle(true) : setState(() {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Wi-Fi transfer')),
        body: ValueListenableBuilder<bool>(
          valueListenable: FtpServer.running,
          builder: (_, on, __) {
            final login = 'ftp://folderly:${FtpServer.password}@${FtpServer.ip}:2121';
            return ListView(padding: const EdgeInsets.all(20), children: [
              SwitchListTile(title: Text(on ? 'Sharing is on' : 'Sharing is off'), value: on, onChanged: busy ? null : toggle),
              ListTile(
                leading: const Icon(Icons.folder_shared),
                title: Text(path == root ? 'All internal storage' : nameOf(path)),
                subtitle: const Text('What is being shared'),
              ),
              Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
                OutlinedButton.icon(icon: const Icon(Icons.folder_open), label: const Text('Share a folder'), onPressed: busy ? null : () async => choose(await pickPath(context, title: 'Folder to share'))),
                OutlinedButton.icon(icon: const Icon(Icons.storage), label: const Text('Share everything'), onPressed: busy ? null : () => choose(root)),
              ]),
              if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!, textAlign: TextAlign.center)),
              if (on) ...[
                const SizedBox(height: 16),
                Center(child: Container(color: Colors.white, padding: const EdgeInsets.all(8), child: QrImageView(data: login, size: 220))),
                const SizedBox(height: 12),
                SelectableText('${FtpServer.address}\n\nUser: folderly\nPassword: ${FtpServer.password}',
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
                TextButton.icon(icon: const Icon(Icons.copy), label: const Text('Copy address'), onPressed: () => Clipboard.setData(ClipboardData(text: FtpServer.address))),
                const Text('Sharing continues in the background until you turn it off. FTP is not encrypted, so use only Wi-Fi you trust.', textAlign: TextAlign.center),
              ],
            ]);
          },
        ),
      );
}
