import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'extras.dart';
import 'main.dart';

/// A small passive-mode FTP server limited to one folder or one file.
class FtpServer {
  static ServerSocket? server;
  static final clients = <Socket>{};
  static String base = root, password = '';
  static String? onlyFile;

  static Future<void> start(String path) async {
    await stop();
    final isFile = FileSystemEntity.isFileSync(path);
    onlyFile = isFile ? path : null;
    base = isFile ? File(path).parent.path : path;
    password = '${100000 + Random.secure().nextInt(900000)}';
    server = await ServerSocket.bind(InternetAddress.anyIPv4, 2121);
    server!.listen((c) => _Session(c).serve());
  }

  static Future<void> stop() async {
    await server?.close();
    server = null;
    for (final c in clients.toList()) {
      c.destroy();
    }
    clients.clear();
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
  String text = 'Starting...';

  @override
  void initState() {
    super.initState();
    begin();
  }

  Future<void> begin() async {
    try {
      await FtpServer.start(widget.path);
      final nets = await NetworkInterface.list(type: InternetAddressType.IPv4);
      final all = [for (final n in nets) for (final a in n.addresses) (n.name, a.address)];
      final wifi = all.where((a) => a.$1.startsWith('wlan') || a.$1.startsWith('ap')).toList();
      text = wifi.isEmpty
          ? 'Connect to Wi-Fi or turn on your hotspot, then open this page again.'
          : 'ftp://${wifi.first.$2}:2121\n\nUser: folderly\nPassword: ${FtpServer.password}';
    } catch (e) {
      text = 'Could not start: $e';
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    FtpServer.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Wi-Fi transfer')),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          const Icon(Icons.wifi_tethering, size: 80),
          const SizedBox(height: 16),
          Text('Sharing: ${widget.path == root ? 'All internal storage' : nameOf(widget.path)}', textAlign: TextAlign.center),
          const SizedBox(height: 24),
          SelectableText(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20)),
          const SizedBox(height: 24),
          const Text('On the other device, open this address in a file manager or FTP app. Keep this page open with the screen on. '
              'FTP is not encrypted, so use only Wi-Fi you trust.', textAlign: TextAlign.center),
        ]),
      );
}
