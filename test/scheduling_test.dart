import 'package:flutter_test/flutter_test.dart';
import 'package:barbearia/domain/scheduling.dart';

void main() {
  late Schedule schedule;
  final start = DateTime(2030, 1, 7, 10); // Monday
  final barber = Schedule.barbers.first;
  final service = Schedule.services.first;
  setUp(() => schedule = Schedule(clock: () => DateTime(2030, 1, 7, 8)));
  Booking book({
    String id = '1',
    DateTime? at,
    Barber? professional,
    Service? selected,
  }) =>
      schedule.confirm(
        requestId: id,
        customer: 'João',
        barber: professional ?? barber,
        service: selected ?? service,
        start: at ?? start,
      );
  test('blocks partial overlaps but allows adjacent appointments', () {
    book();
    expect(
      schedule.available(
        barber,
        service,
        start.add(const Duration(minutes: 30)),
      ),
      false,
    );
    expect(
      schedule.available(
        barber,
        service,
        start.subtract(const Duration(minutes: 30)),
      ),
      false,
    );
    expect(
      schedule.available(
        barber,
        service,
        start.add(const Duration(minutes: 45)),
      ),
      true,
    );
    expect(
      () => book(id: '2', at: start.add(const Duration(minutes: 15))),
      throwsStateError,
    );
  });
  test('different professionals can serve simultaneously', () {
    book();
    expect(book(id: '2', professional: Schedule.barbers[1]).barber.id, 'lucas');
  });
  test('repeated confirmation produces only one booking', () {
    final first = book();
    expect(identical(first, book()), true);
    expect(schedule.bookings.length, 1);
    expect(
      () => book(at: start.add(const Duration(hours: 2))),
      throwsStateError,
    );
  });
  test('cancellation releases the full interval', () {
    schedule.cancel(book());
    expect(schedule.available(barber, service, start), true);
  });
  test(
    'rejects past, Sunday, outside hours and a service exceeding closing',
    () {
      expect(
        schedule.available(barber, service, DateTime(2030, 1, 6, 10)),
        false,
      );
      expect(
        schedule.available(barber, service, DateTime(2030, 1, 7, 8)),
        false,
      );
      expect(
        schedule.available(barber, service, DateTime(2030, 1, 7, 18, 30)),
        false,
      );
      expect(
        schedule.available(
          barber,
          Schedule.services[2],
          DateTime(2030, 1, 7, 18),
        ),
        false,
      );
      expect(
        schedule.available(barber, service, DateTime(2030, 1, 7, 10, 7)),
        false,
      );
      expect(
        schedule.available(barber, service, DateTime(2030, 1, 13, 10)),
        false,
      );
    },
  );
  test('rejects invalid customer and unknown service', () {
    expect(
      () => schedule.confirm(
        requestId: '1',
        customer: ' ',
        barber: barber,
        service: service,
        start: start,
      ),
      throwsArgumentError,
    );
    expect(
      () => book(selected: const Service('unknown', 'Invalid', 0, 0)),
      throwsArgumentError,
    );
  });
}
