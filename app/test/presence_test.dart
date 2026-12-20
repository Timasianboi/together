import 'package:flutter_test/flutter_test.dart';
import 'package:together/core/presence.dart';

void main() {
  final now = DateTime.utc(2026, 12, 20, 12);

  test('active within live window is active, beyond is stale', () {
    expect(presenceOf(state: 'active', updatedAt: now.subtract(const Duration(minutes: 29)), now: now), Presence.active);
    expect(presenceOf(state: 'active', updatedAt: now.subtract(const Duration(minutes: 31)), now: now), Presence.stale);
  });

  test('idle is recent right after closing, then offline', () {
    final t = now.subtract(const Duration(minutes: 2));
    expect(presenceOf(state: 'idle', updatedAt: t, lastActiveAt: t, now: now), Presence.recent);
    final old = now.subtract(const Duration(hours: 2));
    expect(presenceOf(state: 'idle', updatedAt: old, lastActiveAt: old, now: now), Presence.offline);
    expect(presenceOf(state: 'idle', updatedAt: now, now: now), Presence.offline, reason: 'never active');
  });

  test('paused wins over everything', () {
    expect(presenceOf(state: 'paused', updatedAt: now, lastActiveAt: now, now: now), Presence.paused);
  });

  test('timeAgo', () {
    expect(timeAgo(now.subtract(const Duration(seconds: 10)), now), 'just now');
    expect(timeAgo(now.subtract(const Duration(minutes: 4)), now), '4m ago');
    expect(timeAgo(now.subtract(const Duration(hours: 3)), now), '3h ago');
    expect(timeAgo(now.subtract(const Duration(days: 2)), now), '2d ago');
  });

  test('days together and anniversary countdown', () {
    expect(daysTogether(DateTime(2026, 12, 20), now), 1);
    expect(daysTogether(DateTime(2025, 12, 20), now), 366);
    expect(daysUntilAnniversary(DateTime(2024, 12, 20), now), 0);
    expect(daysUntilAnniversary(DateTime(2024, 12, 25), now), 5);
    expect(daysUntilAnniversary(DateTime(2024, 12, 19), now), 364);
    expect(daysUntilAnniversary(DateTime(2024, 2, 29), DateTime(2027, 2, 27)), 1, reason: 'leap day → Feb 28');
  });
}
