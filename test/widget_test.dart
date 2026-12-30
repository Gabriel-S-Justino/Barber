import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:barbearia/main.dart';
import 'package:barbearia/ui/barber_logo.dart';

void main() {
  testWidgets(
    'mobile dashboard opens booking and navigation without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const BarberApp());
      await tester.ensureVisible(find.text('Preencher dados de teste'));
      await tester.tap(find.text('Preencher dados de teste'));
      await tester.ensureVisible(find.text('Entrar na demonstração'));
      await tester.tap(find.text('Entrar na demonstração'));
      await tester.pumpAndSettle();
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
      await tester.tap(find.byTooltip('Sair da demonstração'));
      await tester.pumpAndSettle();
      expect(find.text('Bem-vindo de volta'), findsOneWidget);
      expect(find.text('Rafael Costa'), findsNothing);
      expect(
          tester
              .widget<TextFormField>(find.byKey(const Key('login-password')))
              .controller!
              .text,
          isEmpty);
    },
  );

  testWidgets(
      'login validates fields, rejects other credentials and toggles visibility',
      (tester) async {
    await tester.pumpWidget(const BarberApp());
    final submit = find.text('Entrar na demonstração');
    Future<void> submitLogin() async {
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pumpAndSettle();
    }

    await submitLogin();
    expect(find.text('Informe seu e-mail.'), findsOneWidget);
    expect(find.text('Informe sua senha.'), findsOneWidget);
    await tester.enterText(
        find.byKey(const Key('login-email')), 'email-invalido');
    await tester.enterText(
        find.byKey(const Key('login-password')), 'incorrect');
    await submitLogin();
    expect(find.text('Informe um e-mail válido.'), findsOneWidget);
    await tester.enterText(
        find.byKey(const Key('login-email')), 'outro@example.com');
    await submitLogin();
    expect(
        find.text('Use os dados de teste indicados abaixo.'), findsOneWidget);
    expect(find.text('Sua agenda, organizada.'), findsNothing);
    expect(
        tester
            .widget<EditableText>(find.descendant(
                of: find.byKey(const Key('login-password')),
                matching: find.byType(EditableText)))
            .obscureText,
        true);
    await tester.tap(find.byTooltip('Mostrar senha'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<EditableText>(find.descendant(
                of: find.byKey(const Key('login-password')),
                matching: find.byType(EditableText)))
            .obscureText,
        false);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop login fits without layout exceptions', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const BarberApp());
    expect(find.byType(BarberLogo), findsOneWidget);
    expect(tester.getRect(find.byType(BarberLogo)).left,
        tester.getRect(find.byKey(const Key('login-email'))).left);
    expect(find.text('Bem-vindo de volta'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('employee login hides team, global filters and revenue',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const BarberApp());
    await tester.ensureVisible(find.text('Testar como funcionário'));
    await tester.tap(find.text('Testar como funcionário'));
    await tester.ensureVisible(find.text('Entrar na demonstração'));
    await tester.tap(find.text('Entrar na demonstração'));
    await tester.pumpAndSettle();
    expect(find.text('Funcionário • demonstração'), findsOneWidget);
    expect(find.text('Minha agenda • Rafael Costa'), findsOneWidget);
    expect(find.text('Equipe'), findsNothing);
    expect(find.text('Todos os profissionais'), findsNothing);
    expect(find.text('Receita agendada'), findsNothing);
    await tester.tap(find.text('Serviços'));
    await tester.pumpAndSettle();
    expect(find.text('Corte de cabelo'), findsOneWidget);
    await tester.tap(find.text('Agenda'));
    await tester.pumpAndSettle();
    expect(find.text('Minha agenda • Rafael Costa'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
