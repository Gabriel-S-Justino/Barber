import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../ui/theme_toggle.dart';

import '../domain/scheduling.dart';
import '../domain/access.dart';
import '../features/auth/login_screen.dart';
import '../ui/brand_theme.dart';
import '../features/scheduling/transfer_booking_dialog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SharedPreferences? preferences;
  try {
    preferences = await SharedPreferences.getInstance();
  } catch (_) {/* Session-only fallback when local storage is unavailable. */}
  runApp(DemoBarberApp(preferences: preferences));
}

String hour(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
String date(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
const weekdays = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

class DemoBarberApp extends StatefulWidget {
  const DemoBarberApp({super.key, this.preferences});
  final SharedPreferences? preferences;
  static const themePreferenceKey = 'barber.dark_theme';
  @override
  State<DemoBarberApp> createState() => _DemoBarberAppState();
}

class _DemoBarberAppState extends State<DemoBarberApp> {
  late ThemeMode mode;
  late final dark = buildBrandTheme();
  late final light = buildBrandTheme(brightness: Brightness.light);
  Future<void> pendingSave = Future<void>.value();
  @override
  void initState() {
    super.initState();
    mode =
        (widget.preferences?.getBool(DemoBarberApp.themePreferenceKey) ?? true)
            ? ThemeMode.dark
            : ThemeMode.light;
  }

  void toggleTheme() {
    final nextDark = mode != ThemeMode.dark;
    setState(() => mode = nextDark ? ThemeMode.dark : ThemeMode.light);
    final preferences = widget.preferences;
    if (preferences != null) {
      pendingSave = pendingSave.then((_) async {
        await preferences.setBool(DemoBarberApp.themePreferenceKey, nextDark);
      }).catchError((Object _) {});
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Barbearia • Agenda',
        debugShowCheckedModeBanner: false,
        theme: light,
        darkTheme: dark,
        themeMode: mode,
        themeAnimationDuration: Duration.zero,
        builder: (context, child) => ThemeControl(
            isDark: mode == ThemeMode.dark,
            onToggle: toggleTheme,
            child: child ?? SizedBox.shrink()),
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
              color: context.brandColors.sidebar,
              padding: EdgeInsets.all(24),
              child: Material(
                  color: context.brandColors.sidebar,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: 20),
                      Icon(
                        Icons.content_cut,
                        color: context.brandColors.gold,
                        size: 34,
                      ),
                      SizedBox(height: 14),
                      Text(
                        'BARBEARIA',
                        style: TextStyle(
                          color: context.brandColors.text,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2,
                        ),
                      ),
                      Text(
                        'GESTÃO & ESTILO',
                        style: TextStyle(
                          color: context.brandColors.textMuted,
                          fontSize: 10,
                          letterSpacing: 3,
                        ),
                      ),
                      SizedBox(height: 54),
                      for (final item in [
                        (Icons.calendar_today_outlined, 'Agenda'),
                        (Icons.people_outline, 'Profissionais'),
                        (Icons.content_cut, 'Serviços'),
                      ]
                          .indexed
                          .where((item) => widget.user.isAdmin || item.$1 != 1))
                        Padding(
                          padding: EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            tileColor: section == item.$1
                                ? context.brandColors.goldSurface
                                : null,
                            leading: Icon(
                              item.$2.$1,
                              color: section == item.$1
                                  ? context.brandColors.text
                                  : context.brandColors.textMuted,
                              size: 20,
                            ),
                            title: Text(
                              item.$2.$2,
                              style: TextStyle(
                                color: section == item.$1
                                    ? context.brandColors.text
                                    : context.brandColors.textMuted,
                                fontSize: 14,
                              ),
                            ),
                            onTap: () => setState(() => section = item.$1),
                          ),
                        ),
                      Spacer(),
                      Divider(color: context.brandColors.line),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: context.brandColors.gold,
                          child: Text('B',
                              style: TextStyle(
                                  color: context.brandColors.background)),
                        ),
                        title: Text(
                          'Minha barbearia',
                          style: TextStyle(
                              color: context.brandColors.text, fontSize: 13),
                        ),
                        subtitle: Text(
                          'Painel de demonstração',
                          style: TextStyle(
                              color: context.brandColors.textMuted,
                              fontSize: 10),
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
                        if (wide)
                          Icon(
                            Icons.storefront_outlined,
                            color: context.brandColors.textMuted,
                            size: 20,
                          ),
                        if (wide) SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Minha barbearia',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                TextStyle(color: context.brandColors.textMuted),
                          ),
                        ),
                        Container(
                          constraints: BoxConstraints(
                              maxWidth: wide
                                  ? 200
                                  : (MediaQuery.sizeOf(context).width < 360
                                      ? 110
                                      : 140)),
                          padding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: context.brandColors.goldSurface,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${widget.user.roleLabel} • demonstração',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: context.brandColors.gold,
                            ),
                          ),
                        ),
                        ThemeToggleButton(),
                        IconButton(
                          tooltip: 'Sair da demonstração',
                          onPressed: widget.onSignOut,
                          icon: Icon(Icons.logout,
                              color: context.brandColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1),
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
                                    style: TextStyle(
                                      fontSize: 30,
                                      fontWeight: FontWeight.w700,
                                      color: context.brandColors.text,
                                      letterSpacing: -1,
                                    ),
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    [
                                      'Acompanhe os horários e cuide do que você faz de melhor.',
                                      'Consulte a equipe e a disponibilidade de cada profissional.',
                                      'Serviços, duração e valores da sua barbearia.',
                                    ][section],
                                    style: TextStyle(
                                      color: context.brandColors.textMuted,
                                      height: 1.5,
                                    ),
                                  ),
                                ],
                              ),
                              FilledButton.icon(
                                onPressed: newBooking,
                                icon: Icon(Icons.add, size: 18),
                                label: Text('Novo agendamento'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: context.brandColors.gold,
                                  padding: EdgeInsets.all(20),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 30),
                          if (section == 0)
                            ...agenda()
                          else if (section == 1)
                            ...professionals()
                          else
                            ...services(),
                          SizedBox(height: 28),
                          Container(
                            padding: EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              color: context.brandColors.surfaceRaised,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.chat_outlined,
                                    color: context.brandColors.gold),
                                SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Do WhatsApp direto para a agenda',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: context.brandColors.text,
                                        ),
                                      ),
                                      SizedBox(height: 6),
                                      Text(
                                        'Experimente o fluxo: serviço, data, horário, profissional e confirmação. A conexão com o WhatsApp Business ainda não está ativa.',
                                        style: TextStyle(
                                          color: context.brandColors.textMuted,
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
                NavigationDestination(
                  icon: Icon(Icons.calendar_today_outlined),
                  label: 'Agenda',
                ),
                if (widget.user.isAdmin)
                  NavigationDestination(
                    icon: Icon(Icons.people_outline),
                    label: 'Equipe',
                  ),
                NavigationDestination(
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
      SizedBox(height: 30),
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
            icon: Icon(Icons.calendar_today_outlined, size: 17),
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
                  underline: SizedBox.shrink(),
                  items: [
                    DropdownMenuItem(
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
                style: TextStyle(color: context.brandColors.gold)),
          TextButton(
            onPressed: () =>
                setState(() => day = DateUtils.dateOnly(DateTime.now())),
            child: Text('Hoje'),
          ),
        ],
      ),
      SizedBox(height: 16),
      panel(
        Column(
          children: [
            Padding(
              padding: EdgeInsets.all(22),
              child: Row(
                children: [
                  Expanded(
                      child: Text(
                    'Agendamentos do dia',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 17,
                      color: context.brandColors.text,
                    ),
                  )),
                ],
              ),
            ),
            Divider(height: 1),
            if (bookings.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(
                  vertical: 54,
                  horizontal: 24,
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.event_available_outlined,
                      size: 44,
                      color: context.brandColors.textMuted,
                    ),
                    SizedBox(height: 16),
                    Text(
                      'Uma agenda pronta para começar',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: context.brandColors.text,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Nenhum agendamento para esta data e profissional.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.brandColors.textMuted),
                    ),
                    SizedBox(height: 20),
                    TextButton.icon(
                      onPressed: newBooking,
                      icon: Icon(Icons.add),
                      label: Text('Simular um agendamento'),
                    ),
                  ],
                ),
              ),
            ...bookings.map(
              (b) => ListTile(
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 12,
                ),
                leading: Text(
                  hour(b.start),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: context.brandColors.gold,
                  ),
                ),
                title: Text(
                  b.customer,
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${b.service.name} • ${b.barber.name}\n${b.service.minutes} min • ${b.source} • ${b.status == BookingStatus.confirmed ? 'Confirmado' : 'Cancelado'}',
                ),
                isThreeLine: true,
                trailing: b.status == BookingStatus.confirmed
                    ? PopupMenuButton<String>(
                        tooltip: 'Ações do agendamento',
                        icon: Icon(Icons.more_vert, size: 20),
                        itemBuilder: (_) => [
                          if (widget.user.isAdmin)
                            PopupMenuItem(
                                value: 'transfer',
                                child: Text('Transferir agendamento')),
                          PopupMenuItem(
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
                              title: Text('Cancelar agendamento?'),
                              content: Text(
                                '${b.customer} • ${date(b.start)} às ${hour(b.start)}',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(c, false),
                                  child: Text('Voltar'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(c, true),
                                  child: Text('Cancelar agendamento'),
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
            padding: EdgeInsets.all(22),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                            color: context.brandColors.textMuted, fontSize: 13),
                      ),
                      SizedBox(height: 12),
                      Text(
                        value,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          color: context.brandColors.text,
                        ),
                      ),
                    ],
                  ),
                ),
                CircleAvatar(
                  backgroundColor: context.brandColors.goldSurface,
                  child: Icon(icon, color: context.brandColors.gold, size: 21),
                ),
              ],
            ),
          ),
        ),
      );

  List<Widget> professionals() => schedule.professionals
      .map(
        (b) => Padding(
          padding: EdgeInsets.only(bottom: 14),
          child: panel(
            ListTile(
              contentPadding: EdgeInsets.all(20),
              leading: CircleAvatar(
                backgroundColor: context.brandColors.goldSurface,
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
                child: Text('Ver agenda'),
              ),
            ),
          ),
        ),
      )
      .toList();
  List<Widget> services() => Schedule.services
      .map(
        (s) => Padding(
          padding: EdgeInsets.only(bottom: 14),
          child: panel(
            ListTile(
              contentPadding: EdgeInsets.all(20),
              leading: Icon(Icons.content_cut, color: context.brandColors.gold),
              title: Text(s.name),
              subtitle: Text('${s.minutes} minutos'),
              trailing: Text(
                'R\$ ${s.price},00',
                style: TextStyle(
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

Widget panel(Widget child) => Builder(
    builder: (context) => Material(
          color: context.brandColors.surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: context.brandColors.line)),
          clipBehavior: Clip.antiAlias,
          child: child,
        ));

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
        constraints: BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(Icons.chat_outlined, color: context.brandColors.gold),
                  SizedBox(width: 10),
                  Expanded(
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
                    icon: Icon(Icons.close),
                  ),
                ],
              ),
              SizedBox(height: 8),
              Text(
                'Simulação local • nenhuma mensagem será enviada',
                style: TextStyle(
                    color: context.brandColors.textMuted, fontSize: 12),
              ),
              SizedBox(height: 24),
              if (result != null) ...[
                Icon(Icons.check_circle_outline,
                    size: 48, color: context.brandColors.gold),
                SizedBox(height: 16),
                Text(
                  'Agendamento confirmado!',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 12),
                Text(
                  '${result!.customer}, seu horário foi reservado.\n\n${result!.service.name}\n${date(result!.start)}/${result!.start.year} às ${hour(result!.start)}\nProfissional: ${result!.barber.name}\nValor: R\$ ${result!.service.price},00',
                  style: TextStyle(height: 1.7),
                ),
                SizedBox(height: 24),
                FilledButton(
                  onPressed: () => Navigator.pop(context, result),
                  child: Text('Voltar à agenda'),
                ),
              ] else ...[
                TextField(
                  controller: customer,
                  maxLength: 80,
                  decoration: InputDecoration(
                    labelText: 'Nome do cliente',
                  ),
                ),
                SizedBox(height: 12),
                DropdownButtonFormField<Service>(
                  initialValue: service,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: '1. Serviço'),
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
                SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () async {
                    final now = DateUtils.dateOnly(DateTime.now());
                    final selected = await showDatePicker(
                      context: context,
                      initialDate: day.isBefore(now) ? now : day,
                      firstDate: now,
                      lastDate: now.add(Duration(days: 90)),
                    );
                    if (selected != null) {
                      setState(() {
                        day = selected;
                        start = null;
                        barber = null;
                      });
                    }
                  },
                  icon: Icon(Icons.calendar_today_outlined),
                  label: Text('2. Data: ${date(day)}/${day.year}'),
                ),
                SizedBox(height: 16),
                Text(
                  '3. Horários disponíveis',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                SizedBox(height: 8),
                if (slots.isEmpty)
                  Text(
                    'Não há horários nesta data. Escolha outro dia.',
                    style: TextStyle(color: context.brandColors.textMuted),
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
                  SizedBox(height: 20),
                  Text(
                    '4. Profissional disponível',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  SizedBox(height: 8),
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
                    padding: EdgeInsets.only(top: 16),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                SizedBox(height: 24),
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
                    icon: Icon(Icons.check),
                    label: Text('Confirmar agendamento'),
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
