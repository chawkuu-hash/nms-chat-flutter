import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'app_config.dart';

class ApiException implements Exception {
  final String message;
  final int statusCode;
  ApiException(this.message, this.statusCode);

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: AppConfig.apiBaseUrl,
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 30),
              headers: const {'Accept': 'application/json'},
            ),
          );

  final Dio _dio;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  static const _tokenKey = 'nms_bearer_token';

  Future<String?> getToken() => _storage.read(key: _tokenKey);
  Future<void> saveToken(String token) =>
      _storage.write(key: _tokenKey, value: token);
  Future<void> clearToken() => _storage.delete(key: _tokenKey);

  Future<dynamic> request(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Object? data,
    FormData? formData,
  }) async {
    try {
      final token = await getToken();
      final response = await _dio.request(
        path,
        data: formData ?? data,
        queryParameters: query,
        options: Options(
          method: method,
          headers: token == null ? null : {'Authorization': 'Bearer $token'},
        ),
      );
      final body = response.data;
      if (body is Map && body['ok'] == true) return body['data'];
      throw ApiException(
        body is Map
            ? (body['error']?.toString() ?? 'Request failed')
            : 'Invalid server response',
        response.statusCode ?? 500,
      );
    } on DioException catch (e) {
      final response = e.response?.data;
      final message = response is Map
          ? response['error']?.toString()
          : e.message;
      throw ApiException(
        message?.isNotEmpty == true ? message! : 'Network request failed',
        e.response?.statusCode ?? 0,
      );
    }
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      request('GET', path, query: query);
  Future<dynamic> post(String path, {Object? data}) =>
      request('POST', path, data: data);
  Future<dynamic> delete(String path) => request('DELETE', path);

  Future<dynamic> upload(String path, Map<String, dynamic> fields) {
    final form = FormData();
    fields.forEach((key, value) {
      if (value is MultipartFile) {
        form.files.add(MapEntry(key, value));
      } else if (value != null) {
        form.fields.add(MapEntry(key, value.toString()));
      }
    });
    return request('POST', path, formData: form);
  }
}
