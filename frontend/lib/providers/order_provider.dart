import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/constants/api_constants.dart';
import '../core/services/api_service.dart';
import '../models/order_model.dart';

class OrderProvider extends ChangeNotifier {
  static const Duration pollInterval = Duration(seconds: 10);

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
      final response = await ApiService.get(
        ApiConstants.memberOrders,
        queryParams: {'page': 1, 'per_page': 5},
      );
      final rawOrders = (response['orders'] as List<dynamic>? ?? const []);
      int? activeId;
      Map<String, dynamic>? activeFallback;

      for (final item in rawOrders) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final status = (map['order_status'] ?? map['status'] ?? '')
            .toString()
            .trim()
            .toLowerCase();
        if (status.isNotEmpty &&
            status != 'completed' &&
            status != 'cancelled') {
          activeId = int.tryParse('${map['order_id'] ?? map['id'] ?? ''}');
          if (activeId != null && activeId > 0) {
            activeFallback = map;
            break;
          }
        }
      }

      if (activeId != null) {
        if (_watchedId != activeId || _order == null) {
          startPolling(activeId);
        } else {
          await refresh();
        }
        // Fallback to summary data if status.php failed to load
        if (_order == null && activeFallback != null) {
          _order = OrderModel.fromJson(activeFallback);
        }
      } else if (_order != null && _order!.isFinished) {
        stopPolling();
      }
    } on ApiException catch (e) {
      _pollError = 'Orders lookup (${e.statusCode}): ${e.message}';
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