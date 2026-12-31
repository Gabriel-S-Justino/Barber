import 'dart:async';
import 'package:flutter/material.dart';
import 'package:timezone/timezone.dart' as tz;
import '../../application/session_controller.dart';
import '../../data/api_client.dart';
import '../../ui/remote_widgets.dart';
import '../booking/booking_form.dart';

class AgendaPage extends StatefulWidget {
  const AgendaPage({super.key, required this.session});
  final SessionController session;
  @override
  State<AgendaPage> createState() => _AgendaPageState();
}

class _AgendaPageState extends State<AgendaPage> with WidgetsBindingObserver {
  Timer? refreshTimer;
  late DateTime day;
  late Future<(List<Json>, List<Json>, List<Json>, Json?)> data;
  String? professional;
  tz.Location get zone => tz.getLocation(widget.session.timeZone);
  @override
  void initState() {
    super.initState();
    day = tz.TZDateTime.now(zone);
    WidgetsBinding.instance.addObserver(this);
    refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) load();
    });
    load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) load();
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void load() => setState(() {
        data = read();
      });
  Future<(List<Json>, List<Json>, List<Json>, Json?)> read() async {
    final api = widget.session.tenant;
    final result = await Future.wait<dynamic>([
      api.all('appointments/', query: {
        'start_date': dayKey(day),
        if (professional != null) 'professional': professional!
      }),
      api.all('services/'),
      api.all('professionals/'),
      if (widget.session.isAdmin)
        api.get('reports/summary/', query: {
          'start_date': dayKey(day),
          if (professional != null) 'professional': professional!
        })
      else
        Future.value(null)
    ]);
    return (
      result[0] as List<Json>,
      result[1] as List<Json>,
      result[2] as List<Json>,
      result[3] as Json?
    );
  }

  Future<void> datePicker() async {
    final selected = await showDatePicker(
        context: context,
        initialDate: day,
        firstDate: DateTime(2020),
        lastDate: DateTime.now().add(const Duration(days: 365)));
    if (selected != null && mounted) {
      setState(() {
        day = selected;
        load();
      });
    }
  }

  Future<void> status(Json entry, String status) async {
    const labels = {
      'cancelled': 'Cancelar agendamento',
      'completed': 'Concluir atendimento',
      'no_show': 'Registrar não comparecimento'
    };
    if (!await confirmAction(
        context, labels[status]!, 'Confirma esta alteração na agenda?')) {
      return;
    }
    try {
      await widget.session.tenant
          .post('appointments/${entry['id']}/status/', {'status': status});
      if (mounted) load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> transfer(Json entry, List<Json> professionals) async {
    String? destination;
    String? error;
    bool busy = false;
    final done = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
            builder: (context, update) => AlertDialog(
                    title: const Text('Transferir agendamento'),
                    content: SizedBox(
                        width: 420,
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          const Text(
                              'O serviço e o horário serão mantidos. A disponibilidade será validada ao confirmar.'),
                          const SizedBox(height: 18),
                          DropdownButtonFormField<String>(
                              isExpanded: true,
                              decoration: const InputDecoration(
                                  labelText: 'Novo profissional'),
                              items: professionals
                                  .where((p) =>
                                      p['id'] != entry['professional'] &&
                                      p['active'] == true)
                                  .map((p) => DropdownMenuItem(
                                      value: p['id'] as String,
                                      child: Text(p['name'] as String)))
                                  .toList(),
                              onChanged: busy ? null : (v) => destination = v),
                          if (error != null)
                            Padding(
                                padding: const EdgeInsets.only(top: 16),
                                child: Text(error!))
                        ])),
                    actions: [
                      TextButton(
                          onPressed:
                              busy ? null : () => Navigator.pop(context, false),
                          child: const Text('Voltar')),
                      FilledButton(
                          onPressed: busy
                              ? null
                              : () async {
                                  if (destination == null) {
                                    update(() =>
                                        error = 'Escolha um profissional.');
                                    return;
                                  }
                                  update(() {
                                    busy = true;
                                    error = null;
                                  });
                                  try {
                                    await widget.session.tenant.post(
                                        'appointments/${entry['id']}/transfer/',
                                        {'professional': destination});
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
                          child: Text(busy ? 'Transferindo…' : 'Transferir'))
                    ])));
    if (done == true && mounted) load();
  }

  Future<void> block(List<Json> professionals) async {
    final result = await showDialog<bool>(
        context: context,
        builder: (_) => BlockForm(
            session: widget.session, professionals: professionals, day: day));
    if (result == true && mounted) load();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<
          (List<Json>, List<Json>, List<Json>, Json?)>(
      future: data,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return ErrorPanel(error: snapshot.error!, retry: load);
        }
        if (!snapshot.hasData ||
            snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final (entries, services, professionals, summary) = snapshot.data!;
        return RefreshIndicator(
            onRefresh: () async {
              load();
              await data;
            },
            child: ListView(padding: const EdgeInsets.all(20), children: [
              Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Sua agenda, organizada.',
                        style: Theme.of(context).textTheme.headlineSmall),
                    IconButton(
                        tooltip: 'Atualizar agenda',
                        onPressed: load,
                        icon: const Icon(Icons.refresh)),
                    FilledButton.icon(
                        onPressed: services
                                .where((s) => s['active'] == true)
                                .isEmpty
                            ? null
                            : () async {
                                final now = tz.TZDateTime.now(zone);
                                final latest =
                                    now.add(const Duration(days: 90));
                                final initial = dayKey(day)
                                            .compareTo(dayKey(now)) <
                                        0
                                    ? now
                                    : dayKey(day).compareTo(dayKey(latest)) > 0
                                        ? latest
                                        : day;
                                final result = await showDialog<DateTime>(
                                    context: context,
                                    barrierDismissible: false,
                                    builder: (_) => ApiBookingForm(
                                        session: widget.session,
                                        services: services,
                                        day: initial));
                                if (mounted && result != null) {
                                  day = result;
                                  load();
                                }
                              },
                        icon: const Icon(Icons.add),
                        label: const Text('Novo agendamento')),
                    OutlinedButton.icon(
                        onPressed: () => block(professionals),
                        icon: const Icon(Icons.block),
                        label: const Text('Bloquear horário'))
                  ]),
              const SizedBox(height: 22),
              Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    IconButton(
                        tooltip: 'Dia anterior',
                        onPressed: () {
                          day = DateTime(day.year, day.month, day.day - 1);
                          load();
                        },
                        icon: const Icon(Icons.chevron_left)),
                    OutlinedButton.icon(
                        onPressed: datePicker,
                        icon: const Icon(Icons.calendar_today_outlined),
                        label: Text(shortDate(day))),
                    IconButton(
                        tooltip: 'Próximo dia',
                        onPressed: () {
                          day = DateTime(day.year, day.month, day.day + 1);
                          load();
                        },
                        icon: const Icon(Icons.chevron_right)),
                    Text(widget.session.timeZone),
                    if (widget.session.isAdmin)
                      SizedBox(
                          width: 230,
                          child: DropdownButtonFormField<String>(
                              initialValue: professional,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                  labelText: 'Profissional'),
                              items: [
                                const DropdownMenuItem<String>(
                                    value: null, child: Text('Todos')),
                                ...professionals.map((p) => DropdownMenuItem(
                                    value: p['id'] as String,
                                    child: Text(p['name'] as String)))
                              ],
                              onChanged: (value) {
                                professional = value;
                                load();
                              }))
                  ]),
              if (summary != null)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: LayoutBuilder(builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 760 ? 4 : 2;
                      final width =
                          (constraints.maxWidth - (columns - 1) * 12) / columns;
                      return Wrap(spacing: 12, runSpacing: 12, children: [
                        _metric('Agendamentos', '${summary['appointments']}',
                            width),
                        _metric(
                            'Confirmados', '${summary['confirmed']}', width),
                        _metric('Valor agendado',
                            money(summary['scheduled_amount']), width),
                        _metric('Valor concluído',
                            money(summary['completed_amount']), width),
                      ]);
                    })),
              if (entries.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(36),
                    child:
                        Center(child: Text('Nenhum agendamento nesta data.'))),
              for (final entry in entries)
                Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                        child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                      padding: const EdgeInsets.only(right: 18),
                                      child: Text(
                                          clock(tz.TZDateTime.from(
                                              DateTime.parse(
                                                  entry['starts_at'] as String),
                                              zone)),
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge)),
                                  Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                        Text(
                                            entry['kind'] == 'block'
                                                ? 'Bloqueio de horário'
                                                : entry['customer']['name']
                                                    as String,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium),
                                        const SizedBox(height: 6),
                                        Text(entry['kind'] == 'block'
                                            ? entry['reason'] as String
                                            : '${entry['service_name']} • ${money(entry['price'])}'),
                                        Text(
                                            '${entry['professional_name']} • ${_status(entry['status'] as String)}'),
                                        if (entry['customer'] != null)
                                          Text(entry['customer']['phone']
                                              as String)
                                      ])),
                                  if (entry['status'] == 'confirmed')
                                    PopupMenuButton<String>(
                                        tooltip: 'Ações do agendamento',
                                        onSelected: (value) =>
                                            value == 'transfer'
                                                ? transfer(entry, professionals)
                                                : status(entry, value),
                                        itemBuilder: (_) => [
                                              const PopupMenuItem(
                                                  value: 'cancelled',
                                                  child: Text('Cancelar')),
                                              if (entry['kind'] ==
                                                  'booking') ...[
                                                if (widget.session.isAdmin &&
                                                    DateTime.parse(
                                                            entry['starts_at']
                                                                as String)
                                                        .isAfter(
                                                            DateTime.now()))
                                                  const PopupMenuItem(
                                                      value: 'transfer',
                                                      child:
                                                          Text('Transferir')),
                                                if (!DateTime.parse(
                                                        entry['ends_at']
                                                            as String)
                                                    .isAfter(
                                                        DateTime.now())) ...[
                                                  const PopupMenuItem(
                                                      value: 'completed',
                                                      child: Text('Concluir')),
                                                  const PopupMenuItem(
                                                      value: 'no_show',
                                                      child: Text(
                                                          'Não compareceu'))
                                                ]
                                              ]
                                            ])
                                ]))))
            ]));
      });
  Widget _metric(String title, String value, double width) => SizedBox(
      width: width,
      child: Card(
          child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: 36, child: Text(title, maxLines: 2)),
                    const SizedBox(height: 10),
                    Text(value, style: Theme.of(context).textTheme.titleLarge)
                  ]))));
}

String _status(String status) =>
    const {
      'confirmed': 'Confirmado',
      'cancelled': 'Cancelado',
      'completed': 'Concluído',
      'no_show': 'Não compareceu'
    }[status] ??
    status;

class BlockForm extends StatefulWidget {
  const BlockForm(
      {super.key,
      required this.session,
      required this.professionals,
      required this.day});
  final SessionController session;
  final List<Json> professionals;
  final DateTime day;
  @override
  State<BlockForm> createState() => _BlockFormState();
}

class _BlockFormState extends State<BlockForm> {
  final key = GlobalKey<FormState>();
  final reason = TextEditingController(),
      from = TextEditingController(text: '12:00'),
      to = TextEditingController(text: '13:00');
  String? professional;
  late DateTime day = widget.day;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    reason.dispose();
    from.dispose();
    to.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || !key.currentState!.validate() || professional == null) return;
    setState(() {
      busy = true;
      error = null;
    });
    DateTime instant(String text) {
      final parts = text.split(':').map(int.parse).toList();
      return tz.TZDateTime(tz.getLocation(widget.session.timeZone), day.year,
              day.month, day.day, parts[0], parts[1])
          .toUtc();
    }

    try {
      await widget.session.tenant.post('appointments/blocks/', {
        'professional': professional,
        'starts_at': instant(from.text).toIso8601String(),
        'ends_at': instant(to.text).toIso8601String(),
        'reason': reason.text.trim()
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = errorMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: const Text('Bloquear horário'),
          content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                  child: Form(
                      key: key,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        DropdownButtonFormField<String>(
                            decoration: const InputDecoration(
                                labelText: 'Profissional'),
                            isExpanded: true,
                            items: widget.professionals
                                .map((p) => DropdownMenuItem(
                                    value: p['id'] as String,
                                    child: Text(p['name'] as String)))
                                .toList(),
                            onChanged: (v) => professional = v,
                            validator: (v) => v == null
                                ? 'Selecione um profissional.'
                                : null),
                        const SizedBox(height: 16),
                        OutlinedButton(
                            onPressed: () async {
                              final now = tz.TZDateTime.now(
                                  tz.getLocation(widget.session.timeZone));
                              final selected = await showDatePicker(
                                  context: context,
                                  initialDate: day.isBefore(now) ? now : day,
                                  firstDate:
                                      DateTime(now.year, now.month, now.day),
                                  lastDate: now.add(const Duration(days: 90)));
                              if (selected != null && mounted) {
                                setState(() => day = selected);
                              }
                            },
                            child: Text(shortDate(day))),
                        const SizedBox(height: 16),
                        LabeledField(from, 'Início (HH:MM)',
                            validator: validTime),
                        LabeledField(to, 'Fim (HH:MM)', validator: validTime),
                        LabeledField(reason, 'Motivo', maxLength: 200),
                        if (error != null) Text(error!)
                      ])))),
          actions: [
            TextButton(
                onPressed: busy ? null : () => Navigator.pop(context),
                child: const Text('Voltar')),
            FilledButton(
                onPressed: busy ? null : save,
                child: Text(busy ? 'Salvando…' : 'Bloquear'))
          ]);
}

String? validTime(String? value) =>
    RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(value ?? '')
        ? null
        : 'Use HH:MM.';
