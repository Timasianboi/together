import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/theme.dart';
import '../../services/together_store.dart';
import '../../shared/widgets/ui.dart';

/// The one-paste link a Shortcuts automation opens to report activity (see supabase/functions/report).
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

        const SectionLabel('2 · One automation per app (opening)'),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const _Step(n: 1, text: 'Tap "Copy link" next to an app below.'),
            const _Step(n: 2, text: 'Shortcuts → Automation → + → App → Choose that app. Tick "Is Opened" only.'),
            const _Step(n: 3, text: 'Select "Run Immediately", turn off "Notify When Run", tap Next.'),
            const _Step(n: 4, text: 'New Blank Automation → Add Action → search "Get Contents of URL" → tap it.'),
            const _Step(n: 5, text: 'Tap the blue URL field, paste, then tap Done. Repeat for each app.'),
            const SizedBox(height: 8),
            if (token == null) Text('Create a device key first ↑', style: text.bodySmall),
            if (apps.isEmpty) Text('Add apps in Settings → Monitored apps first.', style: text.bodyMedium),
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
          ]),
        ),

        const SectionLabel('3 · One automation for closing (all apps)'),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const _Step(n: 1, text: 'Copy the close link below.'),
            const _Step(n: 2, text: 'Automation → + → App → Choose, and tick ALL the apps you added above. Tick "Is Closed" only.'),
            const _Step(n: 3, text: 'Run Immediately → Next → New Blank Automation → "Get Contents of URL" → paste → Done.'),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: token == null ? null : () => copy(reportLink(token, 'close'), 'Close link'),
              child: const Text('Copy close link'),
            ),
          ]),
        ),

        const SectionLabel('4 · Test it'),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('This sends the same report your automations send. Your status card should update straight away. '
                'Then try it for real: open one of your apps and check your card.',
                style: text.bodyMedium),
            const SizedBox(height: 12),
            BusyButton(
              label: 'Send "${apps.isEmpty ? 'app' : apps.first.key} open"',
              onPressed: token == null || apps.isEmpty
                  ? null
                  : () async {
                      final r = await store.testReport('${apps.first.key} open');
                      if (context.mounted) showToast(context, r);
                    },
            ),
            const SizedBox(height: 8),
            BusyButton(
              label: 'Send "close"',
              outlined: true,
              onPressed: token == null
                  ? null
                  : () async {
                      final r = await store.testReport('close');
                      if (context.mounted) showToast(context, r);
                    },
            ),
          ]),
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
