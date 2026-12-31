import 'package:flutter/material.dart';
import '../../application/session_controller.dart';
import '../../data/api_client.dart';
import '../../ui/remote_widgets.dart';

Future<void> changePassword(
    BuildContext context, SessionController session) async {
  final current = TextEditingController(), next = TextEditingController();
  final key = GlobalKey<FormState>();
  bool busy = false;
  String? error;
  final done = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
                  title: const Text('Alterar senha'),
                  content: SizedBox(
                      width: 430,
                      child: SingleChildScrollView(
                          child: Form(
                              key: key,
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                        'Você precisará entrar novamente após salvar.'),
                                    const SizedBox(height: 16),
                                    LabeledField(current, 'Senha atual',
                                        obscure: true),
                                    LabeledField(next, 'Nova senha',
                                        obscure: true,
                                        validator: (v) => (v?.length ?? 0) < 12
                                            ? 'Use pelo menos 12 caracteres.'
                                            : null),
                                    if (error != null) Text(error!)
                                  ])))),
                  actions: [
                    TextButton(
                        onPressed: busy ? null : () => Navigator.pop(context),
                        child: const Text('Voltar')),
                    FilledButton(
                        onPressed: busy
                            ? null
                            : () async {
                                if (!key.currentState!.validate()) return;
                                update(() {
                                  busy = true;
                                  error = null;
                                });
                                try {
                                  await (session.isSuperadmin
                                          ? session.platform
                                          : session.tenant)
                                      .post(
                                          session.isSuperadmin
                                              ? 'platform/auth/password/'
                                              : 'auth/password/',
                                          {
                                        'current_password': current.text,
                                        'new_password': next.text
                                      });
                                  if (context.mounted) {
                                    Navigator.pop(context, true);
                                  }
                                } catch (e) {
                                  if (context.mounted) {
                                    update(() {
                                      busy = false;
                                      error = errorMessage(e);
                                    });
                                  }
                                }
                              },
                        child: Text(busy ? 'Salvando…' : 'Salvar'))
                  ])));
  current.dispose();
  next.dispose();
  if (done == true) await session.signOut();
}
