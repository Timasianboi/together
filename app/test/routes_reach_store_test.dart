// Regression test: sheets and pushed screens live on MaterialApp's Navigator, so the store
// must be provided ABOVE MaterialApp. (When it wasn't, "Start sharing" showed a blank page.)
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Presence;
import 'package:together/app.dart';
import 'package:together/features/activity/models.dart';
import 'package:together/services/together_store.dart';

void main() {
  testWidgets('consent sheet and Shortcuts screen can read the store', (tester) async {
    final store = TogetherStore(
        SupabaseClient('http://localhost', 'test-key', authOptions: const AuthClientOptions(autoRefreshToken: false)),
        userId: 'me')
      ..coupleLoaded = true
      ..couple = const Couple(id: 'c', userA: 'me', userB: 'ana')
      ..settings = const UserSettings(sharingEnabled: false, notifyPartnerActive: false, apps: [])
      ..profiles['ana'] = const Profile(id: 'ana', displayName: 'Ana')
      ..profiles['me'] = const Profile(id: 'me', displayName: 'Tim');

    // Same shape as TogetherApp: StoreScope wraps MaterialApp.
    await tester.pumpWidget(StoreScope(store: store, child: const MaterialApp(home: RootRouter())));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start sharing'));
    await tester.pumpAndSettle();
    expect(find.text('Share your activity with Ana?'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shortcuts & widget setup'));
    await tester.pumpAndSettle();
    expect(find.text('Shortcuts & widget'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Let the History tab's (fake) network retries time out before the test ends.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 2));
  });
}
