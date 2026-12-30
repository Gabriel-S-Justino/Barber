import 'package:flutter/material.dart';

import 'domain/scheduling.dart';
import 'domain/access.dart';
import 'features/auth/login_screen.dart';
import 'ui/brand_theme.dart';
import 'features/scheduling/transfer_booking_dialog.dart';

void main() => runApp(const BarberApp());

String hour(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
String date(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
const weekdays = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

class BarberApp extends StatelessWidget {
  const BarberApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Barbearia • Agenda',
        debugShowCheckedModeBanner: false,
        theme: buildBrandTheme(),
        home: const DemoSession(),
      );
}

class DemoSession extends StatefulWidget {
  const DemoSession({super.key});
  @override
  State<DemoSession> createState() => _DemoSessionState();
}

class _DemoSessionState extends State<DemoSession> {
  AppUser? user;
  @override
  Widget build(BuildContext context) => user != null
      ? Dashboard(user: user!, onSignOut: () => setState(() => user = null))
      : LoginScreen(onDemoLogin: (account) => setState(() => user = account));
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key, required this.user, this.onSignOut});
  final AppUser user;
  final VoidCallback? onSignOut;
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  late final schedule = AuthorizedSchedule(Schedule(), widget.user);
  DateTime day = DateUtils.dateOnly(DateTime.now());
  String? barberId;
  int section = 0;

  Future<void> newBooking() async {
    final booking = await showDialog<Booking>(
      context: context,
      builder: (_) => BookingDialog(schedule: schedule),
    );
    if (mounted) {
      setState(() {
        if (booking != null) {
          day = DateUtils.dateOnly(booking.start);
          barberId = null;
          section = 0;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    return Scaffold(
      body: Row(
        children: [
          if (wide)
            Container(
              width: 230,
              color: BrandColors.sidebar,
              padding: const EdgeInsets.all(24),
              child: Material(
                  color: BrandColors.sidebar,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 20),
                      const Icon(
                        Icons.content_cut,
                        color: BrandColors.gold,
                        size: 34,
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'BARBEARIA',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2,
                        ),
                      ),
                      const Text(
                        'GESTÃO & ESTILO',
                        style: TextStyle(
                          color: BrandColors.textMuted,
                          fontSize: 10,
                          letterSpacing: 3,
                        ),
                      ),
                      const SizedBox(height: 54),
                      for (final item in [
                        (Icons.calendar_today_outlined, 'Agenda'),
                        (Icons.people_outline, 'Profissionais'),
                        (Icons.content_cut, 'Serviços'),
                      ]
                          .indexed
                          .where((item) => widget.user.isAdmin || item.$1 != 1))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            tileColor: section == item.$1
                                ? BrandColors.goldSurface
                                : null,
                            leading: Icon(
                              item.$2.$1,
                              color: section == item.$1
                                  ? Colors.white
                                  : BrandColors.textMuted,
                              size: 20,
                            ),
                            title: Text(
                              item.$2.$2,
                              style: TextStyle(
                                color: section == item.$1
                                    ? Colors.white
                                    : BrandColors.textMuted,
                                fontSize: 14,
                              ),
                            ),
                            onTap: () => setState(() => section = item.$1),
                          ),
                        ),
                      const Spacer(),
                      const Divider(color: BrandColors.line),
                      const ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: BrandColors.gold,
                          child: Text('B',
                              style: TextStyle(color: BrandColors.background)),
                        ),
                        title: Text(
                          'Minha barbearia',
                          style: TextStyle(color: Colors.white, fontSize: 13),
                        ),
                        subtitle: Text(
                          'Painel de demonstração',
                          style: TextStyle(
                              color: BrandColors.textMuted, fontSize: 10),
                        ),
                      ),
                    ],
                  )),
            ),
          Expanded(
            child: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: wide ? 36 : 20,
                      vertical: 22,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.storefront_outlined,
                          color: BrandColors.textMuted,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Minha barbearia',
                            style: TextStyle(color: BrandColors.textMuted),
                          ),
                        ),
                        Container(
                          constraints: const BoxConstraints(maxWidth: 200),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: BrandColors.goldSurface,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${widget.user.roleLabel} • demonstração',
                            style: const TextStyle(
                              fontSize: 11,
                              color: BrandColors.gold,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Sair da demonstração',
                          onPressed: widget.onSignOut,
                          icon: const Icon(Icons.logout,
                              color: BrandColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.all(wide ? 36 : 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 24,
                            runSpacing: 16,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    [
                                      'Sua agenda, organizada.',
                                      'Quem faz acontecer.',
                                      'Cuidado em cada detalhe.',
                                    ][section],
                                    style: const TextStyle(
                                      fontSize: 30,
                                      fontWeight: FontWeight.w700,
                                      color: BrandColors.text,
                                      letterSpacing: -1,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    [
                                      'Acompanhe os horários e cuide do que você faz de melhor.',
                                      'Consulte a equipe e a disponibilidade de cada profissional.',
                                      'Serviços, duração e valores da sua barbearia.',
                                    ][section],
                                    style: const TextStyle(
                                      color: BrandColors.textMuted,
                                      height: 1.5,
                                    ),
                                  ),
                                ],
                              ),
                              FilledButton.icon(
                                onPressed: newBooking,
                                icon: const Icon(Icons.add, size: 18),
                                label: const Text('Novo agendamento'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: BrandColors.gold,
                                  padding: const EdgeInsets.all(20),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 30),
                          if (section == 0)
                            ...agenda()
                          else if (section == 1)
                            ...professionals()
                          else
                            ...services(),
                          const SizedBox(height: 28),
                          Container(
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              color: BrandColors.surfaceRaised,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.chat_outlined,
                                    color: BrandColors.gold),
                                const SizedBox(width: 16),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Do WhatsApp direto para a agenda',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: BrandColors.text,
                                        ),
                                      ),
                                      SizedBox(height: 6),
                                      Text(
                                        'Experimente o fluxo: serviço, data, horário, profissional e confirmação. A conexão com o WhatsApp Business ainda não está ativa.',
                                        style: TextStyle(
                                          color: BrandColors.textMuted,
                                          height: 1.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex:
                  widget.user.isAdmin ? section : (section == 2 ? 1 : 0),
              onDestinationSelected: (i) => setState(
                  () => section = widget.user.isAdmin ? i : (i == 1 ? 2 : 0)),
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.calendar_today_outlined),
                  label: 'Agenda',
                ),
                if (widget.user.isAdmin)
                  const NavigationDestination(
                    icon: Icon(Icons.people_outline),
                    label: 'Equipe',
                  ),
                const NavigationDestination(
                  icon: Icon(Icons.content_cut),
                  label: 'Serviços',
                ),
              ],
            ),
    );
  }

  List<Widget> agenda() {
    final bookings = schedule.bookings
        .where(
          (b) =>
              DateUtils.isSameDay(b.start, day) &&
              (barberId == null || b.barber.id == barberId),
        )
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final active =
        bookings.where((b) => b.status == BookingStatus.confirmed).toList();
    return [
      LayoutBuilder(
        builder: (context, c) => Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            metric(
              'Agendamentos',
              '${active.length}',
              Icons.calendar_month_outlined,
              c.maxWidth,
            ),
            if (widget.user.isAdmin)
              metric(
                'Receita agendada',
                'R\$ ${active.fold<int>(0, (s, b) => s + b.service.price)},00',
                Icons.payments_outlined,
                c.maxWidth,
              ),
            metric(
              'Via WhatsApp',
              '${active.where((b) => b.source == 'WhatsApp').length}',
              Icons.chat_bubble_outline,
              c.maxWidth,
            ),
          ],
        ),
      ),
      const SizedBox(height: 30),
      Wrap(
        spacing: 14,
        runSpacing: 14,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton.icon(
            onPressed: () async {
              final selected = await showDatePicker(
                context: context,
                initialDate: day,
                firstDate: DateTime(2020),
                lastDate: DateTime(2100),
              );
              if (selected != null) setState(() => day = selected);
            },
            icon: const Icon(Icons.calendar_today_outlined, size: 17),
            label: Text(
              '${weekdays[day.weekday - 1]}, ${date(day)}/${day.year}',
            ),
          ),
          if (widget.user.isAdmin)
            SizedBox(
                width: 280,
                child: DropdownButton<String?>(
                  isExpanded: true,
                  value: barberId,
                  underline: const SizedBox.shrink(),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Todos os profissionais'),
                    ),
                    ...schedule.professionals.map(
                      (b) => DropdownMenuItem(value: b.id, child: Text(b.name)),
                    ),
                  ],
                  onChanged: (id) => setState(() => barberId = id),
                )),
          if (!widget.user.isAdmin)
            Text('Minha agenda • ${widget.user.name}',
                style: const TextStyle(color: BrandColors.gold)),
          TextButton(
            onPressed: () =>
                setState(() => day = DateUtils.dateOnly(DateTime.now())),
            child: const Text('Hoje'),
          ),
        ],
      ),
      const SizedBox(height: 16),
      panel(
        Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(22),
              child: Row(
                children: [
                  Expanded(
                      child: Text(
                    'Agendamentos do dia',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 17,
                      color: BrandColors.text,
                    ),
                  )),
                ],
              ),
            ),
            const Divider(height: 1),
            if (bookings.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 54,
                  horizontal: 24,
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.event_available_outlined,
                      size: 44,
                      color: BrandColors.textMuted,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Uma agenda pronta para começar',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: BrandColors.text,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Nenhum agendamento para esta data e profissional.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: BrandColors.textMuted),
                    ),
                    const SizedBox(height: 20),
                    TextButton.icon(
                      onPressed: newBooking,
                      icon: const Icon(Icons.add),
                      label: const Text('Simular um agendamento'),
                    ),
                  ],
                ),
              ),
            ...bookings.map(
              (b) => ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 12,
                ),
                leading: Text(
                  hour(b.start),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: BrandColors.gold,
                  ),
                ),
                title: Text(
                  b.customer,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${b.service.name} • ${b.barber.name}\n${b.service.minutes} min • ${b.source} • ${b.status == BookingStatus.confirmed ? 'Confirmado' : 'Cancelado'}',
                ),
                isThreeLine: true,
                trailing: b.status == BookingStatus.confirmed
                    ? PopupMenuButton<String>(
                        tooltip: 'Ações do agendamento',
                        icon: const Icon(Icons.more_vert, size: 20),
                        itemBuilder: (_) => [
                          if (widget.user.isAdmin)
                            const PopupMenuItem(
                                value: 'transfer',
                                child: Text('Transferir agendamento')),
                          const PopupMenuItem(
                              value: 'cancel',
                              child: Text('Cancelar agendamento')),
                        ],
                        onSelected: (action) async {
                          if (action == 'transfer') {
                            final transferred = await showDialog<bool>(
                                context: context,
                                builder: (_) => TransferBookingDialog(
                                    schedule: schedule, booking: b));
                            if (!mounted) return;
                            if (transferred == true) {
                              setState(() => barberId = null);
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                  content: Text(
                                      'Agendamento transferido para ${b.barber.name}.')));
                            }
                            return;
                          }
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: const Text('Cancelar agendamento?'),
                              content: Text(
                                '${b.customer} • ${date(b.start)} às ${hour(b.start)}',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(c, false),
                                  child: const Text('Voltar'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(c, true),
                                  child: const Text('Cancelar agendamento'),
                                ),
                              ],
                            ),
                          );
                          if (confirmed == true && mounted) {
                            setState(() => schedule.cancel(b));
                          }
                        },
                      )
                    : null,
              ),
            ),
          ],
        ),
      ),
    ];
  }

  Widget metric(String label, String value, IconData icon, double width) =>
      SizedBox(
        width: width >= 750 ? (width - 28) / 3 : width,
        child: panel(
          Padding(
            padding: const EdgeInsets.all(22),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                            color: BrandColors.textMuted, fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        value,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          color: BrandColors.text,
                        ),
                      ),
                    ],
                  ),
                ),
                CircleAvatar(
                  backgroundColor: BrandColors.goldSurface,
                  child: Icon(icon, color: BrandColors.gold, size: 21),
                ),
              ],
            ),
          ),
        ),
      );

  List<Widget> professionals() => schedule.professionals
      .map(
        (b) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: panel(
            ListTile(
              contentPadding: const EdgeInsets.all(20),
              leading: CircleAvatar(
                backgroundColor: BrandColors.goldSurface,
                child: Text(b.name[0]),
              ),
              title: Text(b.name),
              subtitle: Text('${b.specialty}\nSegunda a sábado • 09:00–19:00'),
              isThreeLine: true,
              trailing: TextButton(
                onPressed: () => setState(() {
                  barberId = b.id;
                  section = 0;
                }),
                child: const Text('Ver agenda'),
              ),
            ),
          ),
        ),
      )
      .toList();
  List<Widget> services() => Schedule.services
      .map(
        (s) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: panel(
            ListTile(
              contentPadding: const EdgeInsets.all(20),
              leading: const Icon(Icons.content_cut, color: BrandColors.gold),
              title: Text(s.name),
              subtitle: Text('${s.minutes} minutos'),
              trailing: Text(
                'R\$ ${s.price},00',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
              ),
            ),
          ),
        ),
      )
      .toList();
}

Widget panel(Widget child) => Material(
      color: BrandColors.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: BrandColors.line)),
      clipBehavior: Clip.antiAlias,
      child: child,
    );

class BookingDialog extends StatefulWidget {
  const BookingDialog({super.key, required this.schedule});
  final AuthorizedSchedule schedule;
  @override
  State<BookingDialog> createState() => _BookingDialogState();
}

class _BookingDialogState extends State<BookingDialog> {
  final customer = TextEditingController();
  final requestId = DateTime.now().microsecondsSinceEpoch.toString();
  Service service = Schedule.services.first;
  DateTime day = DateUtils.dateOnly(DateTime.now());
  DateTime? start;
  Barber? barber;
  Booking? result;
  String? error;
  @override
  void dispose() {
    customer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slots = widget.schedule.slots(day, service);
    final available = start == null
        ? <Barber>[]
        : widget.schedule.professionals
            .where((b) => widget.schedule.available(b, service, start!))
            .toList();
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.chat_outlined, color: BrandColors.gold),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Agendar pelo WhatsApp',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context, result),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Simulação local • nenhuma mensagem será enviada',
                style: TextStyle(color: BrandColors.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 24),
              if (result != null) ...[
                const Icon(Icons.check_circle_outline,
                    size: 48, color: BrandColors.gold),
                const SizedBox(height: 16),
                const Text(
                  'Agendamento confirmado!',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Text(
                  '${result!.customer}, seu horário foi reservado.\n\n${result!.service.name}\n${date(result!.start)}/${result!.start.year} às ${hour(result!.start)}\nProfissional: ${result!.barber.name}\nValor: R\$ ${result!.service.price},00',
                  style: const TextStyle(height: 1.7),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => Navigator.pop(context, result),
                  child: const Text('Voltar à agenda'),
                ),
              ] else ...[
                TextField(
                  controller: customer,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    labelText: 'Nome do cliente',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<Service>(
                  initialValue: service,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: '1. Serviço'),
                  items: Schedule.services
                      .map(
                        (s) => DropdownMenuItem(
                          value: s,
                          child: Text(
                            '${s.name} • ${s.minutes} min • R\$ ${s.price}',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (s) => setState(() {
                    service = s!;
                    start = null;
                    barber = null;
                  }),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () async {
                    final now = DateUtils.dateOnly(DateTime.now());
                    final selected = await showDatePicker(
                      context: context,
                      initialDate: day.isBefore(now) ? now : day,
                      firstDate: now,
                      lastDate: now.add(const Duration(days: 90)),
                    );
                    if (selected != null) {
                      setState(() {
                        day = selected;
                        start = null;
                        barber = null;
                      });
                    }
                  },
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text('2. Data: ${date(day)}/${day.year}'),
                ),
                const SizedBox(height: 16),
                const Text(
                  '3. Horários disponíveis',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                if (slots.isEmpty)
                  const Text(
                    'Não há horários nesta data. Escolha outro dia.',
                    style: TextStyle(color: BrandColors.textMuted),
                  ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: slots
                      .map(
                        (s) => ChoiceChip(
                          label: Text(hour(s)),
                          selected: s == start,
                          onSelected: (_) => setState(() {
                            start = s;
                            barber = null;
                          }),
                        ),
                      )
                      .toList(),
                ),
                if (start != null) ...[
                  const SizedBox(height: 20),
                  const Text(
                    '4. Profissional disponível',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: available
                        .map(
                          (b) => ChoiceChip(
                            label: Text(b.name),
                            selected: barber == b,
                            onSelected: (_) => setState(() => barber = b),
                          ),
                        )
                        .toList(),
                  ),
                ],
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: start == null || barber == null
                        ? null
                        : () {
                            try {
                              final booking = widget.schedule.confirm(
                                requestId: requestId,
                                customer: customer.text,
                                barber: barber!,
                                service: service,
                                start: start!,
                              );
                              setState(() {
                                result = booking;
                                error = null;
                              });
                            } on ArgumentError catch (e) {
                              setState(() => error = e.message.toString());
                            } on StateError catch (e) {
                              setState(() {
                                error = e.message;
                                start = null;
                                barber = null;
                              });
                            }
                          },
                    icon: const Icon(Icons.check),
                    label: const Text('Confirmar agendamento'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
