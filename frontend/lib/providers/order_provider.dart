import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/constants/api_constants.dart';
import '../core/services/api_service.dart';
import '../models/member_models.dart';
import '../models/order_model.dart';
import '../services/member_service.dart';

class OrderProvider extends ChangeNotifier {
  static const Duration pollInterval = Duration(seconds: 10);

  final MemberService _memberService = HttpMemberService();

  OrderModel? _order;
  bool _isPlacing = false;
  bool _isLoadingActive = false;
  String? _errorMessage;
  String? _pollError;
  bool? _emailSent;
  Timer? _timer;
  bool _isRefreshing = false;
  int? _watchedId;

  OrderModel? get order => _order;
  OrderModel? get activeOrder =>
      (_order != null && !_order!.isFinished) ? _order : null;
  bool get isPlacing => _isPlacing;
  bool get isLoadingActive => _isLoadingActive;
  String? get errorMessage => _errorMessage;
  String? get pollError => _pollError;
  bool? get emailSent => _emailSent;

  OrderModel _fromSummary(OrderSummary s) {
    return OrderModel(
      orderId: s.orderId,
      orderCode: s.orderCode,
      status: s.status,
      fulfillment: s.fulfilmentType,
      dropOffLocation: null,
      paymentMethod: 'Online',
      pin: '----',
      createdAt: s.createdAt?.toIso8601String() ?? '',
      subtotal: s.subtotal,
      discount: s.discountTotal,
      deliveryFee: s.deliveryFee,
      total: s.total,
      items: s.items
          .map(
            (i) => OrderLine(
          name: i.name,
          quantity: i.quantity,
          lineTotal: i.lineTotal,
          options: i.options,
        ),
      )
          .toList(),
    );
  }

  Future<OrderModel?> placeOrder({
    required String requestId,
    required String paymentMethod,
    required bool paymentSucceeded,
    required String fulfillment,
    required String dropOffLocation,
    required List<dynamic> items,
  }) async {
    if (_isPlacing) return null;
    _isPlacing = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await ApiService.post(ApiConstants.checkout, {
        'request_id': requestId,
        'payment_method': paymentMethod,
        'payment_result': paymentSucceeded ? 'success' : 'failed',
        'fulfillment_method': fulfillment,
        'drop_off_location': dropOffLocation,
        'items': items,
      });
      final rawOrder = response['order'] is Map
          ? Map<String, dynamic>.from(response['order'] as Map)
          : response;
      _order = OrderModel.fromJson(rawOrder);
      _emailSent = response['email_sent'] as bool?;
      startPolling(_order!.orderId);
      return _order;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return null;
    } catch (_) {
      _errorMessage = 'Could not read the server reply. Please try again.';
      return null;
    } finally {
      _isPlacing = false;
      notifyListeners();
    }
  }

  Future<void> loadActiveOrder() async {
    if (_isLoadingActive) return;
    _isLoadingActive = true;
    _pollError = null;
    notifyListeners();

    try {
      final page = await _memberService.fetchOrders(page: 1, perPage: 10);
      OrderSummary? active;
      for (final item in page.orders) {
        if (!item.isCompleted && !item.isCancelled && item.orderId > 0) {
          active = item;
          break;
        }
      }

      if (active != null) {
        _order ??= _fromSummary(active);
        if (_watchedId != active.orderId) {
          startPolling(active.orderId);
        } else {
          await refresh();
        }
      } else if (_order != null && _order!.isFinished) {
        stopPolling();
      }
    } on MemberApiException catch (e) {
      _pollError = 'Orders lookup (${e.statusCode ?? e.code}): ${e.message}';
    } catch (e) {
      _pollError = 'Orders lookup error: $e';
    } finally {
      _isLoadingActive = false;
      notifyListeners();
    }
  }

  void startPolling(int orderId) {
    stopPolling();
    _watchedId = orderId;
    _pollError = null;
    _timer = Timer.periodic(pollInterval, (_) => refresh());
    refresh();
  }

  void stopPolling() {
    _timer?.cancel();
    _timer = null;
    _watchedId = null;
  }

  Future<void> refresh() async {
    final id = _watchedId;
    if (id == null || _isRefreshing) return;
    _isRefreshing = true;

    try {
      final response = await ApiService.get(
        ApiConstants.orderStatus,
        queryParams: {'order_id': id},
      );
      if (id != _watchedId) return;
      final rawOrder = response['order'] is Map
          ? Map<String, dynamic>.from(response['order'] as Map)
          : response;
      _order = OrderModel.fromJson(rawOrder);
      _pollError = null;
      if (_order!.isFinished) stopPolling();
      notifyListeners();
    } on ApiException catch (e) {
      if (id != _watchedId) return;
      _pollError = 'Status (${e.statusCode}): ${e.message}';
      if (const [401, 403, 404].contains(e.statusCode)) stopPolling();
      notifyListeners();
    } catch (e) {
      _pollError = 'Ticket parse error: $e';
      notifyListeners();
    } finally {
      _isRefreshing = false;
    }
  }

  @override
  void dispose() {
    stopPolling();
    super.dispose();
  }
}