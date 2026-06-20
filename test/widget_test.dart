import 'package:flutter_test/flutter_test.dart';
import 'package:familylink_tree/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const FamilyLinkApp());
    expect(find.byType(FamilyLinkApp), findsOneWidget);
  });
}
