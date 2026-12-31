import 'package:flutter/material.dart';
import '../../application/session_controller.dart';
import '../../data/api_client.dart';
import '../../ui/remote_widgets.dart';
import 'agenda_page.dart';

Future<Json?> fieldsDialog(BuildContext context,
    {required String title,
    required Map<String, String> labels,
    Map<String, dynamic> initial = const {},
    required Future<Json> Function(Json) save,
    Set<String> optional = const {},
    Set<String> numbers = const {}}) async {
  final controllers = {
    for (final name in labels.keys)
      name: TextEditingController(text: initial[name]?.toString() ?? '')
  };
  final form = GlobalKey<FormState>();
  bool busy = false;
  String? error;
  final result = await showDialog<Json>(
      context: context,
      builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
                  title: Text(title),
                  content: SizedBox(
                      width: 440,
                      child: SingleChildScrollView(
                          child: Form(
                              key: form,
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (final entry in labels.entries)
                                      LabeledField(
                                          controllers[entry.key]!, entry.value,
                                          type: numbers.contains(entry.key)
                                              ? TextInputType.number
                                              : TextInputType.text,
                                          validator: optional
                                                  .contains(entry.key)
                                              ? (_) => null
                                              : (v) =>
                                                  (v?.trim().isEmpty ?? true)
                                                      ? 'Preencha este campo.'
                                                      : null),
                                    if (error != null)
                                      Text(error!,
                                          style: TextStyle(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .error))
                                  ])))),
                  actions: [
                    TextButton(
                        onPressed: busy ? null : () => Navigator.pop(context),
                        child: const Text('Voltar')),
                    FilledButton(
                        onPressed: busy
                            ? null
                            : () async {
                                if (!form.currentState!.validate()) return;
                                update(() {
                                  busy = true;
                                  error = null;
                                });
                                try {
                                  final result = await save({
                                    for (final entry in controllers.entries)
                                      entry.key: entry.value.text.trim()
                                  });
                                  if (context.mounted) {
                                    Navigator.pop(context, result);
                                  }
                                } catch (e) {
                                  if (context.mounted) {
                                    update(() {
                                      error = errorMessage(e);
                                      busy = false;
                                    });
                                  }
                                }
                              },
                        child: Text(busy ? 'Salvando…' : 'Salvar'))
                  ])));
  for (final controller in controllers.values) {
    controller.dispose();
  }
  return result;
}

class ManagementPage extends StatefulWidget {
  const ManagementPage(
      {super.key, required this.session, required this.section});
  final SessionController session;
  final String section;
  @override
  State<ManagementPage> createState() => _ManagementPageState();
}

class _ManagementPageState extends State<ManagementPage> {
  int refresh = 0;
  ApiClient get api => widget.session.tenant;
  Future<void> invitation([Json? member]) async {
    final name = TextEditingController(text: member?['name'] as String?),
        email = TextEditingController(text: member?['email'] as String?);
    final key = GlobalKey<FormState>();
    String role = member?['role'] as String? ?? 'employee';
    bool busy = false;
    String? error;
    final result = await showDialog<Json>(
        context: context,
        builder: (context) => StatefulBuilder(
            builder: (context, update) => AlertDialog(
                    title: const Text('Convidar para a equipe'),
                    content: SizedBox(
                        width: 430,
                        child: SingleChildScrollView(
                            child: Form(
                                key: key,
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      LabeledField(name, 'Nome', maxLength: 80),
                                      LabeledField(email, 'E-mail',
                                          type: TextInputType.emailAddress),
                                      DropdownButtonFormField<String>(
                                          initialValue: role,
                                          decoration: const InputDecoration(
                                              labelText: 'Perfil'),
                                          items: const [
                                            DropdownMenuItem(
                                                value: 'employee',
                                                child: Text('Funcionário')),
                                            DropdownMenuItem(
                                                value: 'admin',
                                                child: Text('Admin'))
                                          ],
                                          onChanged: (v) => role = v!),
                                      if (error != null)
                                        Padding(
                                            padding:
                                                const EdgeInsets.only(top: 16),
                                            child: Text(error!))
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
                                    final response = await api.post(
                                        'invitations/', {
                                      'name': name.text.trim(),
                                      'email': email.text.trim(),
                                      'role': role
                                    });
                                    if (context.mounted) {
                                      Navigator.pop(context, response);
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
                          child: Text(busy ? 'Criando…' : 'Criar convite'))
                    ])));
    final recipient = email.text.trim();
    name.dispose();
    email.dispose();
    if (result != null && mounted) {
      await revealInvitation(context, result,
          tenant: widget.session.business!['slug'] as String, email: recipient);
    }
  }

  Future<void> service([Json? item]) async {
    final result = await fieldsDialog(context,
        title: item == null ? 'Novo serviço' : 'Editar serviço',
        labels: const {
          'name': 'Nome',
          'duration_minutes': 'Duração em minutos',
          'price': 'Preço (R\$)'
        },
        initial: item ?? {},
        numbers: {'duration_minutes', 'price'}, save: (data) {
      final payload = {
        'name': data['name'],
        'duration_minutes':
            int.tryParse(data['duration_minutes'] as String) ?? 0,
        'price': (data['price'] as String).replaceAll(',', '.')
      };
      return item == null
          ? api.post('services/', payload)
          : api.patch('services/${item['id']}/', payload);
    });
    if (result != null && mounted) setState(() => refresh++);
  }

  Future<void> editProfessional(Json person, VoidCallback reload) async {
    try {
      final services = await api.all('services/');
      if (!mounted) return;
      final result = await showDialog<bool>(
          context: context,
          builder: (_) =>
              ProfessionalForm(api: api, person: person, services: services));
      if (result == true) reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> toggleService(Json item, VoidCallback reload) async {
    if (!await confirmAction(
        context,
        item['active'] == true ? 'Inativar serviço?' : 'Ativar serviço?',
        'As reservas existentes serão preservadas.')) {
      return;
    }
    try {
      await api
          .patch('services/${item['id']}/', {'active': item['active'] != true});
      reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final section = widget.section;
    final path = const {
      'services': 'services/',
      'team': 'professionals/',
      'customers': 'customers/',
      'members': 'accounts/'
    }[section]!;
    return ResourcePage(
        key: ValueKey('$section:$refresh'),
        api: api,
        path: path,
        title: const {
          'services': 'Serviços',
          'team': 'Equipe',
          'customers': 'Clientes',
          'members': 'Acessos da equipe'
        }[section]!,
        action: !widget.session.isAdmin
            ? null
            : section == 'services'
                ? FilledButton.icon(
                    onPressed: service,
                    icon: const Icon(Icons.add),
                    label: const Text('Novo serviço'))
                : section == 'members' || section == 'team'
                    ? FilledButton.icon(
                        onPressed: invitation,
                        icon: const Icon(Icons.person_add_alt),
                        label: const Text('Convidar'))
                    : null,
        item: (item, reload) {
          if (section == 'services') {
            return Card(
                child: ListTile(
                    isThreeLine: true,
                    title: Text(item['name'] as String),
                    subtitle: Text(
                        '${item['duration_minutes']} min • ${money(item['price'])}\n${item['active'] == true ? 'Ativo' : 'Inativo'}'),
                    trailing: widget.session.isAdmin
                        ? PopupMenuButton<String>(
                            tooltip: 'Ações do serviço',
                            onSelected: (v) => v == 'edit'
                                ? service(item)
                                : toggleService(item, reload),
                            itemBuilder: (_) => [
                                  const PopupMenuItem(
                                      value: 'edit', child: Text('Editar')),
                                  PopupMenuItem(
                                      value: 'active',
                                      child: Text(item['active'] == true
                                          ? 'Inativar'
                                          : 'Ativar'))
                                ])
                        : null));
          }
          if (section == 'team') {
            return Card(
                child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item['name'] as String,
                              style: Theme.of(context).textTheme.titleLarge),
                          Text(item['specialty'] as String),
                          Text(item['active'] == true ? 'Ativo' : 'Inativo'),
                          const SizedBox(height: 12),
                          Wrap(spacing: 10, children: [
                            OutlinedButton(
                                onPressed: () => editProfessional(item, reload),
                                child: const Text('Editar perfil e serviços')),
                            OutlinedButton(
                                onPressed: () async {
                                  final result = await showDialog<bool>(
                                      context: context,
                                      builder: (_) => WorkingHoursForm(
                                          api: api, person: item));
                                  if (result == true) reload();
                                },
                                child: const Text('Expediente'))
                          ])
                        ])));
          }
          if (section == 'customers') {
            return Card(
                child: ListTile(
                    title: Text(item['name'] as String),
                    subtitle: Text(item['phone'] as String),
                    trailing: IconButton(
                        tooltip: 'Editar cliente',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () async {
                          final result = await fieldsDialog(context,
                              title: 'Editar cliente',
                              labels: const {
                                'name': 'Nome',
                                'phone': 'Telefone'
                              },
                              initial: item,
                              save: (data) =>
                                  api.patch('customers/${item['id']}/', data));
                          if (result != null) reload();
                        })));
          }
          return Card(
              child: ListTile(
                  title: Text(item['name'] as String),
                  subtitle: Text(
                      '${item['email']}\n${item['role'] == 'admin' ? 'Admin' : 'Funcionário'} • ${item['active'] == true ? 'Ativo' : 'Desativado'}'),
                  isThreeLine: true,
                  trailing: item['active'] != true
                      ? IconButton(
                          tooltip: 'Enviar novo convite',
                          onPressed: () => invitation(item),
                          icon: const Icon(Icons.mail_outline))
                      : IconButton(
                          tooltip: 'Desativar acesso',
                          onPressed: item['id'] ==
                                  widget.session.user?['membership']?['id']
                              ? null
                              : () async {
                                  if (!await confirmAction(
                                      context,
                                      'Desativar acesso?',
                                      'A pessoa perderá acesso a esta barbearia.')) {
                                    return;
                                  }
                                  try {
                                    await api.post(
                                        'accounts/${item['id']}/deactivate/');
                                    reload();
                                  } catch (e) {
                                    if (context.mounted) showError(context, e);
                                  }
                                },
                          icon: const Icon(Icons.person_off_outlined))));
        });
  }
}

class ProfessionalForm extends StatefulWidget {
  const ProfessionalForm(
      {super.key,
      required this.api,
      required this.person,
      required this.services});
  final ApiClient api;
  final Json person;
  final List<Json> services;
  @override
  State<ProfessionalForm> createState() => _ProfessionalFormState();
}

class _ProfessionalFormState extends State<ProfessionalForm> {
  final key = GlobalKey<FormState>();
  late final name =
          TextEditingController(text: widget.person['name'] as String),
      specialty =
          TextEditingController(text: widget.person['specialty'] as String);
  late bool active = widget.person['active'] == true;
  late Set<String> selected =
      Set<String>.from(widget.person['services'] as List);
  bool busy = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    specialty.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: const Text('Perfil e serviços'),
          content: SizedBox(
              width: 450,
              child: SingleChildScrollView(
                  child: Form(
                      key: key,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        LabeledField(name, 'Nome', maxLength: 80),
                        LabeledField(specialty, 'Especialidade',
                            maxLength: 120, validator: (_) => null),
                        SwitchListTile(
                            title: const Text('Profissional ativo'),
                            value: active,
                            onChanged: busy
                                ? null
                                : (v) => setState(() => active = v)),
                        const Align(
                            alignment: Alignment.centerLeft,
                            child: Text('Serviços habilitados')),
                        for (final service in widget.services)
                          CheckboxListTile(
                              title: Text(service['name'] as String),
                              value: selected.contains(service['id']),
                              onChanged: busy
                                  ? null
                                  : (value) => setState(() {
                                        if (value == true) {
                                          selected.add(service['id'] as String);
                                        } else {
                                          selected.remove(service['id']);
                                        }
                                      })),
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
                        setState(() {
                          busy = true;
                          error = null;
                        });
                        try {
                          await widget.api
                              .patch('professionals/${widget.person['id']}/', {
                            'name': name.text.trim(),
                            'specialty': specialty.text.trim(),
                            'active': active,
                            'services': selected.toList()
                          });
                          if (context.mounted) Navigator.pop(context, true);
                        } catch (e) {
                          if (mounted) {
                            setState(() {
                              busy = false;
                              error = errorMessage(e);
                            });
                          }
                        }
                      },
                child: Text(busy ? 'Salvando…' : 'Salvar'))
          ]);
}

class _HourRow {
  _HourRow(this.weekday, String from, String to)
      : opens = TextEditingController(text: from),
        closes = TextEditingController(text: to);
  int weekday;
  final TextEditingController opens, closes;
  void dispose() {
    opens.dispose();
    closes.dispose();
  }
}

class WorkingHoursForm extends StatefulWidget {
  const WorkingHoursForm({super.key, required this.api, required this.person});
  final ApiClient api;
  final Json person;
  @override
  State<WorkingHoursForm> createState() => _WorkingHoursFormState();
}

class _WorkingHoursFormState extends State<WorkingHoursForm> {
  final key = GlobalKey<FormState>();
  late final List<_HourRow> rows = (widget.person['working_hours'] as List)
      .map((h) => _HourRow(
          h['weekday'] as int,
          (h['opens_at'] as String).substring(0, 5),
          (h['closes_at'] as String).substring(0, 5)))
      .toList();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    for (final row in rows) {
      row.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text('Expediente de ${widget.person['name']}'),
          content: SizedBox(
              width: 600,
              child: SingleChildScrollView(
                  child: Form(
                      key: key,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text(
                            'Adicione um turno para cada período de trabalho. Deixe pausas entre os turnos.'),
                        const SizedBox(height: 16),
                        for (final row in rows)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Wrap(
                                  spacing: 10,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    SizedBox(
                                        width: 140,
                                        child: DropdownButtonFormField<int>(
                                            initialValue: row.weekday,
                                            decoration: const InputDecoration(
                                                labelText: 'Dia'),
                                            items: [
                                              for (var day = 0; day < 7; day++)
                                                DropdownMenuItem(
                                                    value: day,
                                                    child: Text(const [
                                                      'Segunda',
                                                      'Terça',
                                                      'Quarta',
                                                      'Quinta',
                                                      'Sexta',
                                                      'Sábado',
                                                      'Domingo'
                                                    ][day]))
                                            ],
                                            onChanged: busy
                                                ? null
                                                : (v) => row.weekday = v!)),
                                    SizedBox(
                                        width: 100,
                                        child: TextFormField(
                                            controller: row.opens,
                                            decoration: const InputDecoration(
                                                labelText: 'Início'),
                                            validator: validTime)),
                                    SizedBox(
                                        width: 100,
                                        child: TextFormField(
                                            controller: row.closes,
                                            decoration: const InputDecoration(
                                                labelText: 'Fim'),
                                            validator: validTime)),
                                    IconButton(
                                        tooltip: 'Remover turno',
                                        onPressed: busy
                                            ? null
                                            : () => setState(() {
                                                  rows.remove(row);
                                                  row.dispose();
                                                }),
                                        icon: const Icon(
                                            Icons.remove_circle_outline))
                                  ])),
                        TextButton.icon(
                            onPressed: busy || rows.length >= 28
                                ? null
                                : () => setState(() =>
                                    rows.add(_HourRow(0, '09:00', '19:00'))),
                            icon: const Icon(Icons.add),
                            label: const Text('Adicionar turno')),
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
                        setState(() {
                          busy = true;
                          error = null;
                        });
                        try {
                          await widget.api.request('PUT',
                              'professionals/${widget.person['id']}/hours/',
                              body: {
                                'hours': rows
                                    .map((h) => {
                                          'weekday': h.weekday,
                                          'opens_at': h.opens.text,
                                          'closes_at': h.closes.text
                                        })
                                    .toList()
                              });
                          if (context.mounted) Navigator.pop(context, true);
                        } catch (e) {
                          if (mounted) {
                            setState(() {
                              busy = false;
                              error = errorMessage(e);
                            });
                          }
                        }
                      },
                child: Text(busy ? 'Salvando…' : 'Salvar expediente'))
          ]);
}
