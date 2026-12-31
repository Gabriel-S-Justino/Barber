import 'package:flutter/material.dart';
import '../../application/session_controller.dart';
import '../../data/api_client.dart';
import '../../ui/barber_logo.dart';
import '../../ui/brand_theme.dart';
import '../../ui/theme_toggle.dart';

class ApiLoginScreen extends StatefulWidget {
  const ApiLoginScreen({super.key, required this.session});
  final SessionController session;
  @override
  State<ApiLoginScreen> createState() => _ApiLoginScreenState();
}

class _ApiLoginScreenState extends State<ApiLoginScreen> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController(),
      password = TextEditingController(),
      tenant = TextEditingController(),
      invite = TextEditingController();
  bool global = false, invitation = false, obscure = true;
  String? error;
  @override
  void dispose() {
    for (final c in [email, password, tenant, invite]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (widget.session.busy || !form.currentState!.validate()) return;
    setState(() => error = null);
    try {
      await widget.session.login(
          email: email.text,
          password: password.text,
          global: global,
          slug: tenant.text,
          invitation: invitation ? invite.text : null);
      password.clear();
      invite.clear();
    } catch (e) {
      if (mounted) setState(() => error = errorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(actions: const [ThemeToggleButton(), SizedBox(width: 16)]),
      body: SafeArea(
          child: Center(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Card(
                          child: Padding(
                              padding: const EdgeInsets.all(28),
                              child: Form(
                                  key: form,
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Align(
                                            alignment: Alignment.centerLeft,
                                            child: BarberLogo(size: 210)),
                                        const SizedBox(height: 20),
                                        Text('Bem-vindo de volta',
                                            style: Theme.of(context)
                                                .textTheme
                                                .headlineMedium),
                                        const SizedBox(height: 8),
                                        Text(
                                            'Entre para acompanhar sua agenda.',
                                            style: TextStyle(
                                                color: context
                                                    .brandColors.textMuted)),
                                        const SizedBox(height: 24),
                                        SegmentedButton<bool>(
                                            segments: const [
                                              ButtonSegment(
                                                  value: false,
                                                  label: Text('Equipe')),
                                              ButtonSegment(
                                                  value: true,
                                                  label: Text('Superadmin'))
                                            ],
                                            selected: {
                                              global
                                            },
                                            onSelectionChanged:
                                                widget.session.busy
                                                    ? null
                                                    : (value) => setState(() {
                                                          global = value.single;
                                                          invitation = false;
                                                          error = null;
                                                        })),
                                        const SizedBox(height: 22),
                                        if (!global) ...[
                                          TextFormField(
                                              key: const Key('tenant-slug'),
                                              controller: tenant,
                                              decoration: const InputDecoration(
                                                  labelText:
                                                      'Identificador da barbearia',
                                                  hintText: 'minha-barbearia'),
                                              autocorrect: false,
                                              textInputAction:
                                                  TextInputAction.next,
                                              validator: (v) =>
                                                  (v?.trim().isEmpty ?? true)
                                                      ? 'Informe a barbearia.'
                                                      : null),
                                          const SizedBox(height: 18)
                                        ],
                                        TextFormField(
                                            key: const Key('login-email'),
                                            controller: email,
                                            keyboardType:
                                                TextInputType.emailAddress,
                                            autocorrect: false,
                                            enableSuggestions: false,
                                            autofillHints: const [
                                              AutofillHints.username
                                            ],
                                            textInputAction:
                                                TextInputAction.next,
                                            decoration: const InputDecoration(
                                                labelText: 'E-mail',
                                                prefixIcon:
                                                    Icon(Icons.mail_outline)),
                                            validator: (v) => RegExp(
                                                        r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                                    .hasMatch(v?.trim() ?? '')
                                                ? null
                                                : 'Informe um e-mail válido.'),
                                        const SizedBox(height: 18),
                                        TextFormField(
                                            key: const Key('login-password'),
                                            controller: password,
                                            obscureText: obscure,
                                            autocorrect: false,
                                            enableSuggestions: false,
                                            autofillHints: [
                                              invitation
                                                  ? AutofillHints.newPassword
                                                  : AutofillHints.password
                                            ],
                                            decoration: InputDecoration(
                                                labelText: invitation
                                                    ? 'Senha (atual, se já possui conta)'
                                                    : 'Senha',
                                                prefixIcon: const Icon(
                                                    Icons.lock_outline),
                                                suffixIcon: IconButton(
                                                    tooltip: obscure
                                                        ? 'Mostrar senha'
                                                        : 'Ocultar senha',
                                                    onPressed: () => setState(
                                                        () =>
                                                            obscure = !obscure),
                                                    icon: Icon(obscure
                                                        ? Icons
                                                            .visibility_outlined
                                                        : Icons
                                                            .visibility_off_outlined))),
                                            onFieldSubmitted: (_) => submit(),
                                            validator: (v) =>
                                                v == null || v.isEmpty
                                                    ? 'Informe sua senha.'
                                                    : null),
                                        if (invitation) ...[
                                          const SizedBox(height: 18),
                                          TextFormField(
                                              key: const Key('invite-token'),
                                              controller: invite,
                                              maxLines: 3,
                                              decoration: const InputDecoration(
                                                  labelText:
                                                      'Código do convite'),
                                              validator: (v) =>
                                                  v == null || v.trim().isEmpty
                                                      ? 'Informe o convite.'
                                                      : null)
                                        ],
                                        if (error != null ||
                                            widget.session.notice != null) ...[
                                          const SizedBox(height: 18),
                                          Semantics(
                                              liveRegion: true,
                                              child: Text(
                                                  error ??
                                                      widget.session.notice!,
                                                  style: TextStyle(
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .error)))
                                        ],
                                        const SizedBox(height: 24),
                                        FilledButton(
                                            key: const Key('login-submit'),
                                            onPressed: widget.session.busy
                                                ? null
                                                : submit,
                                            child: Padding(
                                                padding:
                                                    const EdgeInsets.all(8),
                                                child: widget.session.busy
                                                    ? const SizedBox(
                                                        width: 20,
                                                        height: 20,
                                                        child:
                                                            CircularProgressIndicator(
                                                                strokeWidth: 2))
                                                    : Text(invitation
                                                        ? 'Aceitar convite'
                                                        : 'Entrar'))),
                                        if (!global)
                                          TextButton(
                                              onPressed: widget.session.busy
                                                  ? null
                                                  : () => setState(() {
                                                        invitation =
                                                            !invitation;
                                                        error = null;
                                                      }),
                                              child: Text(invitation
                                                  ? 'Voltar para o login'
                                                  : 'Tenho um convite')),
                                        const SizedBox(height: 8),
                                        Text(
                                            global
                                                ? 'Administração da plataforma.'
                                                : 'Acesso da gestão e dos profissionais.',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                                color: context
                                                    .brandColors.textMuted,
                                                fontSize: 12)),
                                      ])))))))));
}
