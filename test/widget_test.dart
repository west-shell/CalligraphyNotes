import 'package:flutter_test/flutter_test.dart';

import 'package:calligraphy_notes/main.dart';

void main() {
  testWidgets('首页展示今日一帖与自由练习', (WidgetTester tester) async {
    await tester.pumpWidget(const CalligraphyApp());
    await tester.pumpAndSettle();
    expect(find.text('今日一帖'), findsOneWidget);
    expect(find.text('自由练习'), findsOneWidget);
  });
}
