import 'package:flutter/material.dart';
import '../../domain/access.dart';
import '../../ui/barber_logo.dart';
import '../../ui/brand_theme.dart';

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
  Widget build(BuildContext context) => Theme(
        data: loginTheme(Theme.of(context)),
        child: Builder(
            builder: (context) => Scaffold(
                    body: SafeArea(
                  child: LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                  minHeight: constraints.maxHeight),
                              child: Center(
                                  child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 16, vertical: 32),
                                      child: form(context))),
                            ),
                          )),
                ))),
      );

  Widget form(BuildContext context) => ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: BrandColors.line),
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0x0714243A),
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
                          const Align(
                              alignment: Alignment.centerLeft,
                              child: BarberLogo(size: 400)),
                          const SizedBox(height: 28),
                          const Text('ÁREA DA EQUIPE',
                              style: TextStyle(
                                  color: BrandColors.primary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 2.4)),
                          const SizedBox(height: 12),
                          const Text('Bem-vindo de volta',
                              style: TextStyle(
                                  fontSize: 29,
                                  fontWeight: FontWeight.w700,
                                  color: BrandColors.navy,
                                  letterSpacing: -0.8,
                                  height: 1.2)),
                          const SizedBox(height: 10),
                          const Text('Sua próxima jornada começa aqui.',
                              style: TextStyle(
                                  color: BrandColors.slate,
                                  fontSize: 14,
                                  height: 1.6)),
                          const SizedBox(height: 28),
                          TextFormField(
                              key: const Key('login-email'),
                              controller: email,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              enableSuggestions: false,
                              decoration: const InputDecoration(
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
                          const SizedBox(height: 20),
                          TextFormField(
                              key: const Key('login-password'),
                              controller: password,
                              obscureText: obscure,
                              autocorrect: false,
                              enableSuggestions: false,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => submit(),
                              decoration: InputDecoration(
                                  labelText: 'Senha',
                                  prefixIcon:
                                      const Icon(Icons.lock_outline, size: 20),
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
                            const SizedBox(height: 16),
                            Semantics(
                                liveRegion: true,
                                child: Text(error!,
                                    style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .error))),
                          ],
                          const SizedBox(height: 26),
                          FilledButton(
                              onPressed: submit,
                              child: const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 8),
                                  child: Text('Entrar na demonstração',
                                      textAlign: TextAlign.center))),
                          const SizedBox(height: 20),
                          const Text(
                              'Exclusivo para a gestão e os profissionais da barbearia.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: BrandColors.slate,
                                  fontSize: 12,
                                  height: 1.6)),
                        ]))),
            const SizedBox(height: 20),
            Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                decoration: BoxDecoration(
                    color: const Color(0xFFE8EFF6),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: BrandColors.line)),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(children: [
                        Icon(Icons.science_outlined,
                            size: 18, color: BrandColors.primary),
                        SizedBox(width: 8),
                        Expanded(
                            child: Text('Explore a demonstração',
                                style: TextStyle(
                                    color: BrandColors.navy,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13)))
                      ]),
                      const SizedBox(height: 8),
                      const Text(
                          'Admin: admin@barbearia.app\nFuncionário: rafael@barbearia.app\nSenha para teste: demo1234',
                          style: TextStyle(
                              color: BrandColors.slate,
                              fontSize: 12,
                              height: 1.7)),
                      const SizedBox(height: 8),
                      TextButton.icon(
                          onPressed: () => fillDemo(LoginScreen.demoEmail),
                          icon: const Icon(Icons.admin_panel_settings_outlined,
                              size: 18),
                          label: const Text('Preencher dados de teste')),
                      TextButton.icon(
                          onPressed: () => fillDemo('rafael@barbearia.app'),
                          icon: const Icon(Icons.person_outline, size: 18),
                          label: const Text('Testar como funcionário')),
                    ])),
            const SizedBox(height: 20),
            const Text(
                'Esta tela é demonstrativa e ainda não autentica usuários. Use apenas os dados de teste.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: BrandColors.slate, fontSize: 12, height: 1.6)),
          ]));
}
