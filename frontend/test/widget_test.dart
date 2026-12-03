import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aegis/main.dart';

void main() {
  testWidgets('Aegis app boots cleanly to AuthScreen', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const AegisApp());
    // Allow async _bootstrap() and entrance animations to render without hanging on repeating aurora animation
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Aegis'), findsOneWidget);
    expect(find.text('Register via Email'), findsOneWidget);
  });
}
