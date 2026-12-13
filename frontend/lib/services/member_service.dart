import 'dart:async';
import 'dart:convert';

import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;

import '../core/constants/api_constants.dart';
import '../models/loyalty_model.dart';
import '../models/member_models.dart';

class MemberApiException implements Exception {
  MemberApiException({
    required this.code,
    required this.message,
    this.statusCode,
    this.fieldErrors = const <String, String>{},
  });

  final String code;
  final String message;
  final int? statusCode;
  final Map<String, String> fieldErrors;

  bool get isUnauthorized => statusCode == 401 || code == 'not_logged_in';

  @override
  String toString() => 'MemberApiException($code): $message';
}

abstract class MemberService {
  Future<MemberProfile> fetchProfile();

  Future<MemberProfile> updateProfile({
    required String name,
    required String phone,
    String? defaultLocation,
  });

  Future<LoyaltySummary> fetchLoyalty();

  Future<OrdersPage> fetchOrders({int page = 1, int perPage = 10});
}

class HttpMemberService implements MemberService {
  HttpMemberService({http.Client? client})
    : _client = client ?? (BrowserClient()..withCredentials = true);

  final http.Client _client;

  static const Duration _timeout = Duration(seconds: 15);

  static const Map<String, String> _headers = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  Uri _uri(String endpointUrl, [Map<String, String>? query]) {
    final base = Uri.parse(endpointUrl);
    if (query == null || query.isEmpty) return base;
    return base.replace(queryParameters: {...base.queryParameters, ...query});
  }

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() request,
  ) async {
    final http.Response response;
    try {
      response = await request().timeout(_timeout);
    } on TimeoutException {
      throw MemberApiException(
        code: 'timeout',
        message: 'The server took too long to answer. Please try again.',
      );
    } catch (_) {
      throw MemberApiException(
        code: 'network_error',
        message:
            "Couldn't reach the server. Check your connection and try again.",
      );
    }

    Map<String, dynamic> body;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('not an object');
      }
      body = decoded;
    } catch (_) {
      throw MemberApiException(
        code: 'bad_response',
        message: 'The server sent an unexpected answer. Please try again.',
        statusCode: response.statusCode,
      );
    }

    if (body['success'] == true) {
      final data = body['data'];
      return data is Map<String, dynamic> ? data : <String, dynamic>{};
    }

    final error = body['error'];
    final fields = <String, String>{};
    String code = 'server_error';
    String message = 'Something went wrong. Please try again.';
    if (error is Map<String, dynamic>) {
      code = (error['code'] ?? code).toString();
      message = (error['message'] ?? message).toString();
      final rawFields = error['fields'];
      if (rawFields is Map) {
        rawFields.forEach(
          (key, value) => fields[key.toString()] = value.toString(),
        );
      }
    }
    throw MemberApiException(
      code: code,
      message: message,
      statusCode: response.statusCode,
      fieldErrors: fields,
    );
  }

  @override
  Future<MemberProfile> fetchProfile() async {
    final data = await _send(
      () => _client.get(_uri(ApiConstants.memberProfile), headers: _headers),
    );
    return MemberProfile.fromJson(
      (data['profile'] as Map<String, dynamic>?) ?? <String, dynamic>{},
    );
  }

  @override
  Future<MemberProfile> updateProfile({
    required String name,
    required String phone,
    String? defaultLocation,
  }) async {
    final data = await _send(
      () => _client.post(
        _uri(ApiConstants.memberProfile),
        headers: _headers,
        body: jsonEncode({
          'name': name,
          'phone': phone,
          'default_location': defaultLocation,
        }),
      ),
    );
    return MemberProfile.fromJson(
      (data['profile'] as Map<String, dynamic>?) ?? <String, dynamic>{},
    );
  }

  @override
  Future<LoyaltySummary> fetchLoyalty() async {
    final data = await _send(
      () => _client.get(_uri(ApiConstants.memberLoyalty), headers: _headers),
    );
    return LoyaltySummary.fromJson(data);
  }

  @override
  Future<OrdersPage> fetchOrders({int page = 1, int perPage = 10}) async {
    final data = await _send(
      () => _client.get(
        _uri(ApiConstants.memberOrders, {
          'page': '$page',
          'per_page': '$perPage',
        }),
        headers: _headers,
      ),
    );
    return OrdersPage.fromJson(data);
  }
}

class MockMemberService implements MemberService {
  MockMemberService({
    this.latency = const Duration(milliseconds: 400),
    this.failWith,
  });

  final Duration latency;
  MemberApiException? failWith;

  MemberProfile _profile = MemberProfile(
    userId: 4,
    name: 'Victoria Natasha',
    email: '106646@siswa.unimas.my',
    phone: '+601123456789',
    defaultLocation: 'Main Library Lobby (CAIS)',
    referralCode: 'CRAVE-VIC106',
    memberSince: DateTime.utc(2026, 11, 20, 3, 0),
  );

  Future<void> _delay() async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    final error = failWith;
    if (error != null) throw error;
  }

  @override
  Future<MemberProfile> fetchProfile() async {
    await _delay();
    return _profile;
  }

  @override
  Future<MemberProfile> updateProfile({
    required String name,
    required String phone,
    String? defaultLocation,
  }) async {
    await _delay();
    final normalized = normalizeMyPhone(phone);
    final errors = <String, String>{};
    final nameError = validateName(name);
    if (nameError != null) errors['name'] = nameError;
    if (normalized == null) {
      errors['phone'] =
          'Enter a valid Malaysian mobile number, e.g. 012-3456789.';
    }
    final locationError = validateLocation(defaultLocation);
    if (locationError != null) errors['default_location'] = locationError;
    if (errors.isEmpty && normalized == '+60111111111') {
      throw MemberApiException(
        code: 'phone_taken',
        message: 'That mobile number is already used by another account.',
        statusCode: 409,
        fieldErrors: {
          'phone': 'That mobile number is already used by another account.',
        },
      );
    }
    if (errors.isNotEmpty) {
      throw MemberApiException(
        code: 'validation_failed',
        message: 'Please fix the highlighted fields.',
        statusCode: 422,
        fieldErrors: errors,
      );
    }
    final location = (defaultLocation ?? '').trim();
    _profile = MemberProfile(
      userId: _profile.userId,
      name: name.trim().replaceAll(RegExp(r'\s+'), ' '),
      email: _profile.email,
      phone: normalized,
      defaultLocation: location.isEmpty ? null : location,
      referralCode: _profile.referralCode,
      memberSince: _profile.memberSince,
    );
    return _profile;
  }

  @override
  Future<LoyaltySummary> fetchLoyalty() async {
    await _delay();
    return LoyaltySummary.fromJson(const <String, dynamic>{
      'stamps': {
        'balance': 5,
        'per_rm': 10,
        'tiers': [
          {
            'stamps': 5,
            'label': 'Free topping add-on',
            'max_value': '2.00',
            'reached': true,
          },
          {
            'stamps': 10,
            'label': 'Free beverage',
            'max_value': '11.00',
            'reached': false,
          },
          {
            'stamps': 15,
            'label': 'Free waffle or cake',
            'max_value': '12.00',
            'reach': false,
          },
        ],
        'next_reward': {
          'stamps': 10,
          'stamps_needed': 5,
          'label': 'Free beverage',
        },
        'history': [
          {
            'entry_type': 'earn',
            'stamps': 2,
            'order_code': 'CL-8820',
            'created_at': '2026-11-28T07:30:00Z',
          },
          {
            'entry_type': 'earn',
            'stamps': 3,
            'order_code': 'CL-8801',
            'created_at': '2026-11-20T04:00:00Z',
          },
        ],
      },
      'welcone_voucher': {
        'status': 'available',
        'percent': 20,
        'expires_at': null,
      },
      'credit': {'balance': '3.00'},
      'referral': {
        'code': 'CRAVE-VIC106',
        'invited': 2,
        'rewarded': 1,
        'credit_earned': '3.00',
        'credit_per_referral': '3.00',
      },
    });
  }

  @override
  Future<OrdersPage> fetchOrders({int page = 1, int perPage = 10}) async {
    await _delay();
    return OrdersPage.fromJson(const <String, dynamic>{
      'orders': [
        {
          'order_id': 3,
          'order_code': 'CL-8842',
          'status': 'Preparing',
          'fulfilment_type': 'pickup',
          'subtotal': '34.00',
          'discount_total': '0.00',
          'delivery_fee': '0.00',
          'total': '34.00',
          'stamps_earned': 0,
          'created_at': '2026-12-06T05:06:00Z',
          'items': [
            {
              'name': 'Iced Matcha Latte',
              'quantity': 1,
              'unit_price': '12.50',
              'line_total': '12.50',
              'options': '50% sweetness, Normal Ice, + Pearl / Boba',
            },
          ],
        },
      ],
      'pagination': {'page': 1, 'per_page': 10, 'total': 1, 'total_pages': 1},
    });
  }
}
