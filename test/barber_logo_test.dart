import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:barbearia/ui/barber_logo.dart';

void main() {
  Widget host({double width = 260}) =>
      MaterialApp(home: Scaffold(body: Center(child: BarberLogo(size: width))));

  testWidgets('classic scissors remain static after entry and touch',
      (tester) async {
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, false);
    await tester.tap(find.byType(BarberLogo));
    await tester.pump(const Duration(seconds: 2));
    expect(tester.binding.hasScheduledFrame, false);
    expect(
        find.descendant(
            of: find.byType(BarberLogo),
            matching: find.byType(GestureDetector)),
        findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('logo has an image description and no animation action',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(host());
    expect(
        tester.getSemantics(find.byType(BarberLogo)),
        matchesSemantics(
          label:
              'Logotipo de barbearia com tesoura, navalha, poste, pente e moldura ornamental',
          isImage: true,
        ));
    semantics.dispose();
    expect(tester.takeException(), isNull);
  });
  testWidgets('static mark keeps its aspect ratio at narrow widths',
      (tester) async {
    await tester.pumpWidget(host(width: 180));
    final size = tester.getSize(find.byType(BarberLogo));
    expect(size.width / size.height, closeTo(460 / 340, .001));
    expect(tester.takeException(), isNull);
  });
}
