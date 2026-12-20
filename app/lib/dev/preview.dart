// Dev-only design preview with sample data (no Supabase needed):
//   flutter run -d chrome -t lib/dev/preview.dart
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../features/activity/models.dart';
import '../features/auth/auth_screen.dart';
import '../features/dashboard/person_card.dart';

final now = DateTime.now();

ActivityStatus sample(String state, {String? app, String? emoji, String? color, Duration ago = Duration.zero}) => ActivityStatus(
      userId: 'x',
      state: state,
      appName: app,
      appEmoji: emoji,
      appColor: color,
      updatedAt: now.subtract(ago),
      lastActiveAt: state == 'paused' ? null : now.subtract(ago),
    );

final samples = <(String, ActivityStatus)>[
  ('Ana', sample('active', app: 'TikTok', emoji: '🎵', color: '#111111', ago: const Duration(minutes: 2))),
  ('Tim', sample('active', app: 'Instagram', emoji: '📸', color: '#E1306C', ago: const Duration(minutes: 1))),
  ('Sam', sample('idle', app: 'Spotify', emoji: '🎧', color: '#1DB954', ago: const Duration(minutes: 3))),
  ('Lea', sample('active', app: 'YouTube', emoji: '▶️', color: '#FF0000', ago: const Duration(hours: 2))),
  ('Max', sample('idle', app: 'Safari', emoji: '🧭', color: '#0A84FF', ago: const Duration(hours: 5))),
  ('Zoe', sample('paused')),
];

void main() => runApp(const _Preview());

class _Preview extends StatefulWidget {
  const _Preview();

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  bool dark = false;
  bool auth = false;

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(dark ? Brightness.dark : Brightness.light),
        home: auth
            ? const AuthScreen()
            : Scaffold(
                appBar: AppBar(title: const Text('Preview'), actions: [
                  IconButton(icon: const Icon(Icons.login), onPressed: () => setState(() => auth = true)),
                  IconButton(icon: const Icon(Icons.dark_mode), onPressed: () => setState(() => dark = !dark)),
                ]),
                body: ListView.separated(
                  padding: const EdgeInsets.all(20),
                  itemCount: samples.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  itemBuilder: (_, i) => PersonCard(
                    profile: Profile(id: '$i', displayName: samples[i].$1),
                    status: samples[i].$2,
                    now: now,
                    isMe: i == 1,
                  ),
                ),
              ),
      );
}
