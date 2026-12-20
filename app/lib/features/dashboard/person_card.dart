import 'package:material_ui/material_ui.dart';

import '../../core/presence.dart';
import '../../core/theme.dart';
import '../../shared/widgets/ui.dart';
import '../activity/models.dart';

/// One partner: photo, name, current app, presence and freshness.
class PersonCard extends StatelessWidget {
  const PersonCard({super.key, required this.profile, required this.status, required this.now, this.isMe = false});
  final Profile profile;
  final ActivityStatus? status;
  final DateTime now;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final s = status;
    final presence = s?.presenceAt(now) ?? Presence.paused;
    final last = s?.lastActiveAt;

    final headline = switch (presence) {
      Presence.active => 'Currently using ${s!.appName}',
      Presence.stale => 'Opened ${s!.appName} ${timeAgo(s.updatedAt, now)}',
      Presence.recent => 'Was on ${s!.appName} · ${timeAgo(last!, now)}',
      Presence.offline => last == null ? 'No activity yet' : 'Last active ${timeAgo(last, now)}',
      Presence.paused => 'Sharing paused',
    };

    return SoftCard(
      gradient: presence == Presence.active
          ? LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Palette.blush.withValues(alpha: 0.35), Palette.lavender.withValues(alpha: 0.30)],
            )
          : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Stack(clipBehavior: Clip.none, children: [
            Avatar(name: profile.displayName, url: profile.avatarUrl, size: 60),
            Positioned(right: -10, bottom: -10, child: StatusDot(presence: presence)),
          ]),
          const SizedBox(width: 18),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(profile.displayName, style: text.titleLarge, overflow: TextOverflow.ellipsis)),
                if (isMe) ...[
                  const SizedBox(width: 8),
                  Text('you', style: text.labelMedium?.copyWith(color: Palette.rose)),
                ],
              ]),
              const SizedBox(height: 4),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                child: Text(headline, key: ValueKey(headline), style: text.bodyLarge),
              ),
            ]),
          ),
          if (s?.appName != null && presence != Presence.paused)
            AppBadge(emoji: s!.appEmoji, color: s.appColor, dimmed: presence != Presence.active),
        ]),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Flexible(child: _Chip(label: presenceLabel(presence), color: presenceColor(presence))),
          const SizedBox(width: 8),
          if (s != null)
            Flexible(
              child: Text('Updated ${timeAgo(s.updatedAt, now)}',
                  style: text.bodySmall, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end),
            ),
        ]),
        if (presence == Presence.stale)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('No update for a while, so this may not be live anymore.',
                style: text.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
          ),
      ]),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(20)),
        child: Text(label, overflow: TextOverflow.ellipsis, style: TextStyle(
            color: Color.lerp(color, Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black, 0.3),
            fontWeight: FontWeight.w600, fontSize: 12)),
      );
}
