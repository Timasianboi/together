import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/presence.dart';
import '../../core/theme.dart';
import '../../services/together_store.dart';
import '../../shared/widgets/ui.dart';

/// The one-paste link a Shortcuts automation opens to report activity (see supabase/functions/report).
/// Link for ONE multi-app automation: the user appends Shortcuts' "Shortcut Input" (the app's name)
/// right after `app=`, so it must stay last.
String autoLink(String token, String action) =>
    '${Config.supabaseUrl}/functions/v1/report?key=$token&do=$action&app=';

String reportLink(String token, String report) =>
    '${Config.supabaseUrl}/functions/v1/report?key=$token&do=${Uri.encodeQueryComponent(report)}';

/// Guides the user through the iOS Shortcuts setup: every automation is one pasted link.
///
/// Why Shortcuts: iOS gives no app (including Together) access to which app is in the
/// foreground. Personal Automations ("When TikTok is opened/closed") are the only
/// user-controlled, live signal, and Apple requires the user to create them by hand.
class ShortcutsSetupScreen extends StatelessWidget {
  const ShortcutsSetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final text = Theme.of(context).textTheme;
    final token = store.deviceToken;
    final apps = store.settings?.apps ?? const [];

    void copy(String value, String what) {
      Clipboard.setData(ClipboardData(text: value));
      showToast(context, '$what copied. Paste it into Shortcuts.');
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Shortcuts & widget')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 40), children: [
        Text('Your iPhone tells Together when you open or close the apps you pick, using automations in '
            'Apple\'s Shortcuts app. Each one is a single pasted link, and you can delete them any time.',
            style: text.bodyLarge?.copyWith(height: 1.4)),

        const SectionLabel('1 · Device key'),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              token == null
                  ? 'Create a private key for this iPhone. It goes inside your links, so treat them like a password.'
                  : 'Your key is ready and built into the links below. Making a new one turns the old links off.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: 12),
            BusyButton(
              label: token == null ? 'Create device key' : 'Make a new key',
              outlined: token != null,
              onPressed: () async {
                if (token != null &&
                    !await _confirm(context, 'Make a new key?',
                        'All your automations and your widget stop working until you paste the new links into them and copy the widget script again.')) {
                  return;
                }
                await store.rotateDeviceToken();
              },
            ),
          ]),
        ),

        const SectionLabel('2 · Opening: one automation for all apps'),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FilledButton.tonal(
              onPressed: token == null ? null : () => copy(autoLink(token, 'open'), 'Open link'),
              child: const Text('Copy open link'),
            ),
            const SizedBox(height: 8),
            const _Step(n: 1, text: 'Shortcuts → Automation → + → App → Choose: tick EVERY app you want to share. Tick "Is Opened" only.'),
            const _Step(n: 2, text: 'Select "Run Immediately", turn off "Notify When Run", tap Next → New Blank Automation.'),
            const _Step(n: 3, text: 'Add Action → search "Get Contents of URL" → tap it. Tap the blue URL field and paste.'),
            const _Step(n: 4, text: 'With the cursor at the very end of the link (after "app="), tap "Shortcut Input" in the bar above the keyboard. Tap Done.'),
          ]),
        ),

        const SectionLabel('3 · Closing: one automation for all apps'),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FilledButton.tonal(
              onPressed: token == null ? null : () => copy(autoLink(token, 'close'), 'Close link'),
              child: const Text('Copy close link'),
            ),
            const SizedBox(height: 8),
            const _Step(n: 1, text: 'Same as above, but tick "Is Closed" only, and paste the close link.'),
            const _Step(n: 2, text: 'Again, tap "Shortcut Input" at the very end of the link. Tap Done.'),
          ]),
        ),

        const SectionLabel('4 · Check it works'),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Open one of your apps, then come back here.', style: text.bodyMedium),
            const SizedBox(height: 10),
            _LastReport(store: store),
          ]),
        ),

        const SizedBox(height: 12),
        Card(
          child: ExpansionTile(
            title: const Text('Plan B: one automation per app'),
            subtitle: const Text('Only if the check above stays empty after opening an app'),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            children: [
              const _Step(n: 1, text: 'Delete the "Is Opened" automation from step 2 (keep the closing one, but remove "Shortcut Input" from its link).'),
              const _Step(n: 2, text: 'For each app: Automation → + → App → that app only → "Is Opened" → Run Immediately → Get Contents of URL → paste its link below.'),
              for (final a in apps)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    AppBadge(emoji: a.emoji, color: a.color, size: 34),
                    const SizedBox(width: 12),
                    Expanded(child: Text(a.name, style: text.titleSmall)),
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                      onPressed: token == null ? null : () => copy(reportLink(token, '${a.key} open'), '${a.name} link'),
                      child: const Text('Copy link'),
                    ),
                  ]),
                ),
            ],
          ),
        ),

        const SectionLabel('5 · Home Screen widget'),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const _Step(n: 1, text: 'Install "Scriptable" from the App Store (free).'),
            const _Step(n: 2, text: 'Tap the button below. It copies a widget script that already contains your device key.'),
            const _Step(n: 3, text: 'In Scriptable tap +, paste, then tap the title at the top and rename it to Together.'),
            const _Step(n: 4, text: 'On your Home Screen: long-press → Edit → Add Widget → Scriptable → pick small, medium or large.'),
            const _Step(n: 5, text: 'Long-press the new widget → Edit Widget → Script: Together.'),
            const SizedBox(height: 8),
            BusyButton(
              label: 'Copy widget script',
              onPressed: token == null
                  ? null
                  : () async {
                      final template = await rootBundle.loadString('assets/scriptable/together_widget.js');
                      final script = template
                          .replaceFirst('__SUPABASE_URL__', Config.supabaseUrl)
                          .replaceFirst('__SUPABASE_KEY__', Config.supabaseAnonKey)
                          .replaceFirst('__DEVICE_TOKEN__', token);
                      await Clipboard.setData(ClipboardData(text: script));
                      if (context.mounted) showToast(context, 'Widget script copied. Paste it into Scriptable.');
                    },
            ),
          ]),
        ),
        const SizedBox(height: 16),
        Text(
          'Good to know: iOS only runs automations for apps you add, and it may skip or delay one now and then. '
          'That\'s why Together marks activity as outdated after 30 minutes without an update.',
          style: text.bodySmall?.copyWith(height: 1.4),
        ),
      ]),
    );
  }
}

Future<bool> _confirm(BuildContext context, String title, String body) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Continue')),
        ],
      ),
    ) ??
    false;

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.text});
  final int n;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: Palette.blush.withValues(alpha: 0.5),
            child: Text('$n', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Palette.plum)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.35))),
        ]),
      );
}

/// Live view of this phone's last report, so the user sees straight away whether the automations work.
class _LastReport extends StatelessWidget {
  const _LastReport({required this.store});
  final TogetherStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final s = store.myStatus;
          final fresh = s != null && s.appName != null && DateTime.now().difference(s.updatedAt) < const Duration(minutes: 10);
          final text = Theme.of(context).textTheme;
          return Row(children: [
            Icon(fresh ? Icons.check_circle_rounded : Icons.hourglass_empty_rounded,
                color: fresh ? Colors.green : Palette.lavender),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                fresh
                    ? 'It works! Last report: ${s.appName} ${s.state == 'active' ? 'opened' : 'closed'} ${timeAgo(s.updatedAt, DateTime.now())}.'
                    : 'Waiting for your first report…',
                style: text.bodyMedium,
              ),
            ),
          ]);
        },
      );
}
