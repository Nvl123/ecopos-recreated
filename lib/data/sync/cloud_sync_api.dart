import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../cloud/cloud_auth_api.dart';
import 'sync_models.dart';

/// REST client for `/sync/push` and `/sync/pull` on Cloudflare Workers.
class CloudSyncApi {
  CloudSyncApi({
    http.Client? client,
    String? baseUrl,
    this.timeout = const Duration(seconds: 20),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       baseUrl = _normalizeBaseUrl(baseUrl ?? CloudAuthApi.defaultBaseUrl);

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

  Future<SyncPushResponse> push({
    required String token,
    required List<SyncPushOp> ops,
  }) async {
    final json = await _request(
      'POST',
      '/sync/push',
      token: token,
      body: {'ops': ops.map((op) => op.toJson()).toList(growable: false)},
    );
    return SyncPushResponse.fromJson(json);
  }

  Future<SyncPullResponse> pull({
    required String token,
    required int since,
    String? cursor,
    int limit = 500,
  }) async {
    final params = <String, String>{
      'since': '$since',
      'limit': '$limit',
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    };
    final query = Uri(queryParameters: params).query;
    final json = await _request(
      'GET',
      '/sync/pull?$query',
      token: token,
    );
    return SyncPullResponse.fromJson(json);
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    required String token,
    Map<String, Object?>? body,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final headers = <String, String>{
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
      if (body != null) 'Content-Type': 'application/json',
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
        default:
          throw UnsupportedError('Unsupported HTTP method: $method');
      }
    } on TimeoutException {
      throw const CloudApiException(
        'Sinkronisasi terlalu lama. Periksa koneksi internet.',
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
            : 'Sinkronisasi gagal (${response.statusCode}).',
        code: code is String && code.isNotEmpty ? code : 'HTTP_ERROR',
        status: response.statusCode,
      );
    }

    return json;
  }
}
