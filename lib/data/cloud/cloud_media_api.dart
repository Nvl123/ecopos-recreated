import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'cloud_auth_api.dart';

/// Metadata returned after uploading an image to Cloudflare R2.
class CloudMediaUploadResult {
  const CloudMediaUploadResult({
    required this.key,
    required this.url,
    required this.contentType,
    required this.sizeBytes,
    required this.createdAt,
  });

  factory CloudMediaUploadResult.fromJson(Map<String, dynamic> json) {
    return CloudMediaUploadResult(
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

/// REST client for uploading, downloading, and deleting store media on R2.
class CloudMediaApi {
  CloudMediaApi({
    http.Client? client,
    String? baseUrl,
    this.timeout = const Duration(seconds: 30),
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

  Map<String, dynamic> _decodeJson(String body) {
    if (body.isEmpty) return const {};
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      // Non-JSON response body.
    }
    return const {};
  }

  CloudApiException _httpError(
    http.Response response, {
    required String fallbackMessage,
  }) {
    final json = _decodeJson(response.body);
    final message = json['message'];
    final code = json['error'];
    return CloudApiException(
      message is String && message.isNotEmpty
          ? message
          : '$fallbackMessage (${response.statusCode}).',
      code: code is String && code.isNotEmpty ? code : 'HTTP_ERROR',
      status: response.statusCode,
    );
  }

  /// Uploads raw image bytes (`image/webp`, `image/png`, or `image/jpeg`)
  /// using `POST /media/upload?purpose=<purpose>`.
  Future<CloudMediaUploadResult> uploadImage({
    required String token,
    required Uint8List bytes,
    required String contentType,
    String purpose = 'product',
  }) async {
    final uri = Uri.parse(
      '$baseUrl/media/upload',
    ).replace(queryParameters: {'purpose': purpose});
    final headers = <String, String>{
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
      'Content-Type': contentType,
    };

    http.Response response;
    try {
      response = await _client
          .post(uri, headers: headers, body: bytes)
          .timeout(timeout);
    } on TimeoutException {
      throw const CloudApiException(
        'Unggah gambar ke Cloud terlalu lama. Coba lagi.',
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

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _httpError(
        response,
        fallbackMessage: 'Gagal mengunggah gambar',
      );
    }

    final result = CloudMediaUploadResult.fromJson(_decodeJson(response.body));
    if (result.key.isEmpty) {
      throw const CloudApiException(
        'Respons server tidak memuat kunci gambar.',
        code: 'INVALID_RESPONSE',
      );
    }
    return result;
  }

  /// Downloads media bytes from `GET /media/:key`. Returns `null` on `404`.
  Future<Uint8List?> downloadMedia({
    required String token,
    required String key,
  }) async {
    final uri = Uri.parse('$baseUrl/media/${Uri.encodeComponent(key)}');
    final headers = <String, String>{
      'Authorization': 'Bearer $token',
    };

    http.Response response;
    try {
      response = await _client.get(uri, headers: headers).timeout(timeout);
    } on TimeoutException {
      throw const CloudApiException(
        'Unduh gambar dari Cloud terlalu lama. Coba lagi.',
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

    if (response.statusCode == 404) {
      return null;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _httpError(
        response,
        fallbackMessage: 'Gagal mengunduh gambar',
      );
    }

    return response.bodyBytes;
  }

  /// Deletes media from `DELETE /media/:key`. Ignores `404`.
  Future<bool> deleteMedia({
    required String token,
    required String key,
  }) async {
    final uri = Uri.parse('$baseUrl/media/${Uri.encodeComponent(key)}');
    final headers = <String, String>{
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
    };

    http.Response response;
    try {
      response = await _client.delete(uri, headers: headers).timeout(timeout);
    } on TimeoutException {
      throw const CloudApiException(
        'Hapus gambar di Cloud terlalu lama. Coba lagi.',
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

    if (response.statusCode == 404) return false;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _httpError(
        response,
        fallbackMessage: 'Gagal menghapus gambar',
      );
    }
    return true;
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
