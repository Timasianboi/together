import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config.dart';
import 'core/theme.dart';
import 'features/activity/history_screen.dart';
import 'features/auth/auth_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/pairing/pairing_screen.dart';
import 'features/settings/settings_screen.dart';
import 'services/together_store.dart';

class TogetherApp extends StatelessWidget {
  const TogetherApp({super.key});

  @override
  Widget build(BuildContext context) {
    final app = MaterialApp(
      title: 'Together',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: Config.isConfigured ? const RootRouter() : const _NotConfigured(),
    );
    if (!Config.isConfigured) return app;
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, _) => SessionScope(
        userId: auth.currentUser?.id,
        create: () => TogetherStore(Supabase.instance.client),
        child: app,
      ),
    );
  }
}

/// Owns the store for the signed-in user and provides it ABOVE MaterialApp, so every
/// route (bottom sheets, dialogs, pushed screens) can reach it.
class SessionScope extends StatefulWidget {
  const SessionScope({super.key, required this.userId, required this.create, required this.child});
  final String? userId;
  final TogetherStore Function() create;
  final Widget child;

  @override
  State<SessionScope> createState() => _SessionScopeState();
}

class _SessionScopeState extends State<SessionScope> with WidgetsBindingObserver {
  TogetherStore? _store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sync();
  }

  @override
  void didUpdateWidget(SessionScope old) {
    super.didUpdateWidget(old);
    if (old.userId != widget.userId) _sync();
  }

  void _sync() {
    final old = _store;
    _store = widget.userId == null ? null : (widget.create()..start());
    // Dispose after this frame, once nothing below still listens to the old store.
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _store?.resume();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _store?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StoreScope(store: _store, child: widget.child);
}

/// Sign-in → pairing → main tabs, driven by the store.
class RootRouter extends StatelessWidget {
  const RootRouter({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.maybeOf(context);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 400),
      child: store == null
          ? const AuthScreen()
          : !store.coupleLoaded
              ? const Scaffold(key: ValueKey('loading'), body: Center(child: CircularProgressIndicator()))
              : store.couple == null
                  ? const PairingScreen()
                  : const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _tab, children: const [DashboardScreen(), HistoryScreen(), SettingsScreen()]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(CupertinoIcons.heart), selectedIcon: Icon(CupertinoIcons.heart_fill), label: 'Us'),
          NavigationDestination(icon: Icon(CupertinoIcons.clock), selectedIcon: Icon(CupertinoIcons.clock_fill), label: 'History'),
          NavigationDestination(icon: Icon(CupertinoIcons.gear), selectedIcon: Icon(CupertinoIcons.gear_solid), label: 'Settings'),
        ],
      ),
    );
  }
}

class _NotConfigured extends StatelessWidget {
  const _NotConfigured();

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'Supabase is not configured.\n\nCopy env.example.json to env.json, fill in your project URL and anon key, '
              'then run with --dart-define-from-file=env.json',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
}
