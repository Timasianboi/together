import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons, CupertinoPageRoute;
import 'package:material_ui/material_ui.dart';

import '../../core/presence.dart';
import '../../core/theme.dart';
import '../../services/together_store.dart';
import '../../shared/widgets/ui.dart';
import '../activity/sharing.dart';
import '../activity/shortcuts_setup_screen.dart';
import 'app_changes_banner.dart';
import 'person_card.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final text = Theme.of(context).textTheme;
    final settings = store.settings;
    final sharing = settings?.sharingEnabled ?? false;
    final since = store.couple?.togetherSince;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [
          Row(children: [
            Expanded(child: Text('Together ♡', style: text.headlineMedium)),
            _SharingPill(on: sharing, onTap: settings == null ? null : () => setSharingWithConsent(context, !sharing)),
          ]),
          if (since != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('${daysTogether(since, store.now)} days together', style: text.bodyMedium?.copyWith(color: Palette.rose)),
            ),
          if (store.connectionError != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(store.connectionError!, style: text.bodySmall?.copyWith(color: Palette.amber)),
            ),
          const SizedBox(height: 20),
          if (store.unseenAppChanges.isNotEmpty) ...[
            AppChangesBanner(name: store.partnerProfile?.displayName ?? 'Your partner', changes: store.unseenAppChanges,
                now: store.now, onDismiss: store.markAppChangesSeen),
            const SizedBox(height: 14),
          ],
          if (store.partnerProfile != null)
            PersonCard(profile: store.partnerProfile!, status: store.partnerStatus, now: store.now),
          const SizedBox(height: 14),
          if (store.myProfile != null)
            PersonCard(profile: store.myProfile!, status: store.myStatus, now: store.now, isMe: true),
          if (settings != null && settings.consentedAt == null) ...[
            const SizedBox(height: 14),
            _CallToAction(
              icon: CupertinoIcons.heart_circle,
              title: 'Start sharing',
              body: 'Choose which apps ${store.partnerProfile?.displayName ?? 'your partner'} can see you using. Nothing is shared until you agree.',
              onTap: () => setSharingWithConsent(context, true),
            ),
          ] else if (sharing && store.deviceToken == null) ...[
            const SizedBox(height: 14),
            _CallToAction(
              icon: CupertinoIcons.bolt_circle,
              title: 'Connect your Shortcuts',
              body: 'Two minutes of setup lets your iPhone tell Together when you open your chosen apps.',
              onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => const ShortcutsSetupScreen())),
            ),
          ],
          if (since != null) ...[
            const SizedBox(height: 14),
            _AnniversaryCard(since: since, now: store.now),
          ],
        ]),
      ),
    );
  }
}

class _SharingPill extends StatelessWidget {
  const _SharingPill({required this.on, this.onTap});
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = on ? Palette.live : Palette.lavender;
    return Semantics(
      button: true,
      label: on ? 'Sharing is on. Tap to pause.' : 'Sharing is paused. Tap to turn on.',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(on ? CupertinoIcons.dot_radiowaves_left_right : CupertinoIcons.pause_fill, size: 16, color: color),
            const SizedBox(width: 6),
            Text(on ? 'Sharing' : 'Paused', style: TextStyle(fontWeight: FontWeight.w600, color: Color.lerp(color, Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black, 0.3))),
          ]),
        ),
      ),
    );
  }
}

class _CallToAction extends StatelessWidget {
  const _CallToAction({required this.icon, required this.title, required this.body, required this.onTap});
  final IconData icon;
  final String title, body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SoftCard(
      onTap: onTap,
      child: Row(children: [
        Icon(icon, size: 36, color: Palette.rose),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(body, style: text.bodyMedium),
          ]),
        ),
        const Icon(CupertinoIcons.chevron_right, size: 18),
      ]),
    );
  }
}

class _AnniversaryCard extends StatelessWidget {
  const _AnniversaryCard({required this.since, required this.now});
  final DateTime since, now;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final until = daysUntilAnniversary(since, now);
    Widget stat(String value, String label) => Expanded(
          child: Column(children: [
            Text(value, style: text.headlineMedium?.copyWith(color: Palette.rose)),
            Text(label, style: text.bodySmall),
          ]),
        );
    return SoftCard(
      child: Row(children: [
        stat('${daysTogether(since, now)}', 'days together'),
        Container(width: 1, height: 40, color: Palette.blush),
        stat(until == 0 ? '🎉' : '$until', until == 0 ? 'happy anniversary!' : 'days to anniversary'),
      ]),
    );
  }
}
