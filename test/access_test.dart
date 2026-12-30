import 'package:flutter_test/flutter_test.dart';
import 'package:barbearia/domain/access.dart';
import 'package:barbearia/domain/scheduling.dart';

void main() {
  late Schedule raw;
  late AuthorizedSchedule admin;
  late AuthorizedSchedule rafael;
  final start = DateTime(2030, 1, 7, 10);
  final service = Schedule.services.first;
  Booking reserve(AuthorizedSchedule actor, String id, int professional) =>
      actor.confirm(
          requestId: id,
          customer: 'Cliente $id',
          barber: Schedule.barbers[professional],
          service: service,
          start: start);
  setUp(() {
    raw = Schedule(clock: () => DateTime(2030, 1, 7, 8));
    admin = AuthorizedSchedule(raw, const AppUser.admin('admin', 'Admin'));
    rafael =
        AuthorizedSchedule(raw, AppUser.employee('rafael', 'Rafael', 'rafael'));
  });
  test('admin can view and manage every professional', () {
    final first = reserve(admin, 'a', 0);
    final second = reserve(admin, 'b', 1);
    expect(admin.bookings, [first, second]);
    expect(admin.professionals.length, 3);
    admin.cancel(second);
    expect(second.status, BookingStatus.cancelled);
  });
  test('employee reads only own appointments and professional', () {
    final own = reserve(admin, 'a', 0);
    reserve(admin, 'b', 1);
    expect(rafael.bookings, [own]);
    expect(rafael.professionals.map((b) => b.id), ['rafael']);
    expect(() => rafael.bookings.clear(), throwsUnsupportedError);
  });
  test('employee creates and cancels own booking', () {
    final own = reserve(rafael, 'a', 0);
    rafael.cancel(own);
    expect(own.status, BookingStatus.cancelled);
  });
  test(
      'direct attempts to create, inspect availability or cancel another agenda fail',
      () {
    final other = reserve(admin, 'b', 1);
    expect(() => reserve(rafael, 'c', 1), throwsStateError);
    expect(() => rafael.available(Schedule.barbers[1], service, start),
        throwsStateError);
    expect(() => rafael.cancel(other), throwsStateError);
    expect(other.status, BookingStatus.confirmed);
    expect(raw.bookings.length, 1);
  });
  test('request replay cannot reveal or reuse another professional booking',
      () {
    reserve(admin, 'other', 1);
    expect(() => reserve(rafael, 'other', 0), throwsStateError);
    expect(rafael.bookings, isEmpty);
  });
  test('employee slots exclude own busy intervals even if colleagues are free',
      () {
    reserve(admin, 'a', 0);
    expect(admin.slots(start, service), contains(start));
    expect(rafael.slots(start, service), isNot(contains(start)));
  });
  test('unknown professional and invalid demo credentials are rejected', () {
    expect(
        () => AppUser.employee('x', 'Unknown', 'unknown'), throwsArgumentError);
    expect(DemoAuth.signIn('admin@barbearia.app', 'wrong'), isNull);
    expect(DemoAuth.signIn('unknown@barbearia.app', 'demo1234'), isNull);
    expect(DemoAuth.signIn('admin@barbearia.app', 'demo1234')!.isAdmin, true);
    expect(DemoAuth.signIn('rafael@barbearia.app', 'demo1234')!.barberId,
        'rafael');
  });
}
