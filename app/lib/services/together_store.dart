import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Presence;

import '../core/presence.dart';
import '../features/activity/models.dart';
import '../features/widgets/widget_sync.dart';
import 'notifier.dart';

/// The signed-in user's live view of the couple, kept current with Supabase Realtime.
/// All writes go through RLS-checked tables or SECURITY DEFINER RPCs (see supabase/migrations).
class TogetherStore extends ChangeNotifier {
  TogetherStore(this._db, {String? userId}) : me = userId ?? _db.auth.currentUser!.id;

  final SupabaseClient _db;
  final String me;

  Couple? couple;
  bool coupleLoaded = false;
  UserSettings? settings;
  String? deviceToken;
  String? connectionError;
  final profiles = <String, Profile>{};
  final statuses = <String, ActivityStatus>{};

  /// Partner's recent app-list changes (added/removed), newest first, as ActivityEvents.
  List<ActivityEvent> partnerAppChanges = const [];
  int _seenChangeId = 0;
  List<ActivityEvent> get unseenAppChanges => [for (final c in partnerAppChanges) if (c.id > _seenChangeId) c];

  /// Re-evaluated every 30 s so "active" turns into "outdated" without new data arriving.
  DateTime now = DateTime.now();

  final _subs = <StreamSubscription<dynamic>>[];
  StreamSubscription<dynamic>? _profilesSub, _statusSub, _changesSub;
  Timer? _ticker;
  Presence? _lastPartnerPresence;

  String? get partnerId => couple?.partnerOf(me);
  Profile? get myProfile => profiles[me];
  Profile? get partnerProfile => partnerId == null ? null : profiles[partnerId];
  ActivityStatus? get myStatus => statuses[me];
  ActivityStatus? get partnerStatus => partnerId == null ? null : statuses[partnerId];

  void start() {
    _subscribe();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      now = DateTime.now();
      notifyListeners();
    });
    _loadToken();
  }

  void _subscribe() {
    _subs.add(_db.from('couples').stream(primaryKey: ['id']).listen((rows) {
      final next = rows.isEmpty ? null : Couple.fromRow(rows.first);
      final partnerChanged = next?.partnerOf(me) != couple?.partnerOf(me);
      couple = next;
      coupleLoaded = true;
      if (partnerChanged) {
        statuses.removeWhere((id, _) => id != me);
        profiles.removeWhere((id, _) => id != me);
        _lastPartnerPresence = null;
        _watchPeople(); // RLS now exposes (or hides) the partner's rows
      }
      _changed();
    }, onError: _onError));

    _subs.add(_db.from('user_settings').stream(primaryKey: ['user_id']).eq('user_id', me).listen((rows) {
      if (rows.isNotEmpty) settings = UserSettings.fromRow(rows.first);
      _changed();
    }, onError: _onError));

    _watchPeople();
  }

  void _watchPeople() {
    _profilesSub?.cancel();
    _statusSub?.cancel();
    _changesSub?.cancel();
    final partner = partnerId;
    partnerAppChanges = const [];
    if (partner != null) {
      _changesSub = _db.from('settings_changes').stream(primaryKey: ['id']).eq('user_id', partner)
          .order('created_at').limit(20).listen((rows) {
        partnerAppChanges = [for (final r in rows) ActivityEvent.fromChangeRow(r)];
        _changed();
      }, onError: _onError);
    }
    _profilesSub = _db.from('profiles').stream(primaryKey: ['id']).listen((rows) {
      for (final r in rows) {
        final p = Profile.fromRow(r);
        profiles[p.id] = p;
      }
      _changed();
    }, onError: _onError);
    _statusSub = _db.from('activity_status').stream(primaryKey: ['user_id']).listen((rows) {
      for (final r in rows) {
        final s = ActivityStatus.fromRow(r);
        statuses[s.userId] = s;
      }
      _maybeNotifyPartnerActive();
      _changed();
    }, onError: _onError);
  }

  void _onError(Object e) {
    connectionError = 'Live updates paused — reconnecting…';
    debugPrint('Realtime error: $e');
    notifyListeners();
  }

  void _changed() {
    now = DateTime.now();
    connectionError = null;
    notifyListeners();
    WidgetSync.push(
      me: myProfile,
      myStatus: myStatus,
      partner: partnerProfile,
      partnerStatus: partnerStatus,
      togetherSince: couple?.togetherSince,
    );
  }

  void _maybeNotifyPartnerActive() {
    final s = partnerStatus;
    if (s == null) return;
    final p = s.presenceAt(DateTime.now());
    final wasActive = _lastPartnerPresence == null || _lastPartnerPresence == Presence.active;
    if (!wasActive && p == Presence.active && (settings?.notifyPartnerActive ?? false)) {
      Notifier.show('${partnerProfile?.displayName ?? 'Your partner'} is active ♡', 'Currently using ${s.appName}');
    }
    _lastPartnerPresence = p;
  }

  /// Called when the app returns to the foreground. iOS suspends Home Screen web apps and
  /// drops their websocket, so re-subscribe (each stream refetches current rows first).
  void resume() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _subscribe();
    now = DateTime.now();
    notifyListeners();
  }

  // ───────── pairing ─────────

  Future<String> createInvite() async => await _db.rpc('create_invite') as String;

  /// Returns the inviter's name, or null when the code is unknown/expired.
  Future<String?> lookupInvite(String code) async {
    final rows = await _db.rpc('lookup_invite', params: {'p_code': code}) as List;
    return rows.isEmpty ? null : (rows.first as Map)['inviter_name'] as String;
  }

  Future<void> respondInvite(String code, {required bool accept}) =>
      _db.rpc('respond_invite', params: {'p_code': code, 'p_accept': accept});

  Future<void> disconnectPartner() => _db.rpc('disconnect_partner');

  Future<void> setTogetherSince(DateTime d) =>
      _db.from('couples').update({'together_since': d.toIso8601String().substring(0, 10)}).eq('id', couple!.id);

  // ───────── sharing & privacy ─────────

  Future<void> setSharing(bool enabled) => _db.rpc('set_sharing', params: {'p_enabled': enabled});

  Future<void> setNotifyPartnerActive(bool on) async {
    if (on) await Notifier.requestPermission();
    await _db.from('user_settings').update({'notify_partner_active': on}).eq('user_id', me);
  }

  Future<void> saveApps(List<MonitoredApp> apps) =>
      _db.from('user_settings').update({'apps': [for (final a in apps) a.toJson()]}).eq('user_id', me);

  String get _tokenKey => 'device_token_$me';
  String get _seenChangesKey => 'seen_app_changes_$me';

  /// Hides the "partner changed their apps" banner until the next change.
  Future<void> markAppChangesSeen() async {
    if (partnerAppChanges.isEmpty) return;
    _seenChangeId = partnerAppChanges.map((c) => c.id).reduce((a, b) => a > b ? a : b);
    notifyListeners();
    await (await SharedPreferences.getInstance()).setInt(_seenChangesKey, _seenChangeId);
  }

  Future<void> _loadToken() async {
    final prefs = await SharedPreferences.getInstance();
    deviceToken = prefs.getString(_tokenKey);
    _seenChangeId = prefs.getInt(_seenChangesKey) ?? 0;
    await WidgetSync.saveCredentials(deviceToken);
    notifyListeners();
  }

  /// Creates a new device token for Shortcuts + widget. The old one stops working immediately.
  Future<String> rotateDeviceToken() async {
    final token = await _db.rpc('rotate_ingest_token') as String;
    await (await SharedPreferences.getInstance()).setString(_tokenKey, token);
    deviceToken = token;
    await WidgetSync.saveCredentials(token);
    notifyListeners();
    return token;
  }

  /// Sends a report exactly like the Shortcut does — used by the "Test" button.
  Future<String> testReport(String report) async =>
      await _db.rpc('report_activity', params: {'p_token': deviceToken, 'p_report': report}) as String;

  Future<List<ActivityEvent>> history({String? userId, int limit = 200}) async {
    var q = _db.from('activity_events').select();
    if (userId != null) q = q.eq('user_id', userId);
    var c = _db.from('settings_changes').select();
    if (userId != null) c = c.eq('user_id', userId);
    final results = await Future.wait([q.order('created_at', ascending: false).limit(limit), c.order('created_at', ascending: false).limit(50)]);
    return [for (final r in results[0]) ActivityEvent.fromRow(r), for (final r in results[1]) ActivityEvent.fromChangeRow(r)]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  Future<void> deleteMyHistory() => _db.from('activity_events').delete().eq('user_id', me);

  // ───────── profile ─────────

  Future<void> updateDisplayName(String name) =>
      _db.from('profiles').update({'display_name': name.trim()}).eq('id', me);

  Future<void> uploadAvatar(Uint8List bytes) async {
    final path = '$me/avatar.jpg';
    await _db.storage.from('avatars').uploadBinary(path, bytes,
        fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'));
    final url = '${_db.storage.from('avatars').getPublicUrl(path)}?v=${DateTime.now().millisecondsSinceEpoch}';
    await _db.from('profiles').update({'avatar_url': url}).eq('id', me);
  }

  Future<void> signOut() => _db.auth.signOut();

  /// One-time code (15 min) that lets my partner set a new password from the sign-in screen.
  Future<String> createPartnerResetCode() async => await _db.rpc('create_partner_reset_code') as String;

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _profilesSub?.cancel();
    _statusSub?.cancel();
    _changesSub?.cancel();
    _ticker?.cancel();
    super.dispose();
  }
}

/// Makes the store available below the signed-in part of the tree.
/// Sits above MaterialApp (so sheets, dialogs and pushed screens can reach it);
/// [store] is null while signed out.
class StoreScope extends InheritedNotifier<TogetherStore> {
  const StoreScope({super.key, required TogetherStore? store, required super.child}) : super(notifier: store);

  static TogetherStore? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()?.notifier;

  static TogetherStore of(BuildContext context) => maybeOf(context)!;

  /// For callbacks (no rebuild subscription).
  static TogetherStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
