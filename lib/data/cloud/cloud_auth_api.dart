import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'cloud_models.dart';

/// Error returned by the cloud backend or a connectivity failure.
class CloudApiException implements Exception {
  const CloudApiException(
    this.message, {
    this.code = 'UNKNOWN',
    this.status = 0,
  });

  final String message;
  final String code;
  final int status;

  bool get isUnauthorized => status == 401;
  bool get isNetworkError => status == 0;

  @override
  String toString() => 'CloudApiException($code, $status): $message';
}

/// REST client for auth & device pairing endpoints on Cloudflare Workers.
class CloudAuthApi {
  CloudAuthApi({
    http.Client? client,
    String? baseUrl,
    this.timeout = const Duration(seconds: 15),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       baseUrl = _normalizeBaseUrl(baseUrl ?? defaultBaseUrl);

  static const String _envEcoApiBaseUrl = String.fromEnvironment(
    'ECO_API_BASE_URL',
  );
  static const String _envApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
  );
  static const String defaultBaseUrl = _envEcoApiBaseUrl != ''
      ? _envEcoApiBaseUrl
      : (_envApiBaseUrl != '' ? _envApiBaseUrl : 'http://localhost:8787');

  final http.Client _client;
  final bool _ownsClient;
  final String baseUrl;
  final Duration timeout;

  static String _normalizeBaseUrl(String value) {
    final trimmed = value.trim();
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  Future<CloudSession> register({
    required String storeName,
    required String email,
    required String password,
    required String deviceName,
    required String platform,
  }) async {
    final json = await _request(
      'POST',
      '/auth/register',
      body: {
        'storeName': storeName,
        'email': email,
        'password': password,
        'deviceName': deviceName,
        'platform': platform,
      },
    );
    return CloudSession.fromJson(json);
  }

  Future<CloudSession> login({
    required String email,
    required String password,
    required String deviceName,
    required String platform,
  }) async {
    final json = await _request(
      'POST',
      '/auth/login',
      body: {
        'email': email,
        'password': password,
        'deviceName': deviceName,
        'platform': platform,
      },
    );
    return CloudSession.fromJson(json);
  }

  Future<CloudProfile> me(String token) async {
    final json = await _request('GET', '/auth/me', token: token);
    return CloudProfile(
      store: CloudStore.fromJson(
        Map<String, dynamic>.from(json['store'] as Map),
      ),
      device: CloudDevice.fromJson(
        Map<String, dynamic>.from(json['device'] as Map),
      ),
    );
  }

  Future<void> logout(String token) async {
    await _request('POST', '/auth/logout', token: token);
  }

  Future<PairingCodeInfo> createPairingCode(
    String token, {
    int expiresInMinutes = 10,
  }) async {
    final json = await _request(
      'POST',
      '/devices/pairing-codes',
      token: token,
      body: {'expiresInMinutes': expiresInMinutes},
    );
    return PairingCodeInfo.fromJson(json);
  }

  Future<CloudSession> pairDevice({
    required String code,
    required String deviceName,
    required String platform,
  }) async {
    final json = await _request(
      'POST',
      '/devices/pair',
      body: {
        'code': code,
        'name': deviceName,
        'platform': platform,
      },
    );
    return CloudSession.fromJson(json);
  }

  Future<List<CloudDevice>> listDevices(String token) async {
    final json = await _request('GET', '/devices', token: token);
    final rawDevices = json['devices'];
    if (rawDevices is! List) return const [];
    return rawDevices
        .whereType<Map>()
        .map(
          (item) => CloudDevice.fromJson(Map<String, dynamic>.from(item)),
        )
        .toList(growable: false);
  }

  Future<CloudDevice> revokeDevice(String token, String deviceId) async {
    final json = await _request(
      'DELETE',
      '/devices/${Uri.encodeComponent(deviceId)}',
      token: token,
    );
    return CloudDevice.fromJson(
      Map<String, dynamic>.from(json['device'] as Map),
    );
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };

    http.Response response;
    try {
      switch (method) {
        case 'GET':
          response = await _client.get(uri, headers: headers).timeout(timeout);
        case 'POST':
          response = await _client
              .post(
                uri,
                headers: headers,
                body: body == null ? null : jsonEncode(body),
              )
              .timeout(timeout);
        case 'DELETE':
          response = await _client
              .delete(uri, headers: headers)
              .timeout(timeout);
        default:
          throw UnsupportedError('Unsupported HTTP method: $method');
      }
    } on TimeoutException {
      throw const CloudApiException(
        'Koneksi ke server terlalu lama. Coba lagi.',
        code: 'NETWORK_ERROR',
      );
    } on http.ClientException {
      throw const CloudApiException(
        'Tidak dapat terhubung ke server Cloud. Periksa koneksi internet.',
        code: 'NETWORK_ERROR',
      );
    } catch (error) {
      if (error is CloudApiException) rethrow;
      throw const CloudApiException(
        'Tidak dapat terhubung ke server Cloud. Periksa koneksi internet.',
        code: 'NETWORK_ERROR',
      );
    }

    Map<String, dynamic> json = const {};
    if (response.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) {
          json = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        json = const {};
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = json['message'];
      final code = json['error'];
      throw CloudApiException(
        message is String && message.isNotEmpty
            ? message
            : 'Permintaan gagal (${response.statusCode}).',
        code: code is String && code.isNotEmpty ? code : 'HTTP_ERROR',
        status: response.statusCode,
      );
    }

    return json;
  }
}
