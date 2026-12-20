import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../services/together_store.dart';
import '../../shared/widgets/ui.dart';

/// Turns sharing on (after explicit consent) or pauses it immediately.
Future<void> setSharingWithConsent(BuildContext context, bool enable) async {
  final store = StoreScope.read(context);
  if (enable) {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _ConsentSheet(),
    );
    if (ok != true) return;
  }
  try {
    await store.setSharing(enable);
    if (context.mounted) showToast(context, enable ? 'Sharing is on ♡' : 'Sharing paused — nothing is being recorded');
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

class _ConsentSheet extends StatelessWidget {
  const _ConsentSheet();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final partner = StoreScope.read(context).partnerProfile?.displayName ?? 'your partner';
    Widget row(IconData icon, Color color, String s) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 12),
            Expanded(child: Text(s, style: text.bodyMedium?.copyWith(height: 1.35))),
          ]),
        );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Share your activity with $partner?', style: text.headlineSmall),
          const SizedBox(height: 16),
          row(Icons.check_circle_rounded, Palette.live, 'Which of the apps you choose you open and close, and when.'),
          row(Icons.check_circle_rounded, Palette.live, 'Only apps you add yourself, through Shortcuts automations you create on your own phone.'),
          row(Icons.block_rounded, Palette.rose, 'Never screenshots, messages, what you watch or type, passwords or location.'),
          row(Icons.pause_circle_rounded, Palette.lavender, 'Pause any time. While paused nothing is recorded, and $partner sees "Sharing paused".'),
          row(Icons.delete_outline_rounded, Palette.lavender, 'You can delete your history whenever you like.'),
          const SizedBox(height: 20),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('I agree, start sharing')),
          const SizedBox(height: 8),
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not now')),
        ]),
      ),
    );
  }
}
