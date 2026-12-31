import 'package:flutter/material.dart';
import '../../application/session_controller.dart';
import '../auth/change_password_dialog.dart';
import '../../ui/remote_widgets.dart';
import '../../ui/theme_toggle.dart';
import '../platform/platform_screen.dart';
import 'agenda_page.dart';
import 'management_pages.dart';

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({super.key, required this.session});
  final SessionController session;
  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  int selected = 0;
  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final items = <(IconData, String, String)>[
      (Icons.calendar_today_outlined, 'Agenda', 'agenda'),
      (Icons.content_cut, 'Serviços', 'services'),
      if (session.isAdmin) ...[
        (Icons.people_outline, 'Equipe', 'team'),
        (Icons.person_outline, 'Clientes', 'customers'),
        (Icons.manage_accounts_outlined, 'Acessos', 'members'),
        (Icons.history, 'Auditoria', 'audit'),
        (Icons.settings_outlined, 'Barbearia', 'settings')
      ]
    ];
    final section = items[selected].$3;
    Widget body;
    if (section == 'agenda') {
      body = AgendaPage(key: const ValueKey('agenda'), session: session);
    } else if (section == 'audit') {
      body = ResourcePage(
          key: const ValueKey('audit'),
          api: session.tenant,
          path: 'audit/',
          title: 'Auditoria',
          item: (e, _) => AuditCard(event: e));
    } else if (section == 'settings') {
      body = BusinessSettings(session: session);
    } else {
      body = ManagementPage(
          key: ValueKey(section), session: session, section: section);
    }
    return AppShell(
        title: session.tenantName,
        subtitle: session.isSuperadmin
            ? 'Acesso de superadmin'
            : session.isAdmin
                ? 'Admin'
                : 'Funcionário',
        items: items.map((e) => (e.$1, e.$2)).toList(),
        selected: selected,
        onSelect: (i) => setState(() => selected = i),
        body: body,
        actions: [
          if (session.isSuperadmin)
            IconButton(
                tooltip: 'Voltar à plataforma',
                onPressed: session.leaveTenant,
                icon: const Icon(Icons.domain)),
          const ThemeToggleButton(),
          IconButton(
              tooltip: 'Alterar senha',
              onPressed: () => changePassword(context, session),
              icon: const Icon(Icons.lock_outline)),
          IconButton(
              tooltip: 'Sair',
              onPressed: session.signOut,
              icon: const Icon(Icons.logout))
        ]);
  }
}

class BusinessSettings extends StatelessWidget {
  const BusinessSettings({super.key, required this.session});
  final SessionController session;
  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(24), children: [
        Text('Configurações da barbearia',
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 24),
        Card(
            child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(session.tenantName,
                          style: Theme.of(context).textTheme.titleLarge),
                      Text('Identificador: ${session.business!['slug']}'),
                      Text('Fuso: ${session.timeZone}'),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                          onPressed: () async {
                            final result = await fieldsDialog(context,
                                title: 'Editar barbearia',
                                labels: const {
                                  'name': 'Nome',
                                  'time_zone': 'Fuso horário'
                                },
                                initial: session.business!,
                                save: (data) =>
                                    session.tenant.patch('business/', data));
                            if (result != null) {
                              try {
                                await session.refreshBusiness();
                              } catch (e) {
                                if (context.mounted) showError(context, e);
                              }
                            }
                          },
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Editar'))
                    ]))),
        const SizedBox(height: 20),
        const Text(
            'Alterar o fuso muda a exibição dos horários. As reservas existentes mantêm o mesmo instante.')
      ]);
}
