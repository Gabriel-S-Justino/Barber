import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:barbearia/main.dart';

void main() {
  testWidgets(
    'mobile dashboard opens booking and navigation without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const BarberApp());
      expect(find.text('Sua agenda, organizada.'), findsOneWidget);
      await tester.tap(find.text('Novo agendamento'));
      await tester.pumpAndSettle();
      expect(find.text('Nome do cliente'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byIcon(Icons.close).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Equipe'));
      await tester.pumpAndSettle();
      expect(find.text('Rafael Costa'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
