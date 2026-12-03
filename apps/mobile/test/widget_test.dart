import 'package:flutter_test/flutter_test.dart';
import 'package:icard/main.dart';

void main() {
  testWidgets('Shows the card screen with a missing configuration message', (tester) async {
    await tester.pumpWidget(const ICardApp());
    await tester.pumpAndSettle();
    expect(find.text('Thẻ của tôi'), findsOneWidget);
    expect(find.text('Chưa cấu hình Supabase cho bản này.'), findsOneWidget);
  });
}
