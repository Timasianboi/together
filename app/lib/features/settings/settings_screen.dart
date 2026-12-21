import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons, CupertinoPageRoute;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../services/together_store.dart';
import '../../shared/widgets/ui.dart';
import '../activity/sharing.dart';
import '../activity/shortcuts_setup_screen.dart';
import 'apps_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final settings = store.settings;
    final me = store.myProfile;
    final partner = store.partnerProfile?.displayName ?? 'your partner';
    final since = store.couple?.togetherSince;

    Future<void> guard(Future<void> Function() f) async {
      try {
        await f();
      } catch (e) {
        if (context.mounted) showError(context, e);
      }
    }

    void push(Widget page) => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => page));

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 40), children: [
        const SectionLabel('Profile'),
        SoftCard(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            GestureDetector(
              onTap: () => guard(() async {
                final img = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, imageQuality: 85);
                if (img == null) return;
                await store.uploadAvatar(await img.readAsBytes());
              }),
              child: Stack(children: [
                Avatar(name: me?.displayName ?? '', url: me?.avatarUrl, size: 64),
                const Positioned(
                  right: 0,
                  bottom: 0,
                  child: CircleAvatar(radius: 11, backgroundColor: Palette.rose, child: Icon(CupertinoIcons.camera_fill, size: 12, color: Colors.white)),
                ),
              ]),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text(me?.displayName ?? '', style: Theme.of(context).textTheme.titleLarge)),
            IconButton(
              tooltip: 'Edit name',
              icon: const Icon(CupertinoIcons.pencil),
              onPressed: () async {
                final name = await _askText(context, 'Your name', me?.displayName ?? '');
                if (name != null && name.trim().isNotEmpty) await guard(() => store.updateDisplayName(name));
              },
            ),
          ]),
        ),

        const SectionLabel('Sharing'),
        _Group(children: [
          SwitchListTile.adaptive(
            title: const Text('Share my activity'),
            subtitle: Text(settings?.sharingEnabled == true ? '$partner can see the apps you open' : 'Paused · nothing is recorded'),
            value: settings?.sharingEnabled ?? false,
            onChanged: settings == null ? null : (v) => setSharingWithConsent(context, v),
          ),
          ListTile(
            leading: const Icon(CupertinoIcons.square_grid_2x2),
            title: const Text('Monitored apps'),
            trailing: Text('${settings?.apps.length ?? 0}'),
            onTap: () => push(const AppsScreen()),
          ),
          ListTile(
            leading: const Icon(CupertinoIcons.bolt),
            title: const Text('Shortcuts & widget setup'),
            trailing: const Icon(CupertinoIcons.chevron_right, size: 18),
            onTap: () => push(const ShortcutsSetupScreen()),
          ),
          // Local notifications need the native iOS app; Home Screen web apps can't show them yet.
          if (!kIsWeb) SwitchListTile.adaptive(
            title: Text('Notify me when $partner is active'),
            subtitle: const Text('While Together is open'),
            value: settings?.notifyPartnerActive ?? false,
            onChanged: settings == null ? null : (v) => guard(() => store.setNotifyPartnerActive(v)),
          ),
        ]),

        const SectionLabel('Relationship'),
        _Group(children: [
          ListTile(
            leading: const Icon(CupertinoIcons.heart),
            title: const Text('Together since'),
            trailing: Text(since == null ? 'Set date' : '${since.day}.${since.month}.${since.year}'),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: since ?? DateTime.now(),
                firstDate: DateTime(1950),
                lastDate: DateTime.now(),
              );
              if (d != null) await guard(() => store.setTogetherSince(d));
            },
          ),
          ListTile(
            leading: const Icon(CupertinoIcons.lock_rotation),
            title: Text('Help $partner reset password'),
            onTap: () => guard(() async {
              final code = await store.createPartnerResetCode();
              if (context.mounted) await _showResetCode(context, partner, code);
            }),
          ),
          ListTile(
            leading: const Icon(CupertinoIcons.person_badge_minus, color: Palette.rose),
            title: Text('Disconnect from $partner', style: const TextStyle(color: Palette.rose)),
            onTap: () async {
              if (await _confirm(context, 'Disconnect?', 'You\'ll both stop seeing each other\'s activity right away. You can pair again with a new code.')) {
                await guard(store.disconnectPartner);
              }
            },
          ),
        ]),

        const SectionLabel('Privacy'),
        _Group(children: [
          ListTile(
            leading: const Icon(CupertinoIcons.trash),
            title: const Text('Delete my activity history'),
            onTap: () async {
              if (await _confirm(context, 'Delete your history?', 'This permanently removes every app event you\'ve shared. It can\'t be undone.')) {
                await guard(() async {
                  await store.deleteMyHistory();
                  if (context.mounted) showToast(context, 'History deleted');
                });
              }
            },
          ),
          const ListTile(
            leading: Icon(CupertinoIcons.lock_shield),
            title: Text('What Together collects'),
            subtitle: Text('Only which of your chosen apps you open and close, and when. Never screenshots, messages, passwords or location.'),
          ),
        ]),

        const SectionLabel('Account'),
        _Group(children: [
          ListTile(leading: const Icon(CupertinoIcons.square_arrow_right), title: const Text('Sign out'), onTap: () => guard(store.signOut)),
        ]),
      ]),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SoftCard(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(children: ListTile.divideTiles(context: context, tiles: children).toList()),
      );
}

Future<bool> _confirm(BuildContext context, String title, String body) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Continue', style: TextStyle(color: Palette.rose))),
        ],
      ),
    ) ??
    false;

Future<String?> _askText(BuildContext context, String title, String initial) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, autofocus: true, maxLength: 40, textCapitalization: TextCapitalization.words),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Save')),
      ],
    ),
  ).whenComplete(c.dispose);
}

Future<void> _showResetCode(BuildContext context, String partner, String code) => showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Code for $partner'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          SelectableText(code,
              style: Theme.of(c).textTheme.headlineMedium?.copyWith(letterSpacing: 4, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Text('On $partner\'s phone: sign-in screen → "Forgot password?" → their email, this code and a new password. '
              'It works once, for 15 minutes. Only share it with $partner.'),
        ]),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: code));
              Navigator.pop(c);
            },
            child: const Text('Copy & close'),
          ),
        ],
      ),
    );
