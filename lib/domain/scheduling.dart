enum BookingStatus { confirmed, cancelled }

class Barber {
  const Barber(this.id, this.name, this.specialty);
  final String id;
  final String name;
  final String specialty;
}

class Service {
  const Service(this.id, this.name, this.minutes, this.price);
  final String id;
  final String name;
  final int minutes;
  final int price;
}

class Booking {
  Booking({
    required this.id,
    required this.customer,
    required Barber barber,
    required this.service,
    required this.start,
    required this.source,
  }) : _barber = barber;
  final String id;
  final String customer;
  Barber _barber;
  Barber get barber => _barber;
  final Service service;
  final DateTime start;
  final String source;
  BookingStatus _status = BookingStatus.confirmed;
  BookingStatus get status => _status;
  DateTime get end => start.add(Duration(minutes: service.minutes));
}

/// Local demonstration only. Production requires an atomic backend transaction.
class Schedule {
  Schedule({DateTime Function()? clock}) : clock = clock ?? DateTime.now;
  final DateTime Function() clock;
  static const barbers = [
    Barber('rafael', 'Rafael Costa', 'Cortes clássicos'),
    Barber('lucas', 'Lucas Silva', 'Degradê e estilo'),
    Barber('andre', 'André Santos', 'Barba e acabamento'),
  ];
  static const services = [
    Service('corte', 'Corte de cabelo', 45, 50),
    Service('barba', 'Barba completa', 30, 35),
    Service('combo', 'Corte + barba', 75, 80),
  ];
  final List<Booking> _bookings = [];
  final Map<String, Booking> _requests = {};
  final Map<String, (String, String, String, DateTime)> _requestInputs = {};
  List<Booking> get bookings => List.unmodifiable(_bookings);

  bool available(Barber barber, Service service, DateTime start) {
    final end = start.add(Duration(minutes: service.minutes));
    final opening = DateTime(start.year, start.month, start.day, 9);
    final closing = DateTime(start.year, start.month, start.day, 19);
    if (!start.isAfter(clock()) ||
        start.weekday == DateTime.sunday ||
        start.isBefore(opening) ||
        end.isAfter(closing) ||
        start.minute % 15 != 0 ||
        start.second != 0 ||
        start.millisecond != 0 ||
        start.microsecond != 0) {
      return false;
    }
    return !_bookings.any(
      (b) =>
          b.status == BookingStatus.confirmed &&
          b.barber.id == barber.id &&
          start.isBefore(b.end) &&
          end.isAfter(b.start),
    );
  }

  List<DateTime> slots(DateTime day, Service service) => [
        for (var minute = 9 * 60; minute < 19 * 60; minute += 15)
          DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60),
      ]
          .where((s) => Schedule.barbers.any((b) => available(b, service, s)))
          .toList();

  Booking confirm({
    required String requestId,
    required String customer,
    required Barber barber,
    required Service service,
    required DateTime start,
    String source = 'WhatsApp',
  }) {
    final previous = _requests[requestId];
    if (previous != null) {
      if (_requestInputs[requestId] !=
          (customer.trim(), barber.id, service.id, start)) {
        throw StateError('Identificador reutilizado com dados diferentes.');
      }
      return previous;
    }
    if (customer.trim().isEmpty || customer.trim().length > 80) {
      throw ArgumentError('Informe um nome entre 1 e 80 caracteres.');
    }
    if (!barbers.contains(barber) || !services.contains(service)) {
      throw ArgumentError('Profissional ou serviço inválido.');
    }
    if (!available(barber, service, start)) {
      throw StateError('Horário indisponível. Escolha outro horário.');
    }
    final booking = Booking(
      id: requestId,
      customer: customer.trim(),
      barber: barber,
      service: service,
      start: start,
      source: source,
    );
    _bookings.add(booking);
    _requests[requestId] = booking;
    _requestInputs[requestId] = (customer.trim(), barber.id, service.id, start);
    return booking;
  }

  void cancel(Booking booking) {
    booking._status = BookingStatus.cancelled;
  }

  void transfer(Booking booking, Barber destination) {
    if (!_bookings.contains(booking)) {
      throw StateError('Agendamento não encontrado.');
    }
    if (booking.status != BookingStatus.confirmed ||
        !booking.start.isAfter(clock())) {
      throw StateError(
          'Somente agendamentos confirmados e futuros podem ser transferidos.');
    }
    if (!barbers.contains(destination) || destination.id == booking.barber.id) {
      throw ArgumentError('Escolha outro funcionário válido.');
    }
    // Validate before mutating: a conflict must leave the original slot intact.
    if (!available(destination, booking.service, booking.start)) {
      throw StateError('O funcionário está indisponível para este horário.');
    }
    booking._barber = destination;
  }
}
