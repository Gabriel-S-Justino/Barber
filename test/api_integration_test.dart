import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:barbearia/main.dart';
import 'package:barbearia/features/booking/booking_form.dart';
import 'package:barbearia/ui/remote_widgets.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:barbearia/data/api_client.dart';
import 'package:barbearia/application/session_controller.dart';

final base = Uri.parse('https://barber.example/api/v1/');
http.Response response(Object data, [int status = 200]) =>
    http.Response(jsonEncode(data), status,
        headers: {'content-type': 'application/json'});
Map<String, dynamic> page(List<Map<String, dynamic>> items, {String? next}) =>
    {'count': items.length, 'results': items, 'next': next, 'previous': null};
const tenant = {
  'id': 'tenant-a',
  'slug': 'barber',
  'name': 'Barbearia Real',
  'time_zone': 'America/Sao_Paulo'
};
Map<String, dynamic> account({bool admin = true}) => {
      'id': 1,
      'email': 'owner@example.com',
      'access_role': admin ? 'admin' : 'employee',
      'membership': {
        'id': 'member-a',
        'role': admin ? 'admin' : 'employee',
        'name': 'Owner',
        'professional_id': 'pro-a'
      }
    };
MockClient fakeApi(List<http.Request> requests, {bool admin = true}) =>
    MockClient((request) async {
      requests.add(request);
      switch (request.url.path) {
        case '/api/v1/auth/login/':
          return response({
            'token': 'tenant-secret',
            'expires_at': '2030-01-01T00:00:00Z',
            'user': account(admin: admin)
          });
        case '/api/v1/business/':
          return response(tenant);
        case '/api/v1/appointments/':
          return response(page([]));
        case '/api/v1/services/':
          return response(page([
            {
              'id': 'service-a',
              'name': 'Corte',
              'duration_minutes': 45,
              'price': '50.00',
              'active': true
            }
          ]));
        case '/api/v1/professionals/':
          return response(page([
            {
              'id': 'pro-a',
              'name': 'Rafael',
              'specialty': 'Cortes',
              'services': ['service-a'],
              'working_hours': [],
              'active': true
            }
          ]));
        case '/api/v1/reports/summary/':
          return response({
            'appointments': 0,
            'confirmed': 0,
            'scheduled_amount': '0.00',
            'completed_amount': '0.00'
          });
        case '/api/v1/auth/logout/':
          return http.Response('', 204);
      }
      return response({'errors': 'Não encontrado'}, 404);
    });
void main() {
  test('pagination never sends a bearer to another origin or path', () async {
    for (final next in [
      'https://evil.example/collect',
      'https://barber.example/admin/',
      'https://barber.example/api/v1/../private/',
      'https://barber.example/api/v1/%2e%2e/private/'
    ]) {
      final requests = <http.Request>[];
      final api = ApiClient(
          base: base,
          token: 'secret',
          transport: MockClient((r) async {
            requests.add(r);
            return response(page([], next: next));
          }));
      await expectLater(api.all('services/'), throwsA(isA<ApiException>()));
      expect(requests.length, 1);
      expect(requests.single.headers['Authorization'], 'Bearer secret');
    }
  });
  test('authenticated redirects are not followed', () async {
    var calls = 0;
    final api = ApiClient(
        base: base,
        token: 'secret',
        transport: MockClient((r) async {
          calls++;
          expect(r.followRedirects, false);
          return http.Response('', 307,
              headers: {'location': 'https://evil.example'});
        }));
    await expectLater(api.post('services/', {}), throwsA(isA<ApiException>()));
    expect(calls, 1);
  });
  test(
      'session login obtains authoritative role and only bearer authorizes requests',
      () async {
    final requests = <http.Request>[];
    final session = SessionController(
        base: base, transport: fakeApi(requests, admin: false));
    await session.login(
        email: 'FIRST@example.com ',
        password: 'secret',
        global: false,
        slug: 'barber');
    expect(session.isLoggedIn, true);
    expect(session.isAdmin, false);
    expect(session.tenantName, 'Barbearia Real');
    expect(requests.first.headers['Authorization'], isNull);
    expect(jsonDecode(requests.first.body)['tenant'], 'barber');
    await session.tenant.all('services/');
    expect(requests.last.headers['Authorization'], 'Bearer tenant-secret');
    await session.signOut();
    expect(session.isLoggedIn, false);
    expect(requests.last.url.path, '/api/v1/auth/logout/');
    session.dispose();
  });
  test('401 clears only the current tenant scope', () async {
    var expire = false;
    final fallback = fakeApi([]);
    final client = MockClient((request) async {
      if (expire) return response({'errors': 'Expired'}, 401);
      final copy = http.Request(request.method, request.url)
        ..body = request.body;
      copy.headers.addAll(request.headers);
      return http.Response.fromStream(await fallback.send(copy));
    });
    final session = SessionController(base: base, transport: client);
    await session.login(
        email: 'owner@example.com',
        password: 'secret',
        global: false,
        slug: 'barber');
    expire = true;
    await expectLater(
        session.tenant.get('services/'), throwsA(isA<ApiException>()));
    expect(session.isLoggedIn, false);
    expect(session.user, isNull);
    expect(session.business, isNull);
    session.dispose();
  });
  test('delegated access expires without losing platform credentials',
      () async {
    var expire = false;
    final session = SessionController(
        base: base,
        transport: MockClient((request) async {
          switch (request.url.path) {
            case '/api/v1/platform/auth/login/':
              return response({
                'token': 'platform-secret',
                'user': {
                  'id': 7,
                  'email': 'super@example.com',
                  'platform_role': 'superadmin'
                }
              });
            case '/api/v1/platform/tenants/tenant-a/access/':
              expect(
                  request.headers['Authorization'], 'Bearer platform-secret');
              return response({'token': 'support-secret'});
            case '/api/v1/auth/me/':
              return response({
                'id': 7,
                'access_role': 'admin',
                'membership': null,
                'platform_role': 'superadmin'
              });
            case '/api/v1/business/':
              return response(tenant);
            case '/api/v1/services/':
              expect(request.headers['Authorization'], 'Bearer support-secret');
              return response({'errors': 'Expired'}, expire ? 401 : 200);
          }
          return response({});
        }));
    await session.login(
        email: 'super@example.com', password: 'secret', global: true);
    await session.enterTenant('tenant-a', 'Atender solicitação');
    expect(session.inTenant, true);
    expect(session.isAdmin, true);
    expire = true;
    await expectLater(
        session.tenant.get('services/'), throwsA(isA<ApiException>()));
    expect(session.inTenant, false);
    expect(session.isSuperadmin, true);
    session.dispose();
  });
  testWidgets('real login uses API and keeps only the theme in preferences',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final requests = <http.Request>[];
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(BarberApp(
        apiBase: base, transport: fakeApi(requests), preferences: prefs));
    expect(find.textContaining('demo1234'), findsNothing);
    await tester.enterText(find.byKey(const Key('tenant-slug')), 'barber');
    await tester.enterText(
        find.byKey(const Key('login-email')), 'owner@example.com');
    await tester.enterText(find.byKey(const Key('login-password')), 'secret');
    await tester.ensureVisible(find.byKey(const Key('login-submit')));
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Barbearia Real'), findsOneWidget);
    expect(find.text('Sua agenda, organizada.'), findsOneWidget);
    expect(requests.any((r) => r.url.path == '/api/v1/appointments/'), true);
    await tester
        .ensureVisible(find.byType(DropdownButtonFormField<String>).first);
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rafael').last);
    await tester.pumpAndSettle();
    expect(
        requests
            .where((r) => r.url.path.endsWith('/reports/summary/'))
            .last
            .url
            .queryParameters['professional'],
        'pro-a');

    await tester.tap(find.byTooltip('Ativar tema claro'));
    await tester.pumpAndSettle();
    expect(prefs.getKeys(), {BarberApp.themePreferenceKey});
    await tester.tap(find.byTooltip('Sair'));
    await tester.pumpAndSettle();
    expect(find.text('Bem-vindo de volta'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('employee real dashboard never requests global data or revenue',
      (tester) async {
    final requests = <http.Request>[];
    await tester.pumpWidget(
        BarberApp(apiBase: base, transport: fakeApi(requests, admin: false)));
    await tester.enterText(find.byKey(const Key('tenant-slug')), 'barber');
    await tester.enterText(
        find.byKey(const Key('login-email')), 'first@example.com');
    await tester.enterText(find.byKey(const Key('login-password')), 'secret');
    await tester.ensureVisible(find.byKey(const Key('login-submit')));
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
    expect(requests.any((r) => r.url.path.contains('/reports/')), false);
    expect(find.text('Valor agendado'), findsNothing);
    expect(find.text('Convidar'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  test('external HTTP origins are rejected before sending credentials', () {
    expect(() => ApiClient(base: Uri.parse('http://remote.example/api/v1/')),
        throwsArgumentError);
  });
  testWidgets('uncertain booking retries the same intent and idempotency key',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final bodies = <String>[];
    final fallback = fakeApi([]);
    final instant =
        DateTime.now().toUtc().add(const Duration(hours: 2)).toIso8601String();
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/availability/')) {
        return response({
          'slots': [
            {
              'starts_at': instant,
              'professionals': [
                {'id': 'pro-a', 'name': 'Rafael'}
              ]
            }
          ]
        });
      }
      if (request.method == 'POST' &&
          request.url.path.endsWith('/appointments/')) {
        bodies.add(request.body);
        if (bodies.length == 1) throw http.ClientException('Response lost');
        return response({'id': 'booking-a'}, 200);
      }
      final copy = http.Request(request.method, request.url)
        ..body = request.body;
      copy.headers.addAll(request.headers);
      return http.Response.fromStream(await fallback.send(copy));
    });
    await tester.pumpWidget(BarberApp(apiBase: base, transport: client));
    await tester.enterText(find.byKey(const Key('tenant-slug')), 'barber');
    await tester.enterText(
        find.byKey(const Key('login-email')), 'owner@example.com');
    await tester.enterText(find.byKey(const Key('login-password')), 'secret');
    await tester.ensureVisible(find.byKey(const Key('login-submit')));
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Novo agendamento'));
    await tester.pumpAndSettle();
    final form = find.byType(ApiBookingForm);
    final inputs =
        find.descendant(of: form, matching: find.byType(TextFormField));
    await tester.enterText(inputs.at(0), 'Cliente confirmado');
    await tester.enterText(inputs.at(1), '+5511999999999');
    final dropdowns = find.descendant(
        of: form, matching: find.byType(DropdownButtonFormField<String>));
    await tester.tap(dropdowns.at(0));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Corte •').last);
    await tester.pumpAndSettle();
    await tester.tap(dropdowns.at(1));
    await tester.pumpAndSettle();
    final label = clock(tz.TZDateTime.from(
        DateTime.parse(instant), tz.getLocation('America/Sao_Paulo')));
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
    await tester.tap(dropdowns.at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rafael').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-booking')));
    await tester.pumpAndSettle();
    expect(find.text('Repetir confirmação'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-booking')));
    await tester.pumpAndSettle();
    expect(bodies.length, 2);
    expect(bodies[0], bodies[1]);
    expect(jsonDecode(bodies[0])['idempotency_key'], isNotEmpty);
    expect(form, findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('expiry closes an open tenant form and clears its data',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fallback = fakeApi([]);
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/availability/')) {
        return response({'errors': 'Expired'}, 401);
      }
      final copy = http.Request(request.method, request.url)
        ..body = request.body;
      copy.headers.addAll(request.headers);
      return http.Response.fromStream(await fallback.send(copy));
    });
    await tester.pumpWidget(BarberApp(apiBase: base, transport: client));
    await tester.enterText(find.byKey(const Key('tenant-slug')), 'barber');
    await tester.enterText(
        find.byKey(const Key('login-email')), 'owner@example.com');
    await tester.enterText(find.byKey(const Key('login-password')), 'secret');
    await tester.ensureVisible(find.byKey(const Key('login-submit')));
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Novo agendamento'));
    await tester.pumpAndSettle();
    final dropdown = find
        .descendant(
            of: find.byType(ApiBookingForm),
            matching: find.byType(DropdownButtonFormField<String>))
        .first;
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Corte •').last);
    await tester.pumpAndSettle();
    expect(find.byType(ApiBookingForm), findsNothing);
    expect(find.text('Bem-vindo de volta'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
