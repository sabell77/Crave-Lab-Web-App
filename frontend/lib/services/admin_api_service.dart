import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/browser_client.dart' as browser_http;
import 'package:http/http.dart' as http;

class AdminApiService {
  AdminApiService({http.Client? client, this.baseUrl = 'https://cravelab-g03.infinityfreeapp.com/backend'})
      : _client =
      client ??
          (kIsWeb
              ? (browser_http.BrowserClient()..withCredentials = true)
              : http.Client());

  final http.Client _client;
  final String baseUrl;

  Map<String, String> get _headers => const {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  Future<Map<String, dynamic>> _decodeResponse(http.Response res) async {
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 200 &&
        res.statusCode < 300 &&
        decoded['success'] == true) {
      return (decoded['data'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    }
    final err = decoded['error'];
    final message =
        (err is Map<String, dynamic> ? err['message'] : null) ??
            decoded['message'] ??
            'Request failed (${res.statusCode}).';
    throw Exception(message.toString());
  }

  Future<dynamic> fetchReports() async {
    final uri = Uri.parse('$baseUrl/api/admin/reports.php');
    final res = await _client.get(uri, headers: _headers);
    return _decodeResponse(res);
  }

  Future<List<dynamic>> fetchMenuItems() async {
    final uri = Uri.parse('$baseUrl/api/admin/items_crud.php');
    final res = await _client.get(uri, headers: _headers);
    final data = await _decodeResponse(res);
    return (data['items'] as List<dynamic>?) ?? <dynamic>[];
  }

  Future<void> createMenuItem(Map<String, dynamic> payload) async {
    final uri = Uri.parse('$baseUrl/api/admin/items_crud.php');
    final res = await _client.post(
      uri,
      headers: _headers,
      body: jsonEncode(payload),
    );
    await _decodeResponse(res);
    return;
  }

  Future<void> updateMenuItem(Map<String, dynamic> payload) async {
    final uri = Uri.parse('$baseUrl/api/admin/items_crud.php');
    final res = await _client.put(
      uri,
      headers: _headers,
      body: jsonEncode(payload),
    );
    await _decodeResponse(res);
    return;
  }

  Future<void> deleteMenuItem(int itemId) async {
    final uri = Uri.parse('$baseUrl/api/admin/items_crud.php?item_id=$itemId');
    final res = await _client.delete(uri, headers: _headers);
    await _decodeResponse(res);
    return;
  }

  Future<List<dynamic>> fetchMembers() async {
    final uri = Uri.parse('$baseUrl/api/admin/members.php');
    final res = await _client.get(uri, headers: _headers);
    final data = await _decodeResponse(res);
    return (data['members'] as List<dynamic>?) ?? <dynamic>[];
  }

  Future<dynamic> verifyFourDigitCode(String code) async {
    final uri = Uri.parse('$baseUrl/api/admin/verify_code.php');
    final res = await _client.post(
      uri,
      headers: _headers,
      body: jsonEncode({'code': code}),
    );
    return _decodeResponse(res);
  }
}