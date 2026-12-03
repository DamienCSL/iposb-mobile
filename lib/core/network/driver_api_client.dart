import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../config/env.dart';
import '../errors/exceptions.dart';
import '../utils/logger.dart';

/// HTTP client for IPOSB mobile API (MySQL master + bearer / demo auth).
class DriverApiClient {
  DriverApiClient({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = (baseUrl ?? Env.driverApiUrl).replaceAll(RegExp(r'/$'), '');

  static const _uuid = Uuid();

  final http.Client _client;
  final String _baseUrl;

  /// Set after login — opaque token, Firebase ID token, or `demo:<uid>`.
  String? accessToken;

  Uri _uri(String path, [Map<String, String>? query]) {
    return Uri.parse('$_baseUrl$path').replace(queryParameters: query);
  }

  /// Free ngrok shows an HTML interstitial unless this header is sent.
  bool get _isNgrok => _baseUrl.contains('ngrok');

  Map<String, String> _withNgrok(Map<String, String> headers) => {
    ...headers,
    if (_isNgrok) 'ngrok-skip-browser-warning': 'true',
  };

  Map<String, String> get _headers {
    final token = accessToken;
    if (token == null || token.isEmpty) {
      throw const AuthException('Not authenticated to Driver API');
    }
    return _withNgrok({
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    });
  }

  Map<String, String> get _publicHeaders => _withNgrok(const {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
  });

  Map<String, String> get _dispatchHeaders => _withNgrok({
    'Accept': 'application/json',
    'Content-Type': 'application/json',
    'X-Dispatch-Key': Env.dispatchApiKey,
  });

  String _encodeJson(Map<String, dynamic>? body) {
    return jsonEncode(body ?? const <String, dynamic>{});
  }

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, String>? query,
  }) async {
    final res = await _client
        .get(_uri(path, query), headers: _headers)
        .timeout(const Duration(seconds: 20));
    return _decode(res);
  }

  /// Public endpoints (customer tracking, labels) — no Bearer required.
  Future<Map<String, dynamic>> getPublicJson(
    String path, {
    Map<String, String>? query,
  }) async {
    final res = await _client
        .get(_uri(path, query), headers: _publicHeaders)
        .timeout(const Duration(seconds: 20));
    return _decode(res);
  }

  /// [idempotencyKey] is required by the API on order create and payment initiate.
  Future<Map<String, dynamic>> postJson(
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
  }) async {
    final headers = {
      ..._headers,
      if (idempotencyKey != null) 'Idempotency-Key': idempotencyKey,
    };
    final res = await _client
        .post(_uri(path), headers: headers, body: _encodeJson(body))
        .timeout(const Duration(seconds: 20));
    return _decode(res);
  }

  Future<Map<String, dynamic>> postPublicJson(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final res = await _client
        .post(_uri(path), headers: _publicHeaders, body: _encodeJson(body))
        .timeout(const Duration(seconds: 20));
    return _decode(res);
  }

  Future<Map<String, dynamic>> patchJson(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final res = await _client
        .patch(_uri(path), headers: _headers, body: _encodeJson(body))
        .timeout(const Duration(seconds: 20));
    return _decode(res);
  }

  Future<Map<String, dynamic>> deleteJson(String path) async {
    final res = await _client
        .delete(_uri(path), headers: _headers)
        .timeout(const Duration(seconds: 20));
    return _decode(res);
  }

  Future<List<Map<String, dynamic>>> listCustomerAddresses({
    String? kind,
  }) async {
    final json = await getJson(
      '/customer/addresses',
      query: {if (kind != null && kind.isNotEmpty) 'kind': kind},
    );
    final list = json['addresses'];
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> createCustomerAddress(
    Map<String, dynamic> body,
  ) async {
    final json = await postJson('/customer/addresses', body: body);
    final address = json['address'];
    if (address is Map<String, dynamic>) return address;
    if (address is Map) return Map<String, dynamic>.from(address);
    throw const ServerException('Create address response missing address');
  }

  Future<Map<String, dynamic>> updateCustomerAddress(
    int id,
    Map<String, dynamic> body,
  ) async {
    final json = await patchJson('/customer/addresses/$id', body: body);
    final address = json['address'];
    if (address is Map<String, dynamic>) return address;
    if (address is Map) return Map<String, dynamic>.from(address);
    throw const ServerException('Update address response missing address');
  }

  Future<void> deleteCustomerAddress(int id) async {
    await deleteJson('/customer/addresses/$id');
  }

  /// Ops / demo endpoints protected by X-Dispatch-Key.
  Future<Map<String, dynamic>> postDispatchJson(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final res = await _client
        .post(_uri(path), headers: _dispatchHeaders, body: _encodeJson(body))
        .timeout(const Duration(seconds: 20));
    return _decode(res);
  }

  Future<Map<String, dynamic>> getDispatchJson(
    String path, {
    Map<String, String>? query,
  }) async {
    final res = await _client
        .get(_uri(path, query), headers: _dispatchHeaders)
        .timeout(const Duration(seconds: 20));
    return _decode(res);
  }

  /// Email/password login → stores bearer token.
  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final json = await postPublicJson(
      '/auth/login',
      body: {'email': email.trim(), 'password': password},
    );
    final token = json['token']?.toString();
    if (token == null || token.isEmpty) {
      throw const AuthException('Login response missing token');
    }
    accessToken = token;
    return json;
  }

  /// FMS office login (Hub Manager / Admin, username) → stores bearer token.
  Future<Map<String, dynamic>> loginOffice({
    required String username,
    required String password,
  }) async {
    final json = await postPublicJson(
      '/ops/auth/login',
      body: {'username': username.trim(), 'password': password},
    );
    final token = json['token']?.toString();
    if (token == null || token.isEmpty) {
      throw const AuthException('Login response missing token');
    }
    accessToken = token;
    return json;
  }

  /// Register customer, driver, or dispatcher → stores bearer token.
  Future<Map<String, dynamic>> register({
    required String email,
    required String password,
    required String fullName,
    String role = 'customer',
    String? phone,
    List<String>? preferredZones,
    String? referralCode,
  }) async {
    final json = await postPublicJson(
      '/auth/register',
      body: {
        'email': email.trim(),
        'password': password,
        'fullName': fullName.trim(),
        'role': role,
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        if (preferredZones != null && preferredZones.isNotEmpty)
          'preferredZones': preferredZones,
        if (referralCode != null && referralCode.trim().isNotEmpty)
          'referralCode': referralCode.trim(),
      },
    );
    if (json['pendingVerification'] == true) {
      throw PendingVerificationException(
        json['message']?.toString() ??
            'Staff registration received. Wait for admin verification before signing in.',
      );
    }
    final token = json['token']?.toString();
    if (token == null || token.isEmpty) {
      throw const AuthException('Register response missing token');
    }
    accessToken = token;
    return json;
  }

  Future<void> logout({String path = '/auth/logout'}) async {
    try {
      if (accessToken != null && !accessToken!.startsWith('demo:')) {
        await postJson(path);
      }
    } catch (_) {
      // Best-effort revoke.
    } finally {
      accessToken = null;
    }
  }

  Future<List<Map<String, dynamic>>> listCustomerOrders({
    int limit = 50,
  }) async {
    final json = await getJson('/customer/orders', query: {'limit': '$limit'});
    final list = json['orders'];
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> previewCancelCustomerOrder(String cnNo) async {
    final json = await getJson(
      '/customer/orders/${Uri.encodeComponent(cnNo)}/cancel-preview',
    );
    return Map<String, dynamic>.from(json);
  }

  Future<Map<String, dynamic>> getCustomerOrder(String cnNo) async {
    final json = await getJson(
      '/customer/orders/${Uri.encodeComponent(cnNo)}',
    );
    final order = json['order'];
    if (order is Map<String, dynamic>) return order;
    if (order is Map) return Map<String, dynamic>.from(order);
    if (json['cnNo'] != null) return json;
    throw const ServerException('Order response missing order');
  }

  /// Per-CN e-receipt (freight, pay mode, COD) — not FMS monthly invoice PDF.
  Future<Map<String, dynamic>> getCustomerOrderReceipt(String cnNo) async {
    final json = await getJson(
      '/customer/orders/${Uri.encodeComponent(cnNo)}/receipt',
    );
    final receipt = json['receipt'];
    if (receipt is Map<String, dynamic>) return receipt;
    if (receipt is Map) return Map<String, dynamic>.from(receipt);
    throw const ServerException('Receipt response missing receipt');
  }

  Future<Map<String, dynamic>> cancelCustomerOrder(
    String cnNo, {
    String? reason,
    bool confirmNotAddressChange = true,
    bool refundToWallet = true,
  }) async {
    final json = await postJson(
      '/customer/orders/${Uri.encodeComponent(cnNo)}/cancel',
      body: {
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
        'confirmNotAddressChange': confirmNotAddressChange,
        'refundToWallet': refundToWallet,
      },
    );
    final order = json['order'];
    if (order is Map<String, dynamic>) return order;
    if (order is Map) return Map<String, dynamic>.from(order);
    throw const ServerException('Cancel order response missing order');
  }

  Future<Map<String, dynamic>> createCustomerOrder({
    required String recipientName,
    required String address,
    String origin = 'BKI',
    String dest = 'BKI',
    String? originZone,
    String? destinationZone,
    String? senderAddress,
    double? originLat,
    double? originLng,
    double? destinationLat,
    double? destinationLng,
    double weight = 1,
    int pieces = 1,
    double? lengthCm,
    double? widthCm,
    double? heightCm,
    List<Map<String, dynamic>>? parcels,
    String? phone,
    String? senderName,
    String transportMode = 'road',
    String? linehaulMode,
    String? vesselName,
    String? voyageRef,
    String? sailingDate,
    String? portOrigin,
    String? portDestination,
    String payMode = 'PPD',
    double? cashAmt,
    String srvTyp = 'STD',
    String originService = 'ADDRESS_PICKUP',
    String? idempotencyKey,
  }) async {
    final json = await postJson(
      '/customer/orders',
      idempotencyKey: idempotencyKey ?? _uuid.v4(),
      body: {
        'recipientName': recipientName,
        'address': address,
        'origin': origin,
        'dest': dest,
        'originService': originService,
        if (originZone != null && originZone.isNotEmpty)
          'originZone': originZone,
        if (destinationZone != null && destinationZone.isNotEmpty)
          'destinationZone': destinationZone,
        if (senderAddress != null && senderAddress.isNotEmpty)
          'senderAddress': senderAddress,
        if (originLat != null) 'originLat': originLat,
        if (originLng != null) 'originLng': originLng,
        if (destinationLat != null) 'destinationLat': destinationLat,
        if (destinationLng != null) 'destinationLng': destinationLng,
        'weight': weight,
        'pieces': pieces,
        if (parcels != null && parcels.isNotEmpty) 'parcels': parcels,
        if (lengthCm != null) 'lengthCm': lengthCm,
        if (widthCm != null) 'widthCm': widthCm,
        if (heightCm != null) 'heightCm': heightCm,
        if (phone != null) 'phone': phone,
        if (senderName != null) 'senderName': senderName,
        'transportMode': transportMode,
        if (linehaulMode != null && linehaulMode.isNotEmpty)
          'linehaulMode': linehaulMode,
        if (vesselName != null && vesselName.isNotEmpty)
          'vesselName': vesselName,
        if (voyageRef != null && voyageRef.isNotEmpty) 'voyageRef': voyageRef,
        if (sailingDate != null && sailingDate.isNotEmpty)
          'sailingDate': sailingDate,
        if (portOrigin != null && portOrigin.isNotEmpty)
          'portOrigin': portOrigin,
        if (portDestination != null && portDestination.isNotEmpty)
          'portDestination': portDestination,
        'payMode': payMode,
        if (cashAmt != null) 'cashAmt': cashAmt,
        'srvTyp': srvTyp,
      },
    );
    final order = json['order'];
    if (order is Map<String, dynamic>) return order;
    if (order is Map) return Map<String, dynamic>.from(order);
    throw const ServerException('Create order response missing order');
  }

  /// Preview freight for a booking without creating a CN.
  Future<Map<String, dynamic>> quoteCustomerOrder({
    String origin = 'BKI',
    String dest = 'BKI',
    String? originZone,
    String? destinationZone,
    String? senderAddress,
    String? address,
    double weight = 1,
    int pieces = 1,
    double? lengthCm,
    double? widthCm,
    double? heightCm,
    List<Map<String, dynamic>>? parcels,
    String payMode = 'PPD',
    double? cashAmt,
    String srvTyp = 'STD',
    String transportMode = 'road',
    String? linehaulMode,
  }) async {
    final json = await postJson(
      '/customer/orders/quote',
      body: {
        'transportMode': transportMode,
        if (linehaulMode != null && linehaulMode.isNotEmpty)
          'linehaulMode': linehaulMode,
        'origin': origin,
        'dest': dest,
        if (originZone != null && originZone.isNotEmpty)
          'originZone': originZone,
        if (destinationZone != null && destinationZone.isNotEmpty)
          'destinationZone': destinationZone,
        if (senderAddress != null && senderAddress.isNotEmpty)
          'senderAddress': senderAddress,
        if (address != null && address.isNotEmpty) 'address': address,
        'weight': weight,
        'pieces': pieces,
        if (parcels != null && parcels.isNotEmpty) 'parcels': parcels,
        if (lengthCm != null) 'lengthCm': lengthCm,
        if (widthCm != null) 'widthCm': widthCm,
        if (heightCm != null) 'heightCm': heightCm,
        'payMode': payMode,
        if (cashAmt != null) 'cashAmt': cashAmt,
        'srvTyp': srvTyp,
      },
    );
    final quote = json['quote'];
    if (quote is Map<String, dynamic>) return quote;
    if (quote is Map) return Map<String, dynamic>.from(quote);
    throw const ServerException('Quote response missing quote');
  }

  /// Starts gateway payment for a prepaid order in AWAITING_PAYMENT; returns `redirectUrl`.
  Future<Map<String, dynamic>> initiateCustomerPayment(
    String cnNo, {
    String method = 'fpx',
    String returnUrl = '',
  }) {
    return postJson(
      '/customer/orders/${Uri.encodeComponent(cnNo)}/pay/initiate',
      idempotencyKey: _uuid.v4(),
      body: {'method': method, 'returnUrl': returnUrl},
    );
  }

  Future<List<Map<String, dynamic>>> listNotifications() async {
    final json = await getJson('/notifications');
    final list = json['notifications'];
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Map<String, dynamic> _decode(http.Response res) {
    Map<String, dynamic> json = {};
    if (res.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) json = decoded;
      } on FormatException {
        if (res.statusCode < 400) {
          throw ServerException(
            'Unexpected response from server (HTTP ${res.statusCode})',
          );
        }
      }
    }
    if (res.statusCode >= 400) {
      final msg =
          json['error']?.toString() ??
          json['message']?.toString() ??
          'HTTP ${res.statusCode} (${res.request?.url ?? _baseUrl})';
      AppLogger.error('DriverApi error: $msg');
      if (res.statusCode == 401 || res.statusCode == 403) {
        throw AuthException(msg);
      }
      if (res.statusCode == 404) {
        throw NotFoundException(msg);
      }
      throw ServerException(msg);
    }
    return json;
  }

  /// Local demo auth without Firebase / email login.
  void useDemoAuth([String? uid]) {
    accessToken = 'demo:${uid ?? Env.demoDriverUid}';
  }
}
