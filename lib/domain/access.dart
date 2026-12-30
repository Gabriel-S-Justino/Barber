import 'scheduling.dart';

enum UserRole { admin, employee }

class AppUser {
  const AppUser.admin(this.id, this.name)
      : role = UserRole.admin,
        barberId = null;

  AppUser.employee(this.id, this.name, String professionalId)
      : role = UserRole.employee,
        barberId = professionalId {
    if (!Schedule.barbers.any((b) => b.id == professionalId)) {
      throw ArgumentError('Funcionário precisa de um profissional válido.');
    }
  }

  final String id;
  final String name;
  final UserRole role;
  final String? barberId;
  bool get isAdmin => role == UserRole.admin;
  String get roleLabel => isAdmin ? 'Admin' : 'Funcionário';
  bool canManage(String professionalId) =>
      isAdmin || barberId == professionalId;
}

/// Public fixtures for the prototype. Never use as production authentication.
class DemoAuth {
  static AppUser? signIn(String email, String password) {
    if (password != 'demo1234') return null;
    switch (email.trim().toLowerCase()) {
      case 'admin@barbearia.app':
      case 'demo@barbearia.app':
        return const AppUser.admin('admin', 'Administrador');
      case 'rafael@barbearia.app':
        return AppUser.employee('rafael', 'Rafael Costa', 'rafael');
      case 'lucas@barbearia.app':
        return AppUser.employee('lucas', 'Lucas Silva', 'lucas');
      case 'andre@barbearia.app':
        return AppUser.employee('andre', 'André Santos', 'andre');
      default:
        return null;
    }
  }
}

/// Local policy applied to reads and mutations, not just visible controls.
/// This does not secure a client binary; production must enforce it server-side.
class AuthorizedSchedule {
  AuthorizedSchedule(this._schedule, this.user);
  final Schedule _schedule;
  final AppUser user;

  List<Barber> get professionals =>
      List.unmodifiable(Schedule.barbers.where((b) => user.canManage(b.id)));
  List<Booking> get bookings => List.unmodifiable(
      _schedule.bookings.where((b) => user.canManage(b.barber.id)));

  void _requireAccess(String professionalId) {
    if (!user.canManage(professionalId)) {
      throw StateError('Você não tem permissão para acessar esta agenda.');
    }
  }

  bool available(Barber barber, Service service, DateTime start) {
    _requireAccess(barber.id);
    return _schedule.available(barber, service, start);
  }

  List<DateTime> slots(DateTime day, Service service) => _schedule
      .slots(day, service)
      .where((start) => professionals.any((b) => available(b, service, start)))
      .toList();

  Booking confirm(
      {required String requestId,
      required String customer,
      required Barber barber,
      required Service service,
      required DateTime start,
      String source = 'WhatsApp'}) {
    _requireAccess(barber.id);
    // Reject replay of another professional's request identifier as well.
    if (_schedule.bookings
        .any((b) => b.id == requestId && !user.canManage(b.barber.id))) {
      throw StateError('Você não tem permissão para acessar esta reserva.');
    }
    return _schedule.confirm(
        requestId: requestId,
        customer: customer,
        barber: barber,
        service: service,
        start: start,
        source: source);
  }

  void cancel(Booking booking) {
    _requireAccess(booking.barber.id);
    if (!_schedule.bookings.contains(booking)) {
      throw StateError('Agendamento não encontrado.');
    }
    _schedule.cancel(booking);
  }

  void transfer(Booking booking, Barber destination) {
    if (!user.isAdmin) {
      throw StateError('Somente o admin pode transferir agendamentos.');
    }
    _schedule.transfer(booking, destination);
  }
}
