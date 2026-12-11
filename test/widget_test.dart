import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/main.dart';

void main() {
  testWidgets('starts in Japanese and switches page copy to Chinese', (
    tester,
  ) async {
    await tester.pumpWidget(const MelosApp());

    expect(find.text('ホーム'), findsWidgets);

    await tester.tap(find.text('マイページ').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('中文'));
    await tester.pumpAndSettle();

    expect(find.text('我的'), findsWidgets);
  });
}
