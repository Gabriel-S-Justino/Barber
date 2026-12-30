import 'package:flutter/material.dart';
import '../../domain/access.dart';
import '../../ui/barber_logo.dart';
import '../../ui/brand_theme.dart';
import '../../ui/theme_toggle.dart';

/// Public demo credentials only; this screen is not authentication.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.onDemoLogin});
  final ValueChanged<AppUser> onDemoLogin;
  static const demoEmail = 'demo@barbearia.app';
  static const demoPassword = 'demo1234';
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final formKey = GlobalKey<FormState>();
  final email = TextEditingController();
  final password = TextEditingController();
  bool obscure = true;
  String? error;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  void submit() {
    setState(() => error = null);
    if (!formKey.currentState!.validate()) return;
    final user = DemoAuth.signIn(email.text, password.text);
    if (user == null) {
      setState(() => error = 'Use os dados de teste indicados abaixo.');
      return;
    }
    password.clear();
    widget.onDemoLogin(user);
  }

  void fillDemo(String account) {
    email.text = account;
    password.text = LoginScreen.demoPassword;
    setState(() => error = null);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          automaticallyImplyLeading: false,
          actions: [ThemeToggleButton(), SizedBox(width: 16)]),
      body: SafeArea(
        child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints:
                        BoxConstraints(minHeight: constraints.maxHeight),
                    child: Center(
                        child: Padding(
                            padding: EdgeInsets.symmetric(
                                horizontal: 16, vertical: 32),
                            child: form(context))),
                  ),
                )),
      ));

  Widget form(BuildContext context) => ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 460),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                padding: EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: context.brandColors.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: context.brandColors.line),
                  boxShadow: [
                    BoxShadow(
                        color: Color(0x26000000),
                        blurRadius: 32,
                        offset: Offset(0, 12))
                  ],
                ),
                child: Form(
                    key: formKey,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Align(
                              alignment: Alignment.centerLeft,
                              child: BarberLogo(size: 400)),
                          SizedBox(height: 28),
                          Text('ÁREA DA EQUIPE',
                              style: TextStyle(
                                  color: context.brandColors.gold,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 2.4)),
                          SizedBox(height: 12),
                          Text('Bem-vindo de volta',
                              style: TextStyle(
                                  fontSize: 29,
                                  fontWeight: FontWeight.w700,
                                  color: context.brandColors.text,
                                  letterSpacing: -0.8,
                                  height: 1.2)),
                          SizedBox(height: 10),
                          Text('Sua próxima jornada começa aqui.',
                              style: TextStyle(
                                  color: context.brandColors.textMuted,
                                  fontSize: 14,
                                  height: 1.6)),
                          SizedBox(height: 28),
                          TextFormField(
                              key: Key('login-email'),
                              controller: email,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              enableSuggestions: false,
                              decoration: InputDecoration(
                                  labelText: 'E-mail',
                                  prefixIcon:
                                      Icon(Icons.mail_outline, size: 20)),
                              validator: (value) {
                                final text = value?.trim() ?? '';
                                if (text.isEmpty) return 'Informe seu e-mail.';
                                if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                    .hasMatch(text)) {
                                  return 'Informe um e-mail válido.';
                                }
                                return null;
                              }),
                          SizedBox(height: 20),
                          TextFormField(
                              key: Key('login-password'),
                              controller: password,
                              obscureText: obscure,
                              autocorrect: false,
                              enableSuggestions: false,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => submit(),
                              decoration: InputDecoration(
                                  labelText: 'Senha',
                                  prefixIcon:
                                      Icon(Icons.lock_outline, size: 20),
                                  suffixIcon: IconButton(
                                      tooltip: obscure
                                          ? 'Mostrar senha'
                                          : 'Ocultar senha',
                                      onPressed: () =>
                                          setState(() => obscure = !obscure),
                                      icon: Icon(
                                          obscure
                                              ? Icons.visibility_outlined
                                              : Icons.visibility_off_outlined,
                                          size: 20))),
                              validator: (value) =>
                                  value == null || value.isEmpty
                                      ? 'Informe sua senha.'
                                      : null),
                          if (error != null) ...[
                            SizedBox(height: 16),
                            Semantics(
                                liveRegion: true,
                                child: Text(error!,
                                    style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .error))),
                          ],
                          SizedBox(height: 26),
                          FilledButton(
                              onPressed: submit,
                              child: Padding(
                                  padding: EdgeInsets.symmetric(vertical: 8),
                                  child: Text('Entrar na demonstração',
                                      textAlign: TextAlign.center))),
                          SizedBox(height: 20),
                          Text(
                              'Exclusivo para a gestão e os profissionais da barbearia.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: context.brandColors.textMuted,
                                  fontSize: 12,
                                  height: 1.6)),
                        ]))),
            SizedBox(height: 20),
            Container(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                decoration: BoxDecoration(
                    color: context.brandColors.surfaceRaised,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: context.brandColors.line)),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(Icons.science_outlined,
                            size: 18, color: context.brandColors.gold),
                        SizedBox(width: 8),
                        Expanded(
                            child: Text('Explore a demonstração',
                                style: TextStyle(
                                    color: context.brandColors.text,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13)))
                      ]),
                      SizedBox(height: 8),
                      Text(
                          'Admin: admin@barbearia.app\nFuncionário: rafael@barbearia.app\nSenha para teste: demo1234',
                          style: TextStyle(
                              color: context.brandColors.textMuted,
                              fontSize: 12,
                              height: 1.7)),
                      SizedBox(height: 8),
                      TextButton.icon(
                          onPressed: () => fillDemo(LoginScreen.demoEmail),
                          icon: Icon(Icons.admin_panel_settings_outlined,
                              size: 18),
                          label: Text('Preencher dados de teste')),
                      TextButton.icon(
                          onPressed: () => fillDemo('rafael@barbearia.app'),
                          icon: Icon(Icons.person_outline, size: 18),
                          label: Text('Testar como funcionário')),
                    ])),
            SizedBox(height: 20),
            Text(
                'Esta tela é demonstrativa e ainda não autentica usuários. Use apenas os dados de teste.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: context.brandColors.textMuted,
                    fontSize: 12,
                    height: 1.6)),
          ]));
}
