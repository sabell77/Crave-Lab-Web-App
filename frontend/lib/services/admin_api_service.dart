import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/browser_client.dart' as browser_http;
import 'package:http/http.dart' as http;

class AdminApiService {
  AdminApiService({
    http.Client? client,
    this.baseUrl = 'https://cravelab-g03.infinityfreeapp.com/backend',
  }) : _client = client ??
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

  Future<Map<String, dynamic>> fetchTransactionSummary(String endpoint) async {
    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final normalized = endpoint.startsWith('/') ? endpoint : '/$endpoint';
    final apiPath =
    normalized.startsWith('/api/') ? normalized : '/api$normalized';
    final uri = Uri.parse('$cleanBase$apiPath');
    final res = await _client.get(uri, headers: _headers);

    final dynamic decodedRaw;
    try {
      decodedRaw = jsonDecode(res.body);
    } catch (_) {
      throw Exception('Server returned invalid JSON (${res.statusCode}).');
    }

    if (decodedRaw is! Map<String, dynamic>) {
      throw Exception('Unexpected server response (${res.statusCode}).');
    }

    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (decodedRaw['status'] == 'ok') {
        return decodedRaw;
      }
      if (decodedRaw['success'] == true &&
          decodedRaw['data'] is Map<String, dynamic>) {
        return {
          ...(decodedRaw['data'] as Map<String, dynamic>),
          'status': 'ok',
        };
      }
    }

    final err = decodedRaw['error'];
    final message =
        (err is Map<String, dynamic> ? err['message'] : null) ??
            decodedRaw['message'] ??
            'Request failed (${res.statusCode}).';
    throw Exception(message.toString());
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

  Future<Map<String, dynamic>> createMember(
      Map<String, dynamic> payload,
      ) async {
    final uri = Uri.parse('$baseUrl/api/admin/members.php');
    final res = await _client.post(
      uri,
      headers: _headers,
      body: jsonEncode(payload),
    );
    return _decodeResponse(res);
  }

  Future<Map<String, dynamic>> updateMember(
      Map<String, dynamic> payload,
      ) async {
    final uri = Uri.parse('$baseUrl/api/admin/members.php');
    final res = await _client.put(
      uri,
      headers: _headers,
      body: jsonEncode(payload),
    );
    return _decodeResponse(res);
  }

  Future<void> deleteMember(int userId) async {
    final uri = Uri.parse('$baseUrl/api/admin/members.php?user_id=$userId');
    final res = await _client.delete(uri, headers: _headers);
    await _decodeResponse(res);
    return;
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

  Future<Map<String, dynamic>> fetchOrderReceipt(String orderRef) async {
    final encoded = Uri.encodeQueryComponent(orderRef.replaceFirst('#', '').trim());
    // Reuse the same authenticated GET helper (with credentials/session cookies)
    // that calls /admin/transaction_summary.php.
    final res = await fetchTransactionSummary('/orders/receipt.php?order_code=$encoded');
    if (res['status'] != 'ok' || res['receipt'] is! Map) {
      throw Exception(res['message']?.toString() ?? 'Unable to load receipt.');
    }
    return Map<String, dynamic>.from(res['receipt'] as Map);
  }
}