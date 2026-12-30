import 'package:flutter_test/flutter_test.dart';
import 'package:sudo_lift/main.dart';

void main() {
  testWidgets('Sudo Lift placeholder renders', (WidgetTester tester) async {
    await tester.pumpWidget(const SudoLiftApp());
    expect(find.text('Sudo Lift'), findsOneWidget);
  });
}
