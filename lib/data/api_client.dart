import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;

class ApiException implements Exception {
  const ApiException(this.message, {this.status, this.uncertain = false});
  final String message;
  final int? status;
  final bool uncertain;
  @override
  String toString() => message;
}

String errorMessage(Object error) => error is ApiException
    ? error.message
    : 'Não foi possível concluir. Tente novamente.';

class ApiPage {
  const ApiPage(this.items, this.count, this.next, this.previous);
  final List<Json> items;
  final int count;
  final String? next, previous;
}

/// A bearer is kept in memory and sent only to the configured API origin/path.
class ApiClient {
  ApiClient(
      {required this.base,
      http.Client? transport,
      String? token,
      this.onUnauthorized,
      this.timeout = const Duration(seconds: 15)})
      : _transport = transport ?? http.Client(),
        _token = token {
    if (!['http', 'https'].contains(base.scheme) ||
        base.host.isEmpty ||
        !base.path.endsWith('/') ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment) {
      throw ArgumentError('Endereço da API inválido.');
    }
    final loopback = ['localhost', '127.0.0.1', '::1'].contains(base.host);
    final debugEmulator = kDebugMode && base.host == '10.0.2.2';
    if (base.scheme != 'https' && !loopback && !debugEmulator) {
      throw ArgumentError('A API deve usar HTTPS.');
    }
  }
  final Uri base;
  final http.Client _transport;
  final String? _token;
  final VoidCallback? onUnauthorized;
  final Duration timeout;

  Uri resolve(String path, [Map<String, String>? query]) {
    final uri = base.resolve(path);
    final unsafeSegment = uri.pathSegments.any((part) =>
        part == '..' ||
        part == '.' ||
        part.contains('/') ||
        part.contains('\\'));
    if (unsafeSegment ||
        uri.origin != base.origin ||
        !uri.path.startsWith(base.path) ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      throw const ApiException('O servidor retornou um endereço inválido.');
    }
    return query == null ? uri : uri.replace(queryParameters: query);
  }

  Future<dynamic> request(String method, String path,
      {Json? body, Map<String, String>? query}) async {
    final req = http.Request(method, resolve(path, query))
      ..followRedirects = false;
    req.headers['Accept'] = 'application/json';
    if (_token != null) req.headers['Authorization'] = 'Bearer $_token';
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    try {
      final response = await (() async {
        final streamed = await _transport.send(req);
        return http.Response.fromStream(streamed);
      })()
          .timeout(timeout);
      if (response.statusCode == 401) {
        if (_token == null) {
          throw const ApiException(
              'Barbearia, convite ou credenciais inválidos.',
              status: 401);
        }
        onUnauthorized?.call();
        throw const ApiException(
            'Sessão inválida ou expirada. Entre novamente.',
            status: 401);
      }
      if (response.statusCode >= 500) {
        throw ApiException('O serviço está temporariamente indisponível.',
            status: response.statusCode, uncertain: method != 'GET');
      }
      dynamic data;
      if (response.body.isNotEmpty) {
        try {
          data = jsonDecode(response.body);
        } catch (_) {
          throw ApiException('Resposta inválida do servidor.',
              uncertain: method != 'GET');
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = response.statusCode == 429
            ? 'Muitas tentativas. Aguarde alguns minutos.'
            : response.statusCode == 403
                ? 'Você não tem permissão para esta operação.'
                : response.statusCode == 404
                    ? 'Registro não encontrado ou indisponível.'
                    : _flatten(data?['errors'] ?? data);
        throw ApiException(
            message.isEmpty ? 'Não foi possível concluir a operação.' : message,
            status: response.statusCode);
      }
      return data;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('A conexão demorou a responder. Tente novamente.',
          uncertain: method != 'GET');
    } on http.ClientException {
      throw ApiException('Não foi possível conectar ao servidor.',
          uncertain: method != 'GET');
    }
  }

  Future<Json> get(String path, {Map<String, String>? query}) async =>
      (await request('GET', path, query: query)) as Json;
  Future<Json> post(String path, [Json? body]) async =>
      (await request('POST', path, body: body)) as Json? ?? {};
  Future<Json> patch(String path, Json body) async =>
      (await request('PATCH', path, body: body)) as Json;
  Future<ApiPage> page(String path, {Map<String, String>? query}) async {
    final data = await get(path, query: query);
    return ApiPage(
        (data['results'] as List).map((e) => Json.from(e as Map)).toList(),
        data['count'] as int,
        data['next'] as String?,
        data['previous'] as String?);
  }

  Future<List<Json>> all(String path, {Map<String, String>? query}) async {
    final items = <Json>[];
    String? next = path;
    final seen = <String>{};
    while (next != null) {
      if (!seen.add(next) || seen.length > 100) {
        throw const ApiException('Consulta muito extensa. Use filtros.');
      }
      final result = await page(next, query: seen.length == 1 ? query : null);
      items.addAll(result.items);
      next = result.next;
    }
    return items;
  }
}

String _flatten(dynamic data) {
  if (data is String) return data;
  if (data is List) {
    return data.map(_flatten).where((e) => e.isNotEmpty).join('\n');
  }
  if (data is Map) {
    return data.values.map(_flatten).where((e) => e.isNotEmpty).join('\n');
  }
  return '';
}
