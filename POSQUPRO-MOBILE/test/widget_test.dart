import 'package:flutter_test/flutter_test.dart';
import 'package:posqupro_mobile/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const PosquproApp());
    await tester.pump();

    // Splash memakai progress indicator yang beranimasi terus, jadi jangan
    // memakai pumpAndSettle; cukup pastikan layar awal berhasil dirender.
    expect(find.text('POSQUPRO'), findsOneWidget);
  });
}
