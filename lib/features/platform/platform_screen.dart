import 'package:flutter/material.dart';
import '../../application/session_controller.dart';
import '../../data/api_client.dart';
import '../../ui/remote_widgets.dart';
import '../../ui/theme_toggle.dart';
import '../auth/change_password_dialog.dart';

class PlatformScreen extends StatefulWidget {
  const PlatformScreen({super.key, required this.session});
  final SessionController session;
  @override
  State<PlatformScreen> createState() => _PlatformScreenState();
}

class _PlatformScreenState extends State<PlatformScreen> {
  int selected = 0, refresh = 0;
  bool opening = false;
  Future<void> editTenant([Json? unit]) async {
    final result = await showDialog<Json>(
        context: context,
        builder: (_) => TenantForm(api: widget.session.platform, unit: unit));
    if (!mounted || result == null) return;
    setState(() => refresh++);
    if (unit == null) {
      await revealInvitation(context, result,
          tenant: result['tenant']['slug'] as String,
          email: result['owner_email'] as String);
    }
  }

  Future<void> access(Json unit) async {
    final reason = TextEditingController();
    final key = GlobalKey<FormState>();
    final approved = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: Text('Acessar ${unit['name']}'),
                content: SizedBox(
                    width: 400,
                    child: Form(
                        key: key,
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          const Text(
                              'O acesso é temporário e suas ações ficam registradas.'),
                          const SizedBox(height: 16),
                          LabeledField(reason, 'Motivo do acesso',
                              maxLength: 300,
                              validator: (v) => (v?.trim().length ?? 0) < 10
                                  ? 'Descreva o motivo em pelo menos 10 caracteres.'
                                  : null)
                        ]))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Voltar')),
                  FilledButton(
                      onPressed: () {
                        if (key.currentState!.validate()) {
                          Navigator.pop(context, true);
                        }
                      },
                      child: const Text('Acessar unidade'))
                ]));
    final text = reason.text;
    reason.dispose();
    if (approved != true || !mounted) return;
    setState(() => opening = true);
    try {
      await widget.session.enterTenant(unit['id'] as String, text);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  Future<void> toggle(Json item, bool unit, VoidCallback reload) async {
    final active = item[unit ? 'active' : 'is_active'] == true;
    final name = (item[unit ? 'name' : 'email'] ?? '').toString();
    if (!await confirmAction(
        context,
        active ? 'Desativar $name?' : 'Reativar $name?',
        active
            ? 'O acesso será interrompido e as sessões serão revogadas.'
            : 'Será necessário fazer um novo login.')) {
      return;
    }
    try {
      await widget.session.platform.post(
          'platform/${unit ? 'tenants' : 'users'}/${item['id']}/${active ? (unit ? 'suspend' : 'deactivate') : 'activate'}/');
      reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = widget.session.platform;
    final path = ['tenants', 'users', 'audit'][selected];
    return AppShell(
        title: 'Administração',
        subtitle: 'Superadmin',
        selected: selected,
        onSelect: (i) => setState(() => selected = i),
        items: const [
          (Icons.storefront_outlined, 'Barbearias'),
          (Icons.manage_accounts_outlined, 'Usuários'),
          (Icons.history, 'Auditoria')
        ],
        actions: [
          const ThemeToggleButton(),
          IconButton(
              tooltip: 'Alterar senha',
              onPressed: () => changePassword(context, widget.session),
              icon: const Icon(Icons.lock_outline)),
          IconButton(
              tooltip: 'Sair',
              onPressed: widget.session.signOut,
              icon: const Icon(Icons.logout))
        ],
        body: opening
            ? const Center(child: CircularProgressIndicator())
            : Column(children: [
                if (widget.session.notice != null)
                  Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(widget.session.notice!)),
                Expanded(
                    child: ResourcePage(
                        key: ValueKey('$selected:$refresh'),
                        api: api,
                        path: 'platform/$path/',
                        title: [
                          'Barbearias',
                          'Usuários',
                          'Auditoria'
                        ][selected],
                        action: selected == 0
                            ? FilledButton.icon(
                                onPressed: () => editTenant(),
                                icon: const Icon(Icons.add),
                                label: const Text('Nova barbearia'))
                            : null,
                        item: (item, reload) {
                          if (selected == 2) return AuditCard(event: item);
                          if (selected == 1) {
                            return Card(
                                child: ListTile(
                                    title: Text(item['email'] as String),
                                    subtitle: Text(
                                        '${item['platform_role'] == 'superadmin' ? 'Superadmin • ' : ''}${item['is_active'] == true ? 'Ativo' : 'Desativado'}'),
                                    trailing: IconButton(
                                        tooltip: item['is_active'] == true
                                            ? 'Desativar usuário'
                                            : 'Reativar usuário',
                                        onPressed: item['id'] ==
                                                widget
                                                    .session.platformUser?['id']
                                            ? null
                                            : () => toggle(item, false, reload),
                                        icon: Icon(item['is_active'] == true
                                            ? Icons.person_off_outlined
                                            : Icons.person_add_alt_1))));
                          }
                          return Card(
                              child: Padding(
                                  padding: const EdgeInsets.all(18),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(item['name'] as String,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge),
                                        const SizedBox(height: 6),
                                        Text(
                                            '${item['slug']} • ${item['active'] == true ? 'Ativa' : 'Suspensa'}'),
                                        const SizedBox(height: 14),
                                        Wrap(
                                            spacing: 10,
                                            runSpacing: 8,
                                            children: [
                                              FilledButton.icon(
                                                  onPressed:
                                                      item['active'] == true
                                                          ? () => access(item)
                                                          : null,
                                                  icon: const Icon(
                                                      Icons.open_in_new),
                                                  label: const Text(
                                                      'Acessar unidade')),
                                              OutlinedButton(
                                                  onPressed: () =>
                                                      editTenant(item),
                                                  child: const Text('Editar')),
                                              TextButton(
                                                  onPressed: () => toggle(
                                                      item, true, reload),
                                                  child: Text(
                                                      item['active'] == true
                                                          ? 'Suspender'
                                                          : 'Reativar'))
                                            ])
                                      ])));
                        }))
              ]));
  }
}

class TenantForm extends StatefulWidget {
  const TenantForm({super.key, required this.api, this.unit});
  final ApiClient api;
  final Json? unit;
  @override
  State<TenantForm> createState() => _TenantFormState();
}

class _TenantFormState extends State<TenantForm> {
  final key = GlobalKey<FormState>();
  late final name =
      TextEditingController(text: widget.unit?['name'] as String?);
  final slug = TextEditingController(),
      ownerName = TextEditingController(),
      ownerEmail = TextEditingController();
  late final zone = TextEditingController(
      text: widget.unit?['time_zone'] as String? ?? 'America/Sao_Paulo');
  bool saving = false;
  String? error;
  @override
  void dispose() {
    for (final c in [name, slug, ownerName, ownerEmail, zone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (saving || !key.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final data = {'name': name.text.trim(), 'time_zone': zone.text.trim()};
      final result = widget.unit != null
          ? await widget.api
              .patch('platform/tenants/${widget.unit!['id']}/', data)
          : await widget.api.post('platform/tenants/', {
              ...data,
              'slug': slug.text.trim(),
              'owner_name': ownerName.text.trim(),
              'owner_email': ownerEmail.text.trim()
            });
      if (mounted) {
        Navigator.pop(context, {
          ...result,
          if (widget.unit == null) 'owner_email': ownerEmail.text.trim()
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = errorMessage(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title:
              Text(widget.unit == null ? 'Nova barbearia' : 'Editar barbearia'),
          content: SizedBox(
              width: 450,
              child: SingleChildScrollView(
                  child: Form(
                      key: key,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        LabeledField(name, 'Nome', maxLength: 120),
                        if (widget.unit == null)
                          LabeledField(slug, 'Identificador',
                              validator: (v) => RegExp(
                                          r'^[a-z0-9]+(?:-[a-z0-9]+)*$')
                                      .hasMatch(v?.trim() ?? '')
                                  ? null
                                  : 'Use letras minúsculas, números e hífens.'),
                        LabeledField(zone, 'Fuso horário'),
                        if (widget.unit == null) ...[
                          LabeledField(ownerName, 'Nome do responsável',
                              maxLength: 80),
                          LabeledField(ownerEmail, 'E-mail do responsável',
                              type: TextInputType.emailAddress)
                        ],
                        if (error != null)
                          Text(error!,
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.error))
                      ])))),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(context),
                child: const Text('Voltar')),
            FilledButton(
                onPressed: saving ? null : save,
                child: Text(saving ? 'Salvando…' : 'Salvar'))
          ]);
}

class AuditCard extends StatelessWidget {
  const AuditCard({super.key, required this.event});
  final Json event;
  @override
  Widget build(BuildContext context) {
    const labels = {
      'tenant.created': 'Barbearia criada',
      'tenant.suspended': 'Barbearia suspensa',
      'tenant.activated': 'Barbearia reativada',
      'tenant.access_granted': 'Acesso à unidade autorizado',
      'platform.login': 'Entrada na plataforma',
      'platform.logout': 'Saída da plataforma',
      'user.deactivated': 'Usuário desativado',
      'booking.created': 'Agendamento criado',
      'booking.transferred': 'Agendamento transferido',
      'booking.cancelled': 'Agendamento cancelado',
      'service.created': 'Serviço cadastrado',
      'membership.deactivated': 'Vínculo desativado',
      'invitation.created': 'Convite criado'
    };
    final action = event['action'].toString();
    final created =
        DateTime.tryParse(event['created_at'].toString())?.toLocal();
    return Card(
        child: ExpansionTile(
            title: Text(labels[action] ??
                labels[action.replaceFirst('tenant.', '')] ??
                action),
            subtitle: Text(
                '${created == null ? '' : '${shortDate(created)} ${clock(created)}'} • Autor ${event['actor'] ?? event['changes']?['platform_actor_id'] ?? 'sistema'}'),
            children: [
          Padding(
              padding: const EdgeInsets.all(16),
              child:
                  Text('Registro: ${event['object_id']}\n${event['changes']}'))
        ]));
  }
}
