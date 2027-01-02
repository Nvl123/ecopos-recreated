import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'cloud_auth_api.dart';

/// Metadata returned after archiving an export workbook in R2.
class CloudExportArchive {
  const CloudExportArchive({
    required this.key,
    required this.url,
    required this.contentType,
    required this.sizeBytes,
    required this.createdAt,
  });

  factory CloudExportArchive.fromJson(Map<String, dynamic> json) {
    return CloudExportArchive(
      key: json['key'] is String ? json['key'] as String : '',
      url: json['url'] is String ? json['url'] as String : '',
      contentType: json['contentType'] is String
          ? json['contentType'] as String
          : '',
      sizeBytes: json['sizeBytes'] is num
          ? (json['sizeBytes'] as num).round()
          : 0,
      createdAt: json['createdAt'] is num
          ? (json['createdAt'] as num).round()
          : 0,
    );
  }

  final String key;
  final String url;
  final String contentType;
  final int sizeBytes;
  final int createdAt;
}

/// REST client for archiving generated `.xlsx` files to Cloudflare R2.
class CloudExportApi {
  CloudExportApi({
    http.Client? client,
    String? baseUrl,
    this.timeout = const Duration(seconds: 30),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       baseUrl = _normalizeBaseUrl(baseUrl ?? CloudAuthApi.defaultBaseUrl);

  static const String xlsxContentType =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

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

  Future<CloudExportArchive> archiveXlsx({
    required String token,
    required Uint8List bytes,
  }) async {
    final uri = Uri.parse('$baseUrl/exports');
    final headers = <String, String>{
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
      'Content-Type': xlsxContentType,
    };

    http.Response response;
    try {
      response = await _client
          .post(uri, headers: headers, body: bytes)
          .timeout(timeout);
    } on TimeoutException {
      throw const CloudApiException(
        'Unggah arsip ke Cloud terlalu lama. Coba lagi.',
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
            : 'Gagal mengarsipkan ekspor (${response.statusCode}).',
        code: code is String && code.isNotEmpty ? code : 'HTTP_ERROR',
        status: response.statusCode,
      );
    }

    return CloudExportArchive.fromJson(json);
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
