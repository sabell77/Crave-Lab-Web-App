class CartItem {
  final String name;
  final double unitPrice;
  int quantity;

  final Map<String, dynamic> selection;

  CartItem({
    required this.name,
    required this.unitPrice,
    required this.selection,
    this.quantity = 1,
  });

  double get lineTotal => unitPrice * quantity;

  factory CartItem.fromCustomiser(Map<String, dynamic> result) {
    final isCombo = result['combo_id'] != null;
    final quantity = isCombo ? 1 : result['quantity'] as int;
    final total = (result['total_price'] as num).toDouble();

    return CartItem(
      name: '${isCombo ? result['combo_name'] : result['item_name']}',
      unitPrice: total / quantity,
      quantity: quantity,
      selection: isCombo
          ? {'combo_id': result['combo_id'], 'components': result['items']}
          : {
              'item_id': result['item_id'],
              'sweetness': result['sweetness'],
              'ice_level': result['ice_level'],
              'addon_ids': result['addon_ids'],
            },
    );
  }
}
