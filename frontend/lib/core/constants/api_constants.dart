import 'package:flutter/foundation.dart';

class ApiConstants {
  // Update this single URL when deploying to live hosting
  static const String baseUrl = kDebugMode
      ? 'http://localhost/cravelab/backend/api'
      : 'https://cravelab-g03.infinityfreeapp.com/backend/api';

  // Core Health Check
  static const String health = '$baseUrl/health.php';

  // Auth & Profile
  static const String login = '$baseUrl/auth/login.php';
  static const String register = '$baseUrl/auth/register.php';
  static const String logout = '$baseUrl/auth/logout.php';
  static const String profile = '$baseUrl/auth/profile.php';

  // Menu, Add-Ons & Combos
  static const String menu = '$baseUrl/catalog/menu.php';
  static const String addons = '$baseUrl/catalog/addons.php';
  static const String combos = '$baseUrl/catalog/combos.php';

  // Cart & Checkout
  static const String cart = '$baseUrl/cart/index.php';
  static const String checkout = '$baseUrl/orders/checkout.php';
  static const String orderStatus = '$baseUrl/orders/status.php';

  // Live Orders, POS, Runner & Admin
  static const String orders = '$baseUrl/orders/index.php';
  static const String verifyPin = '$baseUrl/orders/verify_pin.php';
  static const String posCreate = '$baseUrl/pos/create.php';
  static const String runnerOrders = '$baseUrl/runner/orders.php';
  static const String adminStock = '$baseUrl/admin/stock.php';
  static const String adminReports = '$baseUrl/admin/reports.php';

  // Member Dashboard, Profile & Loyalty
  static const String memberProfile = '$baseUrl/member/profile.php';
  static const String memberOrders = '$baseUrl/member/orders.php';
  static const String memberLoyalty = '$baseUrl/member/loyalty.php';
}
