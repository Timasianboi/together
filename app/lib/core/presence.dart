/// Pure presence logic: turns a stored status row into what we may honestly show.
/// Shortcuts only report app open/close events, so anything old is labelled as outdated
/// instead of being presented as live. The Swift widget mirrors these thresholds.
library;

enum Presence { active, stale, recent, offline, paused }

/// An "active" status older than this is no longer trusted as live
/// (e.g. the phone was locked and iOS never fired the "closed" automation).
const liveWindow = Duration(minutes: 30);

/// After closing an app, the person counts as "recently active" for this long.
const recentWindow = Duration(minutes: 5);

Presence presenceOf({required String state, required DateTime updatedAt, DateTime? lastActiveAt, required DateTime now}) {
  if (state == 'paused') return Presence.paused;
  final age = now.difference(updatedAt);
  if (state == 'active') return age <= liveWindow ? Presence.active : Presence.stale;
  if (lastActiveAt != null && now.difference(lastActiveAt) <= recentWindow) return Presence.recent;
  return Presence.offline;
}

/// "just now", "4m ago", "3h ago", "2d ago".
String timeAgo(DateTime t, DateTime now) {
  final d = now.difference(t);
  if (d.inSeconds < 60) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 24) return '${d.inHours}h ago';
  return '${d.inDays}d ago';
}

/// Days since [since], counting the first day as day 1.
int daysTogether(DateTime since, DateTime today) =>
    DateTime.utc(today.year, today.month, today.day).difference(DateTime.utc(since.year, since.month, since.day)).inDays + 1;

/// Days until the next anniversary of [since] (0 on the day itself). Feb 29 falls back to Feb 28.
int daysUntilAnniversary(DateTime since, DateTime today) {
  final t = DateTime.utc(today.year, today.month, today.day);
  DateTime onYear(int y) {
    final lastDay = DateTime.utc(y, since.month + 1, 0).day;
    return DateTime.utc(y, since.month, since.day > lastDay ? lastDay : since.day);
  }

  var next = onYear(t.year);
  if (next.isBefore(t)) next = onYear(t.year + 1);
  return next.difference(t).inDays;
}
