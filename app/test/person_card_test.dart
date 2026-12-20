import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:together/dev/preview.dart';
import 'package:together/features/activity/models.dart';
import 'package:together/features/dashboard/person_card.dart';

void main() {
  testWidgets('person card renders every presence state honestly on a small phone', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 2400 * 3); // iPhone SE width
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          for (final (name, status) in samples)
            PersonCard(profile: Profile(id: name, displayName: name), status: status, now: now),
        ]),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Currently using TikTok'), findsOneWidget);
    expect(find.textContaining('Was on Spotify'), findsOneWidget);
    expect(find.text('Opened YouTube 2h ago'), findsOneWidget);
    expect(find.text('Outdated'), findsOneWidget);
    expect(find.text('Last active 5h ago'), findsOneWidget);
    expect(find.text('Sharing paused'), findsNWidgets(2)); // headline + chip
    expect(tester.takeException(), isNull, reason: 'no layout overflow');
  });
}
