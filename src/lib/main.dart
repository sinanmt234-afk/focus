import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';
import 'blocker.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows) {
    await windowManager.ensureInitialized();
    await windowManager.setPreventClose(true);
    await Blocker.ensureWatchdog();
  }
  runApp(const FocusApp());
}

class FocusApp extends StatelessWidget {
  const FocusApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'FocusLock',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
        home: const Home(),
      );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WindowListener, WidgetsBindingObserver {
  List<AppItem> apps = [];
  final Set<String> selected = {};
  String query = '';
  int minutes = 30;
  Session? session;
  Map<String, bool> perms = {};
  Timer? timer;
  final manual = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isWindows) windowManager.addListener(this);
    _load();
    timer = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (session != null && !session!.active) session = null;
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (Platform.isWindows) windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _load();
  }

  // Windows: closing the window during a session only minimizes it.
  @override
  void onWindowClose() async {
    if (session?.active ?? false) {
      await windowManager.minimize();
    } else {
      await windowManager.destroy();
    }
  }

  Future<void> _load() async {
    final s = await Blocker.current();
    final p = await Blocker.permissions();
    final a = apps.isEmpty ? await Blocker.listApps() : apps;
    if (mounted) setState(() { session = s; perms = p; apps = a; });
  }

  Future<void> _start() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Start focus?'),
        content: Text('${selected.length} app(s) will be blocked for $minutes minutes.\n'
            'You will NOT be able to stop this early.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Start')),
        ],
      ),
    );
    if (ok != true) return;
    await Blocker.start(selected.toList(), minutes);
    await _load();
  }

  String _fmt(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final s = session;
    if (s != null && s.active) return _focusing(s);
    return _setup();
  }

  Widget _focusing(Session s) => PopScope(
        canPop: false,
        child: Scaffold(
          body: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.lock, size: 72),
              const SizedBox(height: 16),
              Text(_fmt(s.remaining),
                  style: Theme.of(context).textTheme.displayLarge),
              const SizedBox(height: 8),
              Text('Focus mode active • ${s.apps.length} apps blocked'),
            ]),
          ),
        ),
      );

  Widget _setup() {
    final shown = apps
        .where((a) => a.name.toLowerCase().contains(query.toLowerCase()))
        .toList();
    final needsA11y = Platform.isAndroid && perms['accessibility'] != true;
    return Scaffold(
      appBar: AppBar(title: const Text('FocusLock')),
      body: Column(children: [
        if (needsA11y)
          ListTile(
            tileColor: Colors.amber.shade100,
            leading: const Icon(Icons.warning),
            title: const Text('Enable the FocusLock Blocker accessibility service'),
            trailing: const Icon(Icons.chevron_right),
            onTap: Blocker.openAccessibility,
          ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search), hintText: 'Search apps', border: OutlineInputBorder()),
            onChanged: (v) => setState(() => query = v),
          ),
        ),
        if (Platform.isWindows)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: manual,
                  decoration: const InputDecoration(
                      hintText: 'Add by name, e.g. chrome.exe', border: OutlineInputBorder()),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add),
                onPressed: () {
                  var n = manual.text.trim();
                  if (n.isEmpty) return;
                  if (!n.toLowerCase().endsWith('.exe')) n += '.exe';
                  setState(() {
                    if (!apps.any((a) => a.id.toLowerCase() == n.toLowerCase())) {
                      apps.insert(0, AppItem(n, n));
                    }
                    selected.add(n);
                    manual.clear();
                  });
                },
              ),
              IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: () async {
                    final a = await Blocker.listApps();
                    setState(() => apps = a);
                  }),
            ]),
          ),
        Expanded(
          child: ListView.builder(
            itemCount: shown.length,
            itemBuilder: (c, i) {
              final a = shown[i];
              return CheckboxListTile(
                title: Text(a.name),
                subtitle: Platform.isAndroid ? Text(a.id) : null,
                value: selected.contains(a.id),
                onChanged: (v) => setState(() => v! ? selected.add(a.id) : selected.remove(a.id)),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            Wrap(spacing: 8, children: [
              for (final m in [15, 30, 45, 60, 90, 120, 180])
                ChoiceChip(
                  label: Text(m >= 60 ? '${m / 60 == (m ~/ 60) ? m ~/ 60 : m / 60}h' : '${m}m'),
                  selected: minutes == m,
                  onSelected: (_) => setState(() => minutes = m),
                ),
            ]),
            Slider(
              min: 5, max: 480, divisions: 95,
              value: minutes.toDouble().clamp(5, 480),
              label: '$minutes min',
              onChanged: (v) => setState(() => minutes = v.round()),
            ),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.play_arrow),
                label: Text('Start Focus ($minutes min)'),
                onPressed: selected.isEmpty || needsA11y ? null : _start,
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}
