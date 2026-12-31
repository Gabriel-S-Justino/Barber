import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:barbearia/demo/demo_app.dart';
import 'package:barbearia/ui/barber_logo.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  String logoAsset(WidgetTester tester) => (tester
          .widget<Image>(find.descendant(
              of: find.byType(BarberLogo), matching: find.byType(Image)))
          .image as AssetImage)
      .assetName;

  testWidgets('login toggle swaps theme and logo without clearing fields',
      (tester) async {
    await tester.pumpWidget(const DemoBarberApp());
    await tester.pumpAndSettle();
    expect(logoAsset(tester), 'assets/branding/logo-dark-transparent.png');
    await tester.enterText(
        find.byKey(const Key('login-email')), 'teste@example.com');
    await tester.enterText(find.byKey(const Key('login-password')), 'rascunho');
    await tester.tap(find.byTooltip('Ativar tema claro'));
    await tester.pumpAndSettle();
    expect(logoAsset(tester), 'assets/branding/logo-light-transparent.png');
    final field =
        tester.widget<TextFormField>(find.byKey(const Key('login-email')));
    expect(field.controller!.text, 'teste@example.com');
    expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('login-password')))
            .controller!
            .text,
        'rascunho');
    expect(Theme.of(tester.element(find.byType(BarberLogo))).brightness,
        Brightness.light);
    await tester.tap(find.byTooltip('Ativar tema escuro'));
    await tester.pumpAndSettle();
    expect(logoAsset(tester), 'assets/branding/logo-dark-transparent.png');
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved theme restores on app restart and updates the preference',
      (tester) async {
    SharedPreferences.setMockInitialValues(
        {DemoBarberApp.themePreferenceKey: false});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(DemoBarberApp(preferences: preferences));
    await tester.pumpAndSettle();
    expect(logoAsset(tester), 'assets/branding/logo-light-transparent.png');
    await tester.tap(find.byTooltip('Ativar tema escuro'));
    await tester.pumpAndSettle();
    expect(preferences.getBool(DemoBarberApp.themePreferenceKey), true);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(DemoBarberApp(preferences: preferences));
    await tester.pumpAndSettle();
    expect(logoAsset(tester), 'assets/branding/logo-dark-transparent.png');
  });

  testWidgets(
      'narrow dashboard preserves navigation and applies light theme to dialogs',
      (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const DemoBarberApp());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Preencher dados de teste'));
    await tester.tap(find.text('Preencher dados de teste'));
    await tester.ensureVisible(find.text('Entrar na demonstração'));
    await tester.tap(find.text('Entrar na demonstração'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Serviços'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ativar tema claro'));
    await tester.pumpAndSettle();
    expect(find.text('Cuidado em cada detalhe.'), findsOneWidget);
    expect(find.text('Corte de cabelo'), findsOneWidget);
    expect(Theme.of(tester.element(find.text('Corte de cabelo'))).brightness,
        Brightness.light);
    await tester.ensureVisible(find.text('Novo agendamento'));
    await tester.tap(find.text('Novo agendamento'));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.byType(Dialog))).brightness,
        Brightness.light);
    await tester.ensureVisible(find.textContaining('2. Data:'));
    await tester.tap(find.textContaining('2. Data:'));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.byType(DatePickerDialog))).brightness,
        Brightness.light);
    expect(tester.takeException(), isNull);
  });
}
