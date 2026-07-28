import 'package:flutter_test/flutter_test.dart';
import 'package:apprentice_ai/app.dart';

void main() {
  testWidgets('App renders without crashing', (WidgetTester tester) async {
    await tester.pumpWidget(const ApprenticeApp());
    expect(find.text('Apprentice Ready'), findsOneWidget);
  });
}
