import 'package:flutter/foundation.dart';

import '../models/cart_item_model.dart';

class CartProvider extends ChangeNotifier {
  final List<CartItem> _items = [];
  String _fulfillment = 'pickup';
  String dropOffLocation = '';

  List<CartItem> get items => List.unmodifiable(_items);
  String get fulfillment => _fulfillment;

  double get subtotal =>
      _items.fold(0, (sum, item) => sum + item.lineTotal);
  double get deliveryFee => _fulfillment == 'delivery' ? 2.00 : 0;
  double get total => subtotal + deliveryFee;

  void add(CartItem item) {
    _items.add(item);
    notifyListeners();
  }

  void remove(CartItem item) {
    _items.remove(item);
    notifyListeners();
  }

  void setFulfillment(String value) {
    _fulfillment = value;
    notifyListeners();
  }

  void clear() {
    _items.clear();
    _fulfillment = 'pickup';
    dropOffLocation = '';
    notifyListeners();
  }

  List<Map<String, dynamic>> toCheckoutItems() => [
    for (final item in _items) {...item.selection, 'quantity': item.quantity},
  ];
}
