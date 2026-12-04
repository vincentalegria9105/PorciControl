import 'package:flutter_test/flutter_test.dart';
import 'package:porci_control/main.dart';

void main() {
  testWidgets('PorciControl abre su panel principal', (tester) async {
    await tester.pumpWidget(const PorciControlApp());
    await tester.pumpAndSettle();
    expect(find.text('PorciControl'), findsOneWidget);
    expect(find.text('Resumen de la granja'), findsOneWidget);
  });
}
