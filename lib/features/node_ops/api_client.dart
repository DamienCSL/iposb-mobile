import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../../core/config/env.dart';
import 'node_session.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.status = 0, this.body});

  final String message;
  final int status;

  /// Decoded error body (e.g. 409 pickup shortage carries `missing`).
  final dynamic body;

  @override
  String toString() => message;
}

/// Bearer client for the delivery-node APIs; keeps status + body on errors and sends X-Hub-Code.
class ApiClient {
  ApiClient(this._session);

  final NodeSession _session;
  final _rng = Random();

  Uri _uri(String path, [Map<String, String>? query]) {
    final base = Env.driverApiUrl;
    final p = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$base$p').replace(queryParameters: query);
  }

  Map<String, String> _headers({bool auth = true, String? idempotencyKey}) {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (Env.driverApiUrl.contains('ngrok'))
        'ngrok-skip-browser-warning': 'true',
    };
    if (auth) {
      final token = _session.token;
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
      headers['Idempotency-Key'] = idempotencyKey;
    }
    final hub = _session.hubOverride;
    if (hub != null && hub.isNotEmpty) {
      headers['X-Hub-Code'] = hub;
    }
    return headers;
  }

  String newIdempotencyKey([String prefix = 'mob']) {
    final t = DateTime.now().millisecondsSinceEpoch;
    final r = _rng.nextInt(1 << 32);
    return '$prefix-$t-$r';
  }

  dynamic _decode(http.Response res) {
    if (res.body.isEmpty) return null;
    try {
      return jsonDecode(res.body);
    } catch (_) {
      return {'raw': res.body};
    }
  }

  void _throwIfError(http.Response res, dynamic body) {
    if (res.statusCode >= 200 && res.statusCode < 300) return;
    final msg = body is Map
        ? (body['error'] ??
              body['message'] ??
              'Request failed (${res.statusCode})')
        : 'Request failed (${res.statusCode})';
    throw ApiException('$msg', status: res.statusCode, body: body);
  }

  Future<dynamic> get(
    String path, {
    Map<String, String>? query,
    bool auth = true,
  }) async {
    final res = await http
        .get(_uri(path, query), headers: _headers(auth: auth))
        .timeout(const Duration(seconds: 30));
    final body = _decode(res);
    _throwIfError(res, body);
    return body;
  }

  Future<dynamic> post(
    String path,
    Map<String, dynamic> payload, {
    bool auth = true,
    String? idempotencyKey,
  }) async {
    final res = await http
        .post(
          _uri(path),
          headers: _headers(auth: auth, idempotencyKey: idempotencyKey),
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 30));
    final body = _decode(res);
    _throwIfError(res, body);
    return body;
  }

  Future<dynamic> delete(String path) async {
    final res = await http
        .delete(_uri(path), headers: _headers())
        .timeout(const Duration(seconds: 30));
    final body = _decode(res);
    _throwIfError(res, body);
    return body;
  }
}
