import 'package:corso_driver/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('toggles availability', (tester) async {
    await tester.pumpWidget(const CorsoDriverApp());

    expect(find.text('Indisponible'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(find.text('Disponible'), findsOneWidget);
  });
}
