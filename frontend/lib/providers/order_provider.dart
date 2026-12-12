import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/constants/api_constants.dart';
import '../core/services/api_service.dart';
import '../models/order_model.dart';

class OrderProvider extends ChangeNotifier {
  static const Duration pollInterval = Duration(seconds: 10);

  OrderModel? _order;
  bool _isPlacing = false;
  String? _errorMessage;
  String? _pollError;
  bool? _emailSent;
  Timer? _timer;
  bool _isRefreshing = false;
  int? _watchedId;

  OrderModel? get order => _order;
  bool get isPlacing => _isPlacing;
  String? get errorMessage => _errorMessage;
  String? get pollError => _pollError;

  bool? get emailSent => _emailSent;

  Future<OrderModel?> placeOrder({
    required String requestId,
    required String paymentMethod,
    required bool paymentSucceeded,
    required String fulfillment,
    required String dropOffLocation,
    required List<Map<String, dynamic>> items,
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
      _order = OrderModel.fromJson(
        Map<String, dynamic>.from(response['order'] as Map),
      );
      _emailSent = response['email_sent'] as bool?;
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
      _order = OrderModel.fromJson(
        Map<String, dynamic>.from(response['order'] as Map),
      );
      _pollError = null;
      if (_order!.isFinished) stopPolling();
      notifyListeners();
    } on ApiException catch (e) {
      if (id != _watchedId) return;
      _pollError = e.message;
      if (const [401, 403, 404].contains(e.statusCode)) stopPolling();
      notifyListeners();
    } catch (_) {
      _pollError = 'Could not update the status.';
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
