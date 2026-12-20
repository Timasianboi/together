import 'package:material_ui/material_ui.dart';

import '../../core/presence.dart';
import '../../core/theme.dart';
import '../activity/models.dart';

/// "Tim removed Instagram from shared apps · 2 min ago": shown until the partner taps OK.
class AppChangesBanner extends StatelessWidget {
  const AppChangesBanner({super.key, required this.name, required this.changes, required this.now, required this.onDismiss});
  final String name;
  final List<ActivityEvent> changes; // newest first
  final DateTime now;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final shown = changes.take(4).toList();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
      decoration: BoxDecoration(
        color: Palette.amber.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Palette.amber.withValues(alpha: 0.5)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.info_outline_rounded, size: 20, color: Palette.amber),
          const SizedBox(width: 8),
          Expanded(child: Text('$name changed their shared apps', style: text.titleSmall)),
        ]),
        const SizedBox(height: 6),
        for (final c in shown)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              '${c.event == 'added' ? '＋' : '−'} ${c.event == 'added' ? 'Added' : 'Removed'} ${c.appEmoji ?? ''} ${c.appName} · ${timeAgo(c.createdAt, now)}',
              style: text.bodyMedium,
            ),
          ),
        if (changes.length > shown.length)
          Text('and ${changes.length - shown.length} more (see History)', style: text.bodySmall),
        Align(alignment: Alignment.centerRight, child: TextButton(onPressed: onDismiss, child: const Text('OK'))),
      ]),
    );
  }
}
