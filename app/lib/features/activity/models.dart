import '../../core/presence.dart';

DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String);

class Profile {
  const Profile({required this.id, required this.displayName, this.avatarUrl});
  final String id;
  final String displayName;
  final String? avatarUrl;

  factory Profile.fromRow(Map<String, dynamic> r) =>
      Profile(id: r['id'] as String, displayName: r['display_name'] as String? ?? '', avatarUrl: r['avatar_url'] as String?);
}

class ActivityStatus {
  const ActivityStatus({
    required this.userId,
    required this.state,
    required this.updatedAt,
    this.appKey,
    this.appName,
    this.appEmoji,
    this.appColor,
    this.lastActiveAt,
  });
  final String userId;
  final String state;
  final String? appKey, appName, appEmoji, appColor;
  final DateTime updatedAt;
  final DateTime? lastActiveAt;

  factory ActivityStatus.fromRow(Map<String, dynamic> r) => ActivityStatus(
        userId: r['user_id'] as String,
        state: r['state'] as String,
        appKey: r['app_key'] as String?,
        appName: r['app_name'] as String?,
        appEmoji: r['app_emoji'] as String?,
        appColor: r['app_color'] as String?,
        updatedAt: _date(r['updated_at'])!,
        lastActiveAt: _date(r['last_active_at']),
      );

  Presence presenceAt(DateTime now) =>
      presenceOf(state: state, updatedAt: updatedAt, lastActiveAt: lastActiveAt, now: now);
}

class Couple {
  const Couple({required this.id, required this.userA, required this.userB, this.togetherSince});
  final String id, userA, userB;
  final DateTime? togetherSince;

  String partnerOf(String me) => userA == me ? userB : userA;

  factory Couple.fromRow(Map<String, dynamic> r) => Couple(
        id: r['id'] as String,
        userA: r['user_a'] as String,
        userB: r['user_b'] as String,
        togetherSince: _date(r['together_since']),
      );
}

class MonitoredApp {
  const MonitoredApp({required this.key, required this.name, required this.emoji, required this.color});
  final String key, name, emoji, color;

  factory MonitoredApp.fromJson(Map<String, dynamic> j) =>
      MonitoredApp(key: j['key'] as String, name: j['name'] as String, emoji: j['emoji'] as String? ?? '📱', color: j['color'] as String? ?? '#B7A6EC');
  Map<String, dynamic> toJson() => {'key': key, 'name': name, 'emoji': emoji, 'color': color};

  /// Turns "My Game!" into "mygame" — the word typed into the Shortcut.
  static String keyFor(String name) => name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
}

/// Suggestions shown when adding apps. Detection itself is configured per user, in Shortcuts.
const appSuggestions = [
  MonitoredApp(key: 'tiktok', name: 'TikTok', emoji: '🎵', color: '#111111'),
  MonitoredApp(key: 'instagram', name: 'Instagram', emoji: '📸', color: '#E1306C'),
  MonitoredApp(key: 'youtube', name: 'YouTube', emoji: '▶️', color: '#FF0000'),
  MonitoredApp(key: 'snapchat', name: 'Snapchat', emoji: '👻', color: '#FFFC00'),
  MonitoredApp(key: 'whatsapp', name: 'WhatsApp', emoji: '💬', color: '#25D366'),
  MonitoredApp(key: 'safari', name: 'Safari', emoji: '🧭', color: '#0A84FF'),
  MonitoredApp(key: 'spotify', name: 'Spotify', emoji: '🎧', color: '#1DB954'),
  MonitoredApp(key: 'discord', name: 'Discord', emoji: '🎮', color: '#5865F2'),
  MonitoredApp(key: 'games', name: 'Games', emoji: '🕹️', color: '#AF52DE'),
  MonitoredApp(key: 'netflix', name: 'Netflix', emoji: '🍿', color: '#E50914'),
  MonitoredApp(key: 'x', name: 'X', emoji: '✖️', color: '#111111'),
  MonitoredApp(key: 'reddit', name: 'Reddit', emoji: '🤖', color: '#FF4500'),
  MonitoredApp(key: 'messages', name: 'Messages', emoji: '💭', color: '#34C759'),
  MonitoredApp(key: 'facetime', name: 'FaceTime', emoji: '📹', color: '#34C759'),
];

class UserSettings {
  const UserSettings({required this.sharingEnabled, required this.notifyPartnerActive, required this.apps, this.consentedAt});
  final bool sharingEnabled, notifyPartnerActive;
  final List<MonitoredApp> apps;
  final DateTime? consentedAt;

  factory UserSettings.fromRow(Map<String, dynamic> r) => UserSettings(
        sharingEnabled: r['sharing_enabled'] as bool,
        notifyPartnerActive: r['notify_partner_active'] as bool,
        apps: [for (final a in (r['apps'] as List)) MonitoredApp.fromJson(Map<String, dynamic>.from(a as Map))],
        consentedAt: _date(r['consented_at']),
      );
}

class ActivityEvent {
  const ActivityEvent({required this.id, required this.userId, required this.appName, required this.event, required this.createdAt, this.appEmoji});
  final int id;
  final String userId, appName, event;
  final String? appEmoji;
  final DateTime createdAt;

  factory ActivityEvent.fromRow(Map<String, dynamic> r) => ActivityEvent(
        id: r['id'] as int,
        userId: r['user_id'] as String,
        appName: r['app_name'] as String,
        appEmoji: r['app_emoji'] as String?,
        event: r['event'] as String,
        createdAt: _date(r['created_at'])!,
      );

  /// A settings_changes row: event is 'added' or 'removed' (an app on the shared list).
  factory ActivityEvent.fromChangeRow(Map<String, dynamic> r) => ActivityEvent(
        id: r['id'] as int,
        userId: r['user_id'] as String,
        appName: r['app_name'] as String,
        appEmoji: r['app_emoji'] as String?,
        event: r['change'] as String,
        createdAt: _date(r['created_at'])!,
      );

  bool get isListChange => event == 'added' || event == 'removed';

  String get label => switch (event) {
        'open' => 'Opened $appName',
        'close' => 'Closed $appName',
        'added' => 'Added $appName to shared apps',
        _ => 'Removed $appName from shared apps',
      };
}
