import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Presence;
import 'package:together/app.dart';
import 'package:together/features/activity/models.dart';
import 'package:together/services/together_store.dart';

void main() {
  testWidgets('partner app-list changes show a banner until dismissed', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime.now();
    final store = TogetherStore(
        SupabaseClient('http://localhost', 'test-key', authOptions: const AuthClientOptions(autoRefreshToken: false)),
        userId: 'me')
      ..coupleLoaded = true
      ..couple = const Couple(id: 'c', userA: 'me', userB: 'ana')
      ..settings = UserSettings(sharingEnabled: true, notifyPartnerActive: false, apps: const [], consentedAt: now)
      ..profiles['ana'] = const Profile(id: 'ana', displayName: 'Ana')
      ..profiles['me'] = const Profile(id: 'me', displayName: 'Tim')
      ..partnerAppChanges = [
        ActivityEvent.fromChangeRow({'id': 2, 'user_id': 'ana', 'app_name': 'Instagram', 'app_emoji': '📸', 'change': 'removed', 'created_at': now.toIso8601String()}),
        ActivityEvent.fromChangeRow({'id': 1, 'user_id': 'ana', 'app_name': 'BeReal', 'change': 'added', 'created_at': now.toIso8601String()}),
      ];

    await tester.pumpWidget(StoreScope(store: store, child: const MaterialApp(home: RootRouter())));
    await tester.pumpAndSettle();
    expect(find.text('Ana changed their shared apps'), findsOneWidget);
    expect(find.textContaining('Removed 📸 Instagram'), findsOneWidget);
    expect(find.textContaining('Added  BeReal'), findsOneWidget);

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Ana changed their shared apps'), findsNothing);
    expect((await SharedPreferences.getInstance()).getInt('seen_app_changes_me'), 2);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 2));
  });

  test('History labels', () {
    ActivityEvent e(String ev) => ActivityEvent(id: 1, userId: 'a', appName: 'TikTok', event: ev, createdAt: DateTime(2026));
    expect([for (final x in ['open', 'close', 'added', 'removed']) e(x).label],
        ['Opened TikTok', 'Closed TikTok', 'Added TikTok to shared apps', 'Removed TikTok from shared apps']);
    expect(e('added').isListChange, isTrue);
    expect(e('open').isListChange, isFalse);
  });
}
