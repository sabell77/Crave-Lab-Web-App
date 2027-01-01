import 'package:flutter/foundation.dart';

import '../core/constants/api_constants.dart';
import '../core/services/api_service.dart';
import '../models/user_model.dart';

class AuthProvider extends ChangeNotifier {
  UserModel? _user;
  bool _isLoading = false;
  bool _hasCheckedSession = false;
  String? _errorMessage;

  // Getters
  UserModel? get user => _user;
  bool get isLoading => _isLoading;
  bool get hasCheckedSession => _hasCheckedSession;
  String? get errorMessage => _errorMessage;

  bool get isAuthenticated => _user != null;
  bool get isLoggedIn => _user != null;
  bool get isGuest => _user == null;

  String get role => _user?.role ?? 'public';

  bool get isCustomer => role == 'customer';
  bool get isAdmin => role == 'admin';
  bool get isCrew => role == 'crew';
  bool get isRunner => role == 'runner';

  // Loading state
  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  // Clear error messages
  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  // Restore active PHP session on app startup / browser refresh
  Future<void> restoreSession() async {
    try {
      final response = await ApiService.get(ApiConstants.profile);

      if (response['status'] == 'ok' && response['user'] is Map) {
        _user = UserModel.fromJson(
          Map<String, dynamic>.from(response['user'] as Map),
        );
      } else {
        _user = null;
      }
    } catch (_) {
      _user = null;
    } finally {
      _hasCheckedSession = true;
      notifyListeners();
    }
  }

  // Register new customer
  Future<bool> register({
    required String fullName,
    required String email,
    required String phoneNumber,
    required String password,
    required bool pdpaConsent,
    String referralCode = '',
  }) async {
    if (_isLoading) return false;

    _errorMessage = null;
    _setLoading(true);

    try {
      final response = await ApiService.post(ApiConstants.register, {
        'full_name': fullName.trim(),
        'email': email.trim(),
        'phone_number': phoneNumber.trim(),
        'password': password,
        'pdpa_consent': pdpaConsent,
        'referral_code': referralCode.trim(),
      });

      if (response['status'] == 'ok') {
        return true;
      }

      _errorMessage = response['message']?.toString() ?? 'Registration failed.';

      return false;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'An unexpected error occurred. Please try again.';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  // Login
  Future<bool> login({required String email, required String password}) async {
    if (_isLoading) return false;

    _errorMessage = null;
    _setLoading(true);

    try {
      final response = await ApiService.post(ApiConstants.login, {
        'email': email.trim(),
        'password': password,
      });

      if (response['status'] == 'ok') {
        _user = UserModel.fromJson(Map<String, dynamic>.from(response['user']));

        return true;
      }

      _errorMessage = response['message']?.toString() ?? 'Login failed.';

      return false;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'An unexpected error occurred. Please try again.';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  // Logout
  Future<bool> logout() async {
    if (_isLoading) return false;

    _errorMessage = null;
    _setLoading(true);

    try {
      final response = await ApiService.post(ApiConstants.logout, {});

      if (response['status'] == 'ok') {
        _user = null;
        return true;
      }

      _errorMessage = response['message']?.toString() ?? 'Logout failed.';

      return false;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'Unable to log out. Please try again.';
      return false;
    } finally {
      _setLoading(false);
    }
  }
}