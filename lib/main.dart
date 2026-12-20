import 'dart:async';

import 'package:flutter/material.dart';

import 'core.dart';
import 'home.dart';
import 'hud.dart';
import 'library.dart';
import 'talk.dart';
import 'train.dart';

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    String? err;
    try {
      await core.init();
    } catch (e) {
      err = '$e';
    }
    runApp(MaterialApp(
      title: 'Ultron',
      debugShowCheckedModeBanner: false,
      theme: theme(),
      home: err == null ? const Shell() : ErrorPage(err),
    ));
  }, (e, s) {});
}

ThemeData theme() => ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme.dark(primary: accent, onPrimary: onAccent, surface: panel, onSurface: ink),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: panel,
        indicatorColor: const Color(0x223FD3C0),
        labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 12, color: muted)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: onAccent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: accent,
          side: const BorderSide(color: line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      core.onAppResumed();
    } else if (s == AppLifecycleState.paused) {
      core.onAppPaused();
    }
  }

  void go(int i) => setState(() => tab = i);

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          bottom: false,
          child: IndexedStack(index: tab, children: [
            HomePage(onTalk: () => go(1), onTrain: () => go(2)),
            const TalkPage(),
            const TrainPage(),
            const LibraryPage(),
          ]),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: go,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Home'),
            NavigationDestination(icon: Icon(Icons.graphic_eq), label: 'Ultron'),
            NavigationDestination(icon: Icon(Icons.fitness_center_outlined), label: 'Train'),
            NavigationDestination(icon: Icon(Icons.apps_outlined), label: 'Library'),
          ],
        ),
      );
}

class ErrorPage extends StatelessWidget {
  final String e;
  const ErrorPage(this.e, {super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(20), children: [
            hudTitle('Ultron could not start', size: 24),
            const SizedBox(height: 12),
            SelectableText(e, style: const TextStyle(color: muted)),
          ]),
        ),
      );
}
