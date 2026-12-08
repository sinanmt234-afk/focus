import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class AppItem {
  final String id; // Android: package name, Windows: exe name
  final String name;
  AppItem(this.id, this.name);
}

class Session {
  final int endMs;
  final List<String> apps;
  Session(this.endMs, this.apps);
  Duration get remaining =>
      Duration(milliseconds: endMs - DateTime.now().millisecondsSinceEpoch);
  bool get active => remaining > Duration.zero;
}

class Blocker {
  static const _ch = MethodChannel('focuslock/native');

  // ---------- App list ----------
  static Future<List<AppItem>> listApps() async {
    if (Platform.isAndroid) {
      final List r = await _ch.invokeMethod('getApps');
      return r.map((e) => AppItem(e['id'] as String, e['name'] as String)).toList();
    }
    if (Platform.isWindows) {
      final res = await Process.run('tasklist', ['/fo', 'csv', '/nh']);
      const skip = {
        'system', 'svchost.exe', 'explorer.exe', 'taskhostw.exe', 'conhost.exe',
        'csrss.exe', 'wininit.exe', 'winlogon.exe', 'services.exe', 'lsass.exe',
        'dwm.exe', 'fontdrvhost.exe', 'sihost.exe', 'runtimebroker.exe',
        'searchhost.exe', 'ctfmon.exe', 'smss.exe', 'tasklist.exe',
        'powershell.exe', 'focuslock.exe', 'registry', 'idle',
      };
      final names = <String>{};
      for (final line in LineSplitter.split(res.stdout as String)) {
        final m = RegExp(r'^"([^"]+)"').firstMatch(line);
        final n = m?.group(1);
        if (n != null && n.toLowerCase().endsWith('.exe') && !skip.contains(n.toLowerCase())) {
          names.add(n);
        }
      }
      final list = names.map((n) => AppItem(n, n)).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return list;
    }
    return [];
  }

  // ---------- Android permissions ----------
  static Future<Map<String, bool>> permissions() async {
    if (!Platform.isAndroid) return {'accessibility': true};
    final m = await _ch.invokeMapMethod<String, bool>('status');
    return m ?? {};
  }

  static Future<void> openAccessibility() => _ch.invokeMethod('openAccessibility');

  // ---------- Session ----------
  static Future<Session?> current() async {
    if (Platform.isAndroid) {
      final m = await _ch.invokeMapMethod<String, dynamic>('getSession');
      if (m == null) return null;
      final s = Session(m['end'] as int, List<String>.from(m['apps'] as List));
      return s.active ? s : null;
    }
    if (Platform.isWindows) {
      final f = File('${(await getApplicationSupportDirectory()).path}\\session.json');
      if (!await f.exists()) return null;
      final j = jsonDecode(await f.readAsString());
      final s = Session(j['end'] as int, List<String>.from(j['apps']));
      return s.active ? s : null;
    }
    return null;
  }

  static Future<void> start(List<String> ids, int minutes) async {
    final endMs = DateTime.now().millisecondsSinceEpoch + minutes * 60000;
    if (Platform.isAndroid) {
      await _ch.invokeMethod('startSession', {'apps': ids, 'end': endMs});
    } else if (Platform.isWindows) {
      final dir = await getApplicationSupportDirectory();
      final exe = Platform.resolvedExecutable;
      await File('${dir.path}\\session.json')
          .writeAsString(jsonEncode({'end': endMs, 'apps': ids, 'exe': exe}));
      await File('${dir.path}\\watchdog.ps1').writeAsString(_watchdog);
      // auto-start after reboot while a session is running (watchdog removes it at the end)
      await Process.run('reg', [
        'add', r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run',
        '/v', 'FocusLock', '/d', '"$exe"', '/f'
      ]);
      await _launchWatchdog(dir);
    }
  }

  /// Called on app start: if a session is running but the watchdog died, restart it.
  static Future<void> ensureWatchdog() async {
    if (!Platform.isWindows) return;
    final s = await current();
    if (s == null) return;
    final dir = await getApplicationSupportDirectory();
    final hb = File('${dir.path}\\heartbeat.txt');
    final alive = await hb.exists() &&
        DateTime.now().difference(await hb.lastModified()).inSeconds < 5;
    if (!alive) await _launchWatchdog(dir);
  }

  static Future<void> _launchWatchdog(Directory dir) async {
    await Process.start(
      'powershell',
      [
        '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass',
        '-File', '${dir.path}\\watchdog.ps1',
        '-Session', '${dir.path}\\session.json',
        '-Hb', '${dir.path}\\heartbeat.txt',
      ],
      mode: ProcessStartMode.detached,
    );
  }

  // Runs independently of the app: kills blocked apps, relaunches FocusLock if it is killed.
  static const _watchdog = r'''
param($Session, $Hb)
$cfg = Get-Content $Session -Raw | ConvertFrom-Json
$end = [DateTimeOffset]::FromUnixTimeMilliseconds([int64]$cfg.end).UtcDateTime
$names = @($cfg.apps | ForEach-Object { [IO.Path]::GetFileNameWithoutExtension($_) })
$self = [IO.Path]::GetFileNameWithoutExtension($cfg.exe)
while ((Get-Date).ToUniversalTime() -lt $end) {
  foreach ($n in $names) {
    Get-Process -Name $n -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  }
  if (-not (Get-Process -Name $self -ErrorAction SilentlyContinue)) { Start-Process $cfg.exe }
  Set-Content -Path $Hb -Value (Get-Date).Ticks
  Start-Sleep -Milliseconds 700
}
Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'FocusLock' -ErrorAction SilentlyContinue
Remove-Item $Session -ErrorAction SilentlyContinue
''';
}
