import 'dart:async';
import 'dart:convert';

import 'api_client_factory.dart'
if (dart.library.js_interop) 'api_client_factory_web.dart'
as client_factory;

import 'package:http/http.dart' as http;

typedef JsonMap = Map<String, dynamic>;

class ApiException implements Exception {
  final int statusCode;
  final String message;

  ApiException(this.statusCode, this.message);

  @override
  String toString() => message;
}

class ApiService {
  static final http.Client _client = client_factory.createApiClient();

  static const Duration _timeout = Duration(seconds: 15);

  static Map<String, String> get _defaultHeaders => const {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  static Uri _buildUri(String url, [JsonMap? queryParams]) {
    final uri = Uri.parse(url);

    if (queryParams == null || queryParams.isEmpty) {
      return uri;
    }

    final mergedParams = <String, String>{
      ...uri.queryParameters,
      for (final entry in queryParams.entries)
        if (entry.value != null) entry.key: entry.value.toString(),
    };

    return uri.replace(queryParameters: mergedParams);
  }

  static Future<JsonMap> get(String url, {JsonMap? queryParams}) async {
    try {
      final response = await _client
          .get(_buildUri(url, queryParams), headers: _defaultHeaders)
          .timeout(_timeout);

      return _decodeResponse(response);
    } on TimeoutException {
      throw ApiException(408, 'Server request timed out. Please try again.');
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException(0, 'Network error: Unable to reach CraveLab server.');
    }
  }

  static Future<JsonMap> post(String url, [JsonMap body = const {}]) async {
    try {
      final response = await _client
          .post(
        Uri.parse(url),
        headers: _defaultHeaders,
        body: jsonEncode(body),
      )
          .timeout(_timeout);

      return _decodeResponse(response);
    } on TimeoutException {
      throw ApiException(408, 'Server request timed out. Please try again.');
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException(0, 'Network error: Unable to reach CraveLab server.');
    }
  }

  static Future<JsonMap> put(String url, [JsonMap body = const {}]) async {
    try {
      final response = await _client
          .put(Uri.parse(url), headers: _defaultHeaders, body: jsonEncode(body))
          .timeout(_timeout);

      return _decodeResponse(response);
    } on TimeoutException {
      throw ApiException(408, 'Server request timed out. Please try again.');
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException(0, 'Network error: Unable to reach CraveLab server.');
    }
  }

  static Future<JsonMap> delete(
      String url, {
        JsonMap? queryParams,
        JsonMap? body,
      }) async {
    try {
      final response = await _client
          .delete(
        _buildUri(url, queryParams),
        headers: _defaultHeaders,
        body: body != null ? jsonEncode(body) : null,
      )
          .timeout(_timeout);

      return _decodeResponse(response);
    } on TimeoutException {
      throw ApiException(408, 'Server request timed out. Please try again.');
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException(0, 'Network error: Unable to reach CraveLab server.');
    }
  }

  static JsonMap _decodeResponse(http.Response response) {
    if (response.body.trim().isEmpty) {
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return {'status': 'ok'};
      }

      throw ApiException(
        response.statusCode,
        'Empty server response (${response.statusCode})',
      );
    }

    JsonMap data;

    try {
      final decoded = jsonDecode(response.body);

      if (decoded is JsonMap) {
        data = decoded;
      } else {
        throw ApiException(response.statusCode, 'Unexpected JSON format.');
      }
    } on FormatException {
      throw ApiException(
        response.statusCode,
        'Invalid server response (PHP returned non-JSON output).',
      );
    }

    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        data['status'] != 'error' &&
        data['success'] != false) {
      return data;
    }

    final nestedError = data['error'];
    final nestedMessage = nestedError is Map
        ? nestedError['message']?.toString()
        : null;

    throw ApiException(
      response.statusCode,
      data['message']?.toString() ??
          nestedMessage ??
          'Request failed (${response.statusCode})',
    );
  }
}