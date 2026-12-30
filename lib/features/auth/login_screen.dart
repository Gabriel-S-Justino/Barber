import 'package:flutter/material.dart';
import '../../domain/access.dart';

/// Demonstration UI only. Credentials are public examples, not authentication.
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
    // Do not store, transmit or log demonstration credentials.
    password.clear();
    widget.onDemoLogin(user);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: LayoutBuilder(builder: (context, constraints) {
            final wide = constraints.maxWidth >= 960;
            return Row(children: [
              if (wide)
                Expanded(
                    child: Container(
                  color: const Color(0xFF182820),
                  padding: const EdgeInsets.all(64),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.content_cut,
                          color: Color(0xFFD4BA80), size: 48),
                      SizedBox(height: 24),
                      Text('BARBEARIA',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 3)),
                      SizedBox(height: 64),
                      Text('Mais tempo para\nfazer o seu melhor.',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 42,
                              fontWeight: FontWeight.w600,
                              height: 1.2)),
                      SizedBox(height: 24),
                      Text(
                          'Sua equipe, seus horários e seus clientes.\nTudo começa com uma agenda organizada.',
                          style: TextStyle(
                              color: Color(0xFFB7C6BC),
                              fontSize: 16,
                              height: 1.7)),
                    ],
                  ),
                )),
              Expanded(
                  child: Center(
                      child: SingleChildScrollView(
                padding: EdgeInsets.all(wide ? 40 : 24),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 410),
                    child: Form(
                      key: formKey,
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!wide) ...[
                              const Align(
                                  alignment: Alignment.centerLeft,
                                  child: Icon(Icons.content_cut,
                                      size: 34, color: Color(0xFF205B43))),
                              const SizedBox(height: 24),
                            ],
                            const Text('Bem-vindo de volta',
                                style: TextStyle(
                                    fontSize: 30,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF182820))),
                            const SizedBox(height: 10),
                            const Text('Acesse o painel da sua barbearia.',
                                style: TextStyle(
                                    color: Color(0xFF718078), fontSize: 16)),
                            const SizedBox(height: 32),
                            TextFormField(
                              key: const Key('login-email'),
                              controller: email,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              enableSuggestions: false,
                              decoration: const InputDecoration(
                                  labelText: 'E-mail',
                                  prefixIcon: Icon(Icons.mail_outline)),
                              validator: (value) {
                                final text = value?.trim() ?? '';
                                if (text.isEmpty) return 'Informe seu e-mail.';
                                if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                    .hasMatch(text)) {
                                  return 'Informe um e-mail válido.';
                                }
                                return null;
                              },
                            ),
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
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  suffixIcon: IconButton(
                                      tooltip: obscure
                                          ? 'Mostrar senha'
                                          : 'Ocultar senha',
                                      onPressed: () =>
                                          setState(() => obscure = !obscure),
                                      icon: Icon(obscure
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined))),
                              validator: (value) =>
                                  value == null || value.isEmpty
                                      ? 'Informe sua senha.'
                                      : null,
                            ),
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
                            const SizedBox(height: 24),
                            FilledButton(
                                onPressed: submit,
                                style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 20)),
                                child: const Text('Entrar na demonstração')),
                            const SizedBox(height: 24),
                            Container(
                                padding: const EdgeInsets.all(18),
                                decoration: BoxDecoration(
                                    color: const Color(0xFFE8EEE7),
                                    borderRadius: BorderRadius.circular(12)),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text('Acesso de teste',
                                          style: TextStyle(
                                              fontWeight: FontWeight.w700)),
                                      const SizedBox(height: 8),
                                      const Text(
                                          'Admin: admin@barbearia.app\nFuncionário: rafael@barbearia.app\nSenha para teste: demo1234',
                                          style: TextStyle(height: 1.6)),
                                      const SizedBox(height: 8),
                                      TextButton.icon(
                                          onPressed: () {
                                            email.text = LoginScreen.demoEmail;
                                            password.text =
                                                LoginScreen.demoPassword;
                                            setState(() => error = null);
                                          },
                                          icon: const Icon(Icons.edit_outlined,
                                              size: 18),
                                          label: const Text(
                                              'Preencher dados de teste')),
                                      TextButton.icon(
                                          onPressed: () {
                                            email.text = 'rafael@barbearia.app';
                                            password.text =
                                                LoginScreen.demoPassword;
                                            setState(() => error = null);
                                          },
                                          icon: const Icon(Icons.person_outline,
                                              size: 18),
                                          label: const Text(
                                              'Testar como funcionário')),
                                    ])),
                            const SizedBox(height: 20),
                            const Text(
                                'Esta tela é demonstrativa e ainda não autentica usuários. Use apenas os dados de teste.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: Color(0xFF718078),
                                    fontSize: 12,
                                    height: 1.6)),
                          ]),
                    )),
              ))),
            ]);
          }),
        ),
      );
}
