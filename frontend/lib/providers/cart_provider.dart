import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/cart_item_model.dart';

class CartProvider extends ChangeNotifier {
  static const String _storageKey = 'cravelab_saved_cart';

  final List<CartItem> _items = [];

  String _fulfillment = 'pickup';
  String dropOffLocation = '';

  List<CartItem> get items => List.unmodifiable(_items);

  String get fulfillment => _fulfillment;

  double get subtotal =>
      _items.fold(0, (sum, item) => sum + item.lineTotal);

  double get deliveryFee =>
      _fulfillment == 'delivery' ? 2.00 : 0;

  double get total => subtotal + deliveryFee;

  // Restore the saved cart when the application starts.
  Future<void> loadCart() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedCart = prefs.getString(_storageKey);

      if (savedCart == null) return;

      final decoded = jsonDecode(savedCart);

      if (decoded is! Map<String, dynamic>) return;

      final savedItems = decoded['items'];

      if (savedItems is List) {
        _items.clear();

        for (final savedItem in savedItems) {
          if (savedItem is! Map) continue;

          final data = Map<String, dynamic>.from(savedItem);

          _items.add(
            CartItem(
              name: data['name'] as String,
              unitPrice: (data['unitPrice'] as num).toDouble(),
              quantity: (data['quantity'] as num).toInt(),
              selection: Map<String, dynamic>.from(
                data['selection'] as Map,
              ),
            ),
          );
        }
      }

      final savedFulfillment = decoded['fulfillment'];

      if (savedFulfillment == 'pickup' ||
          savedFulfillment == 'delivery') {
        _fulfillment = savedFulfillment;
      }

      dropOffLocation = decoded['dropOffLocation'] ?? '';

      notifyListeners();
    } catch (e) {
      debugPrint('Could not restore saved cart: $e');
    }
  }

  // Save the current cart to browser/device storage.
  Future<void> _saveCart() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final savedData = {
        'items': [
          for (final item in _items)
            {
              'name': item.name,
              'unitPrice': item.unitPrice,
              'quantity': item.quantity,
              'selection': item.selection,
            },
        ],
        'fulfillment': _fulfillment,
        'dropOffLocation': dropOffLocation,
      };

      await prefs.setString(
        _storageKey,
        jsonEncode(savedData),
      );
    } catch (e) {
      debugPrint('Could not save cart: $e');
    }
  }

  void add(CartItem item) {
    _items.add(item);
    notifyListeners();
    _saveCart();
  }

  void remove(CartItem item) {
    _items.remove(item);
    notifyListeners();
    _saveCart();
  }

  void increaseQuantity(CartItem item) {
    if (item.quantity >= 20) return;

    item.quantity++;
    notifyListeners();
    _saveCart();
  }

  void decreaseQuantity(CartItem item) {
    if (item.quantity <= 1) return;

    item.quantity--;
    notifyListeners();
    _saveCart();
  }

  void setFulfillment(String value) {
    if (value != 'pickup' && value != 'delivery') return;

    _fulfillment = value;
    notifyListeners();
    _saveCart();
  }

  void setDropOffLocation(String value) {
    dropOffLocation = value;
    _saveCart();
  }

  void clear() {
    _items.clear();
    _fulfillment = 'pickup';
    dropOffLocation = '';

    notifyListeners();
    _saveCart();
  }

  List<Map<String, dynamic>> toCheckoutItems() => [
        for (final item in _items)
          {...item.selection, 'quantity': item.quantity},
      ];
}
