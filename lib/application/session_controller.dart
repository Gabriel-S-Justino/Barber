import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../data/api_client.dart';

class SessionController extends ChangeNotifier {
  SessionController({required this.base, http.Client? transport})
      : _transport = transport ?? http.Client();
  final Uri base;
  final http.Client _transport;
  ApiClient? _platform, _tenant;
  Json? platformUser, user, business;
  String? notice;
  bool busy = false;
  int _epoch = 0;
  ApiClient get publicApi => ApiClient(base: base, transport: _transport);
  ApiClient get tenant => _tenant!;
  ApiClient get platform => _platform!;
  bool get isLoggedIn => _tenant != null || _platform != null;
  bool get inTenant => _tenant != null;
  bool get isSuperadmin => _platform != null;
  bool get isAdmin =>
      user?['access_role'] == 'admin' ||
      user?['membership']?['role'] == 'admin';
  String get tenantName => business?['name'] as String? ?? 'Barbearia';
  String get timeZone =>
      business?['time_zone'] as String? ?? 'America/Sao_Paulo';

  ApiClient _credential(String token, {required bool global}) {
    late ApiClient client;
    client = ApiClient(
        base: base,
        transport: _transport,
        token: token,
        onUnauthorized: () {
          if (global && identical(_platform, client)) {
            _epoch++;
            _platform = null;
            _tenant = null;
            user = null;
            platformUser = null;
            business = null;
            notice = 'Sua sessão expirou. Entre novamente.';
            notifyListeners();
          } else if (!global && identical(_tenant, client)) {
            _epoch++;
            _tenant = null;
            user = null;
            business = null;
            notice = isSuperadmin
                ? 'O acesso à unidade expirou. Selecione-a novamente.'
                : 'Sua sessão expirou. Entre novamente.';
            notifyListeners();
          }
        });
    return client;
  }

  Future<void> login(
      {required String email,
      required String password,
      required bool global,
      String? slug,
      String? invitation}) async {
    if (busy) return;
    busy = true;
    notice = null;
    final epoch = ++_epoch;
    notifyListeners();
    ApiClient? credential;
    try {
      final path = invitation != null
          ? 'auth/accept-invitation/'
          : global
              ? 'platform/auth/login/'
              : 'auth/login/';
      final response = await publicApi.post(path, {
        'email': email.trim().toLowerCase(),
        'password': password,
        if (!global) 'tenant': slug!.trim(),
        if (invitation != null) 'invite_token': invitation.trim()
      });
      credential = _credential(response['token'] as String, global: global);
      if (epoch != _epoch) return;
      if (global) {
        _platform = credential;
        platformUser = response['user'] as Json;
      } else {
        final unit = await credential.get('business/');
        if (epoch != _epoch) return;
        _tenant = credential;
        user = response['user'] as Json;
        business = unit;
      }
    } catch (_) {
      if (credential != null) {
        try {
          await credential
              .post(global ? 'platform/auth/logout/' : 'auth/logout/');
        } catch (_) {}
      }
      rethrow;
    } finally {
      if (epoch == _epoch) {
        busy = false;
        notifyListeners();
      }
    }
  }

  Future<void> enterTenant(String id, String reason) async {
    final parent = _platform!;
    final epoch = ++_epoch;
    final response =
        await parent.post('platform/tenants/$id/access/', {'reason': reason});
    final client = _credential(response['token'] as String, global: false);
    try {
      final values =
          await Future.wait([client.get('auth/me/'), client.get('business/')]);
      if (epoch != _epoch || !identical(parent, _platform)) return;
      _tenant = client;
      user = values[0];
      business = values[1];
      notice = null;
      notifyListeners();
    } catch (_) {
      try {
        await client.post('auth/logout/');
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> leaveTenant() async {
    final client = _tenant;
    _epoch++;
    _tenant = null;
    user = null;
    business = null;
    notice = null;
    busy = false;
    notifyListeners();
    if (client != null) {
      try {
        await client.post('auth/logout/');
      } catch (_) {}
    }
  }

  Future<void> signOut() async {
    final tenant = _tenant, platform = _platform;
    _epoch++;
    _tenant = null;
    _platform = null;
    user = null;
    business = null;
    platformUser = null;
    notice = null;
    busy = false;
    notifyListeners();
    if (tenant != null) {
      try {
        await tenant.post('auth/logout/');
      } catch (_) {}
    }
    if (platform != null) {
      try {
        await platform.post('platform/auth/logout/');
      } catch (_) {}
    }
  }

  Future<void> refreshBusiness() async {
    final client = _tenant;
    if (client == null) return;
    final result = await client.get('business/');
    if (identical(client, _tenant)) {
      business = result;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _epoch++;
    _tenant = null;
    _platform = null;
    _transport.close();
    super.dispose();
  }
}
