import 'package:flutter/foundation.dart';

import '../models/loyalty_model.dart';
import '../models/member_models.dart';
import '../services/member_service.dart';

enum LoadState { idle, loading, ready, error }

class ProfileSaveResult {
  const ProfileSaveResult.success()
      : success = true,
        message = null,
        fieldErrors = const <String, String>{};

  const ProfileSaveResult.failure(
      this.message, [
        this.fieldErrors = const <String, String>{},
      ]) : success = false;

  final bool success;
  final String? message;
  final Map<String, String> fieldErrors;
}

class MemberProvider extends ChangeNotifier {
  MemberProvider(this._service);

  final MemberService _service;

  MemberProfile? _profile;
  LoyaltySummary? _loyalty;
  final List<OrderSummary> _orders = <OrderSummary>[];
  OrdersPagination? _pagination;

  LoadState _state = LoadState.idle;
  String? _errorMessage;
  bool _sessionExpired = false;
  bool _loadingMore = false;
  String? _moreError;
  bool _saving = false;
  bool _disposed = false;

  MemberProfile? get profile => _profile;
  LoyaltySummary? get loyalty => _loyalty;
  List<OrderSummary> get orders => List<OrderSummary>.unmodifiable(_orders);
  OrdersPagination? get pagination => _pagination;
  LoadState get state => _state;
  String? get errorMessage => _errorMessage;
  bool get sessionExpired => _sessionExpired;
  bool get loadingMore => _loadingMore;
  String? get moreError => _moreError;
  bool get saving => _saving;
  bool get hasMoreOrders => _pagination?.hasMore ?? false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void reset() {
    _profile = null;
    _loyalty = null;
    _orders.clear();
    _pagination = null;
    _state = LoadState.idle;
    _errorMessage = null;
    _sessionExpired = false;
    _loadingMore = false;
    _moreError = null;
    _saving = false;
    _notify();
  }

  Future<void> load() async {
    if (_state == LoadState.loading) return;
    _state = LoadState.loading;
    _errorMessage = null;
    _sessionExpired = false;
    _notify();

    try {
      final results = await Future.wait<dynamic>([
        _service.fetchProfile(),
        _service.fetchLoyalty(),
        _service.fetchOrders(page: 1),
      ]);
      _profile = results[0] as MemberProfile;
      _loyalty = results[1] as LoyaltySummary;
      final page = results[2] as OrdersPage;
      _orders
        ..clear()
        ..addAll(page.orders);
      _pagination = page.pagination;
      _state = LoadState.ready;
    } on MemberApiException catch (e) {
      _state = LoadState.error;
      _errorMessage = e.message;
      _sessionExpired = e.isUnauthorized;
    } catch (_) {
      _state = LoadState.error;
      _errorMessage = 'Something went wrong. Please try again.';
    }
    _notify();
  }

  Future<void> loadMoreOrders() async {
    final pagination = _pagination;
    if (_loadingMore || pagination == null || !pagination.hasMore) return;
    _loadingMore = true;
    _moreError = null;
    _notify();

    try {
      final page = await _service.fetchOrders(page: pagination.page + 1);
      _orders.addAll(page.orders);
      _pagination = page.pagination;
    } on MemberApiException catch (e) {
      _moreError = e.message;
      _sessionExpired = e.isUnauthorized;
    } catch (_) {
      _moreError = "Couldn't load more orders. Please try again.";
    }
    _loadingMore = false;
    _notify();
  }

  Future<ProfileSaveResult> saveProfile({
    required String name,
    required String phone,
    String? defaultLocation,
  }) async {
    if (_saving) {
      return const ProfileSaveResult.failure('Saving is already in progress.');
    }
    _saving = true;
    _notify();

    ProfileSaveResult result;
    try {
      _profile = await _service.updateProfile(
        name: name,
        phone: phone,
        defaultLocation: defaultLocation,
      );
      result = const ProfileSaveResult.success();
    } on MemberApiException catch (e) {
      if (e.isUnauthorized) _sessionExpired = true;
      result = ProfileSaveResult.failure(e.message, e.fieldErrors);
    } catch (_) {
      result = const ProfileSaveResult.failure(
        "Couldn't save. Please try again.",
      );
    }
    _saving = false;
    _notify();
    return result;
  }
}