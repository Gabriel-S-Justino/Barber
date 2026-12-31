import 'package:flutter/material.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:uuid/uuid.dart';
import '../../application/session_controller.dart';
import '../../data/api_client.dart';
import '../../ui/remote_widgets.dart';

class ApiBookingForm extends StatefulWidget {
  const ApiBookingForm(
      {super.key,
      required this.session,
      required this.services,
      required this.day});
  final SessionController session;
  final List<Json> services;
  final DateTime day;
  @override
  State<ApiBookingForm> createState() => _ApiBookingFormState();
}

class _ApiBookingFormState extends State<ApiBookingForm> {
  final key = GlobalKey<FormState>();
  final name = TextEditingController(), phone = TextEditingController();
  late DateTime day = widget.day;
  String? serviceId, start, professional;
  List<Json> slots = [];
  bool loading = false, saving = false;
  String? error;
  int generation = 0;
  Json? intention;
  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    generation++;
    super.dispose();
  }

  Future<void> loadSlots() async {
    final mine = ++generation;
    setState(() {
      loading = true;
      slots = [];
      start = null;
      professional = null;
      error = null;
    });
    if (serviceId == null) {
      setState(() => loading = false);
      return;
    }
    try {
      final data = await widget.session.tenant.get('availability/',
          query: {'date': dayKey(day), 'service': serviceId!});
      if (mounted && mine == generation) {
        setState(() => slots =
            (data['slots'] as List).map((e) => Json.from(e as Map)).toList());
      }
    } catch (e) {
      if (mounted && mine == generation) {
        setState(() => error = errorMessage(e));
      }
    } finally {
      if (mounted && mine == generation) setState(() => loading = false);
    }
  }

  Future<void> pickDate() async {
    final now = tz.TZDateTime.now(tz.getLocation(widget.session.timeZone));
    final selected = await showDatePicker(
        context: context,
        initialDate: day,
        firstDate: DateTime(now.year, now.month, now.day),
        lastDate: DateTime(now.year, now.month, now.day)
            .add(const Duration(days: 90)));
    if (selected == null || !mounted) return;
    setState(() => day = selected);
    await loadSlots();
  }

  Future<void> save() async {
    if (saving ||
        !key.currentState!.validate() ||
        start == null ||
        professional == null ||
        serviceId == null) {
      if (mounted && !saving && (start == null || professional == null)) {
        setState(() => error = 'Selecione serviço, horário e profissional.');
      }
      return;
    }
    intention ??= {
      'customer_name': name.text.trim(),
      'customer_phone': phone.text.trim(),
      'professional': professional,
      'service': serviceId,
      'starts_at': start,
      'idempotency_key': const Uuid().v4()
    };
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.session.tenant.post('appointments/', intention);
      if (mounted) Navigator.pop(context, day);
    } catch (e) {
      if (mounted) {
        if (e is ApiException &&
            !e.uncertain &&
            e.status != null &&
            e.status! >= 400 &&
            e.status! < 500) {
          intention = null;
          if (e.status == 409) await loadSlots();
        }
        if (mounted) setState(() => error = errorMessage(e));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final frozen = intention != null || saving;
    final zone = tz.getLocation(widget.session.timeZone);
    final choices = slots
            .where((e) => e['starts_at'] == start)
            .firstOrNull?['professionals'] as List? ??
        [];
    return AlertDialog(
        title: const Text('Novo agendamento'),
        content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
                child: Form(
                    key: key,
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          IgnorePointer(
                              ignoring: frozen,
                              child: Column(
                                children: [
                                  LabeledField(name, 'Nome do cliente',
                                      maxLength: 80),
                                  LabeledField(
                                      phone, 'Telefone com código do país',
                                      type: TextInputType.phone,
                                      validator: (v) => RegExp(
                                                  r'^\+[1-9]\d{7,14}$')
                                              .hasMatch(v?.trim() ?? '')
                                          ? null
                                          : 'Use +55 e o DDD/número, sem espaços.'),
                                  DropdownButtonFormField<String>(
                                      initialValue: serviceId,
                                      isExpanded: true,
                                      decoration: const InputDecoration(
                                          labelText: 'Serviço'),
                                      items: widget.services
                                          .where((s) => s['active'] == true)
                                          .map((s) => DropdownMenuItem(
                                              value: s['id'] as String,
                                              child: Text(
                                                  '${s['name']} • ${money(s['price'])}',
                                                  overflow:
                                                      TextOverflow.ellipsis)))
                                          .toList(),
                                      onChanged: (value) {
                                        setState(() => serviceId = value);
                                        loadSlots();
                                      }),
                                  const SizedBox(height: 16),
                                  OutlinedButton.icon(
                                      onPressed: pickDate,
                                      icon: const Icon(
                                          Icons.calendar_today_outlined),
                                      label: Text(shortDate(day))),
                                  const SizedBox(height: 16),
                                  if (loading)
                                    const LinearProgressIndicator()
                                  else ...[
                                    DropdownButtonFormField<String>(
                                        key:
                                            ValueKey('time:$generation:$start'),
                                        initialValue: start,
                                        isExpanded: true,
                                        decoration: const InputDecoration(
                                            labelText: 'Horário'),
                                        items: slots
                                            .map((s) => DropdownMenuItem(
                                                value: s['starts_at'] as String,
                                                child: Text(clock(
                                                    tz.TZDateTime.from(
                                                        DateTime.parse(
                                                            s['starts_at']
                                                                as String),
                                                        zone)))))
                                            .toList(),
                                        onChanged: (v) => setState(() {
                                              start = v;
                                              professional = null;
                                            })),
                                    const SizedBox(height: 16),
                                    DropdownButtonFormField<String>(
                                        key: ValueKey(
                                            'professional:$start:$professional'),
                                        initialValue: professional,
                                        isExpanded: true,
                                        decoration: const InputDecoration(
                                            labelText:
                                                'Profissional disponível'),
                                        items: choices
                                            .map((p) => DropdownMenuItem(
                                                value: p['id'] as String,
                                                child:
                                                    Text(p['name'] as String)))
                                            .toList(),
                                        onChanged: (v) =>
                                            setState(() => professional = v)),
                                    if (serviceId != null && slots.isEmpty)
                                      const Padding(
                                          padding: EdgeInsets.all(12),
                                          child: Text(
                                              'Nenhum horário disponível nesta data.')),
                                  ]
                                ],
                              )),
                          if (intention != null && !saving)
                            const Padding(
                                padding: EdgeInsets.only(top: 14),
                                child: Text(
                                    'A resposta não chegou. Repita a confirmação com os mesmos dados. Fechar esta tela não cancela uma reserva que já tenha sido confirmada.')),
                          if (error != null)
                            Padding(
                                padding: const EdgeInsets.only(top: 14),
                                child: Text(error!,
                                    style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .error))),
                        ])))),
        actions: [
          TextButton(
              onPressed: saving ? null : () => Navigator.pop(context),
              child: const Text('Fechar')),
          FilledButton(
              key: const Key('confirm-booking'),
              onPressed: saving || loading ? null : save,
              child: Text(saving
                  ? 'Confirmando…'
                  : intention != null
                      ? 'Repetir confirmação'
                      : 'Confirmar agendamento'))
        ]);
  }
}
