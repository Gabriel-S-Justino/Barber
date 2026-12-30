import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:barbearia/domain/access.dart';
import 'package:barbearia/domain/scheduling.dart';
import 'package:barbearia/features/scheduling/transfer_booking_dialog.dart';

void main() {
  late Schedule raw;
  late AuthorizedSchedule admin;
  final start = DateTime(2030, 1, 7, 10);
  final service = Schedule.services.first;
  final first = Schedule.barbers[0];
  final second = Schedule.barbers[1];
  Booking reserve({String id = 'a', Barber? barber, DateTime? at}) =>
      admin.confirm(
          requestId: id,
          customer: 'Cliente $id',
          barber: barber ?? first,
          service: service,
          start: at ?? start);
  setUp(() {
    raw = Schedule(clock: () => DateTime(2030, 1, 7, 8));
    admin = AuthorizedSchedule(raw, const AppUser.admin('admin', 'Admin'));
  });
  test(
      'transfer preserves booking, releases origin and updates employee visibility',
      () {
    final booking = reserve();
    admin.transfer(booking, second);
    expect(raw.bookings.length, 1);
    expect(booking.id, 'a');
    expect(booking.customer, 'Cliente a');
    expect(booking.start, start);
    expect(booking.service, service);
    expect(booking.source, 'WhatsApp');
    expect(booking.status, BookingStatus.confirmed);
    expect(booking.barber, second);
    expect(raw.available(first, service, start), true);
    expect(raw.available(second, service, start), false);
    expect(
        AuthorizedSchedule(raw, AppUser.employee('rafael', 'Rafael', first.id))
            .bookings,
        isEmpty);
    expect(
        AuthorizedSchedule(raw, AppUser.employee('lucas', 'Lucas', second.id))
            .bookings,
        [booking]);
  });
  test('partial overlap rejects transfer without changing origin', () {
    final booking = reserve();
    reserve(
        id: 'b', barber: second, at: start.add(const Duration(minutes: 30)));
    expect(() => admin.transfer(booking, second), throwsStateError);
    expect(booking.barber, first);
    expect(raw.available(first, service, start), false);
  });
  test('adjacent appointments allow transfer', () {
    final booking = reserve();
    reserve(
        id: 'b', barber: second, at: start.add(const Duration(minutes: 45)));
    admin.transfer(booking, second);
    expect(booking.barber, second);
  });
  test('employees cannot transfer own or other bookings', () {
    final employee =
        AuthorizedSchedule(raw, AppUser.employee('rafael', 'Rafael', first.id));
    final own = reserve();
    final other = reserve(id: 'b', barber: second);
    expect(() => employee.transfer(own, second), throwsStateError);
    expect(() => employee.transfer(other, first), throwsStateError);
    expect(own.barber, first);
    expect(other.barber, second);
  });
  test(
      'rejects cancelled, unknown, same-professional and unregistered bookings',
      () {
    final booking = reserve();
    expect(() => admin.transfer(booking, first), throwsArgumentError);
    expect(() => admin.transfer(booking, const Barber('x', 'Unknown', '')),
        throwsArgumentError);
    final fake = Booking(
        id: 'fake',
        customer: 'Fake',
        barber: first,
        service: service,
        start: start,
        source: 'Manual');
    expect(() => admin.transfer(fake, second), throwsStateError);
    admin.cancel(booking);
    expect(() => admin.transfer(booking, second), throwsStateError);
  });
  test('rejects started bookings', () {
    var now = DateTime(2030, 1, 7, 8);
    final actor = AuthorizedSchedule(
        Schedule(clock: () => now), const AppUser.admin('admin', 'Admin'));
    final booking = actor.confirm(
        requestId: 'past',
        customer: 'Cliente',
        barber: first,
        service: service,
        start: start);
    now = start;
    expect(() => actor.transfer(booking, second), throwsStateError);
    expect(booking.barber, first);
  });
  test('transfer preserves original confirmation idempotency', () {
    final booking = reserve();
    admin.transfer(booking, second);
    expect(identical(reserve(), booking), true);
    expect(() => reserve(barber: second), throwsStateError);
    expect(raw.bookings.length, 1);
  });

  Future<void> openDialog(
      WidgetTester tester, AuthorizedSchedule actor, Booking booking) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                    onPressed: () => showDialog<bool>(
                        context: context,
                        builder: (_) => TransferBookingDialog(
                            schedule: actor, booking: booking)),
                    child: const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
  }

  testWidgets('admin selects and confirms new professional on mobile',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final booking = reserve();
    await openDialog(tester, admin, booking);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Confirmar transferência'))
            .onPressed,
        isNull);
    await tester.tap(find.text(second.name));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar transferência'));
    await tester.pumpAndSettle();
    expect(booking.barber, second);
    expect(find.text('Transferir agendamento'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('conflict after selection is revalidated on confirmation',
      (tester) async {
    final booking = reserve();
    await openDialog(tester, admin, booking);
    await tester.tap(find.text(second.name));
    await tester.pumpAndSettle();
    reserve(id: 'busy', barber: second);
    await tester.tap(find.text('Confirmar transferência'));
    await tester.pumpAndSettle();
    expect(find.text('O funcionário está indisponível para este horário.'),
        findsOneWidget);
    expect(booking.barber, first);
    expect(tester.takeException(), isNull);
  });
  testWidgets('employee cannot open transfer controls directly',
      (tester) async {
    final employee =
        AuthorizedSchedule(raw, AppUser.employee('rafael', 'Rafael', first.id));
    await openDialog(tester, employee, reserve());
    expect(find.text('Acesso restrito'), findsOneWidget);
    expect(find.text('Confirmar transferência'), findsNothing);
    expect(find.text(second.name), findsNothing);
  });
}
