import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/theme.dart';
import '../../services/together_store.dart';
import '../../shared/widgets/ui.dart';

/// Guides the user through the iOS Shortcuts setup, with every value one tap to copy.
///
/// Why Shortcuts: iOS gives no app (including Together) access to which app is in the
/// foreground. Personal Automations ("When TikTok is opened/closed") are the only
/// user-controlled, live signal, and the user creates them on their own phone.
class ShortcutsSetupScreen extends StatelessWidget {
  const ShortcutsSetupScreen({super.key});

  static const helperName = 'Together Report';

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final text = Theme.of(context).textTheme;
    final token = store.deviceToken;
    final apps = store.settings?.apps ?? const [];
    final endpoint = '${Config.supabaseUrl}/rest/v1/rpc/report_activity';

    return Scaffold(
      appBar: AppBar(title: const Text('Shortcuts & widget')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 40), children: [
        Text('Your iPhone tells Together when you open or close the apps you pick. You set this up once, '
            'in Apple\'s Shortcuts app, and can delete it any time.',
            style: text.bodyLarge?.copyWith(height: 1.4)),

        const SectionLabel('1 · Device key'),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              token == null
                  ? 'Create a private key for this iPhone. Treat it like a password: anyone who has it can update your status and see your couple\'s status.'
                  : 'This key is used by your shortcut and your widget. Making a new one turns the old one off.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: 12),
            if (token != null) _CopyRow(label: 'Device key', value: token, obscure: true),
            const SizedBox(height: 8),
            BusyButton(
              label: token == null ? 'Create device key' : 'Make a new key',
              outlined: token != null,
              onPressed: () async {
                if (token != null && !await _confirm(context, 'Make a new key?', 'Your shortcut and widget stop working until you paste the new key into the shortcut and copy the widget script again.')) {
                  return;
                }
                await store.rotateDeviceToken();
              },
            ),
          ]),
        ),

        const SectionLabel('2 · Create the helper shortcut (once)'),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const _Step(n: 1, text: 'Open Shortcuts → Shortcuts tab → tap +.'),
            const _Step(n: 2, text: 'Name it exactly:'),
            const _CopyRow(label: 'Name', value: helperName),
            const _Step(n: 3, text: 'Add the action "Get Contents of URL" and paste this URL:'),
            _CopyRow(label: 'URL', value: endpoint),
            const _Step(n: 4, text: 'Tap the arrow to show more: set Method to POST.'),
            const _Step(n: 5, text: 'Headers → Add new header. Key: apikey, value:'),
            const _CopyRow(label: 'apikey', value: Config.supabaseAnonKey, obscure: true),
            const _Step(n: 6, text: 'Request Body → JSON. Add a Text field named p_token with your device key:'),
            _CopyRow(label: 'p_token', value: token ?? 'Create a device key first ↑', obscure: token != null),
            const _Step(n: 7, text: 'Add another Text field named p_report. For its value, tap and choose the "Shortcut Input" variable.'),
            const _Step(n: 8, text: 'Tap Done.'),
          ]),
        ),

        const SectionLabel('3 · Add automations for each app'),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const _Step(n: 1, text: 'Shortcuts → Automation tab → + → App.'),
            const _Step(n: 2, text: 'Choose the app, tick "Is Opened" only, select "Run Immediately" and turn off "Notify When Run".'),
            const _Step(n: 3, text: 'Next → New Blank Automation → add "Run Shortcut" → choose Together Report.'),
            const _Step(n: 4, text: 'Tap the arrow on the action → Input → type the "open" text below.'),
            const _Step(n: 5, text: 'Make a second automation with "Is Closed" and the "close" text.'),
            const SizedBox(height: 8),
            if (apps.isEmpty) Text('Add apps in Settings → Monitored apps first.', style: text.bodyMedium),
            for (final a in apps)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  AppBadge(emoji: a.emoji, color: a.color, size: 34),
                  const SizedBox(width: 12),
                  Expanded(child: Text(a.name, style: text.titleSmall)),
                  _CopyChip('${a.key} open'),
                  const SizedBox(width: 6),
                  _CopyChip('${a.key} close'),
                ]),
              ),
          ]),
        ),

        const SectionLabel('4 · Test it'),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('This sends the same request your shortcut sends. Your status card should update straight away.',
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
            if (token == null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Create a device key in step 1 first.', style: text.bodySmall),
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

class _CopyRow extends StatelessWidget {
  const _CopyRow({required this.label, required this.value, this.obscure = false});
  final String label, value;
  final bool obscure;

  @override
  Widget build(BuildContext context) {
    final shown = obscure && value.length > 12 ? '${value.substring(0, 6)}••••••${value.substring(value.length - 4)}' : value;
    return Container(
      margin: const EdgeInsets.only(left: 32, top: 2, bottom: 8),
      padding: const EdgeInsets.only(left: 14),
      decoration: BoxDecoration(color: Palette.lavender.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Expanded(child: Text(shown, style: const TextStyle(fontFamily: 'Menlo', fontSize: 13), overflow: TextOverflow.ellipsis)),
        IconButton(
          tooltip: 'Copy $label',
          icon: const Icon(Icons.copy_rounded, size: 18),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: value));
            showToast(context, '$label copied');
          },
        ),
      ]),
    );
  }
}

class _CopyChip extends StatelessWidget {
  const _CopyChip(this.value);
  final String value;

  @override
  Widget build(BuildContext context) => ActionChip(
        label: Text(value, style: const TextStyle(fontSize: 12)),
        tooltip: 'Copy "$value"',
        onPressed: () {
          Clipboard.setData(ClipboardData(text: value));
          showToast(context, '"$value" copied');
        },
      );
}
