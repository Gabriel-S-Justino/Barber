import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:barbearia/ui/barber_logo.dart';

void main() {
  Widget host({bool reduceMotion = false}) => MaterialApp(
          home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: const Scaffold(body: Center(child: BarberLogo())),
      ));

  testWidgets('logo animates once, settles and replays on tap', (tester) async {
    await tester.pumpWidget(host());
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.binding.hasScheduledFrame, true);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, false);
    await tester.tap(find.byType(BarberLogo));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.binding.hasScheduledFrame, true);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets('reduced motion keeps mark static including after activation',
      (tester) async {
    await tester.pumpWidget(host(reduceMotion: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BarberLogo));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, false);
    expect(find.byType(Image), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('keyboard focus and Enter replay the mark', (tester) async {
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.binding.hasScheduledFrame, true);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
