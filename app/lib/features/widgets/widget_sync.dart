import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../../core/config.dart';
import '../activity/models.dart';

/// Shares data with the native WidgetKit extension through the App Group.
/// The widget renders `snapshot` immediately and, on each timeline refresh, fetches a fresh
/// one from Supabase's `widget_snapshot` RPC with the device token (it has no session).
abstract final class WidgetSync {
  static bool get _supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static Future<void> init() async {
    if (_supported) await HomeWidget.setAppGroupId(Config.appGroupId);
  }

  static Future<void> saveCredentials(String? token) async {
    if (!_supported) return;
    await HomeWidget.saveWidgetData<String>('device_token', token);
    await HomeWidget.saveWidgetData<String>('supabase_url', Config.supabaseUrl);
    await HomeWidget.saveWidgetData<String>('supabase_anon_key', Config.supabaseAnonKey);
  }

  static Future<void> push({
    required Profile? me,
    required ActivityStatus? myStatus,
    required Profile? partner,
    required ActivityStatus? partnerStatus,
    required DateTime? togetherSince,
  }) async {
    if (!_supported) return;
    Map<String, dynamic>? person(Profile? p, ActivityStatus? s) => p == null
        ? null
        : {
            'id': p.id,
            'name': p.displayName,
            'avatar_url': p.avatarUrl,
            'state': s?.state ?? 'paused',
            'app_name': s?.appName,
            'app_emoji': s?.appEmoji,
            'app_color': s?.appColor,
            'updated_at': s?.updatedAt.toIso8601String(),
            'last_active_at': s?.lastActiveAt?.toIso8601String(),
          };
    final snapshot = {
      'now': DateTime.now().toUtc().toIso8601String(),
      'together_since': togetherSince?.toIso8601String().substring(0, 10),
      'me': person(me, myStatus),
      'partner': person(partner, partnerStatus),
    };
    try {
      await HomeWidget.saveWidgetData<String>('snapshot', jsonEncode(snapshot));
      await HomeWidget.updateWidget(iOSName: Config.iOSWidgetKind);
    } catch (e) {
      debugPrint('Widget sync failed: $e'); // widget extension not installed yet — harmless
    }
  }
}
