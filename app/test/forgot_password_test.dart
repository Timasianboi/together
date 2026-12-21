import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:together/features/auth/auth_screen.dart';

void main() {
  testWidgets('sign-in screen opens the forgot-password sheet and validates it', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AuthScreen()));
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'ana@x.com');
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    expect(find.text('Reset your password'), findsOneWidget);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.widgetWithText(TextFormField, 'ana@x.com')), findsOneWidget,
        reason: 'email carried over');

    await tester.tap(find.text('Set new password'));
    await tester.pump();
    expect(find.text('The code has 8 characters'), findsOneWidget);
    expect(find.text('At least 8 characters'), findsOneWidget);
  });

  testWidgets('forgot-password link is hidden while creating an account', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AuthScreen()));
    await tester.tap(find.text('New here? Create an account'));
    await tester.pumpAndSettle();
    expect(find.text('Forgot password?'), findsNothing);
  });
}
