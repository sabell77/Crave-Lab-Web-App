import 'menu_item_model.dart';

class Combo {
  final int comboId;
  final String name;
  final String description;
  final double comboPrice;
  final double savings;
  final String? imageUrl;
  final bool isActive;
  final bool isAvailable;
  final List<ComboItem> items;

  const Combo({
    required this.comboId,
    required this.name,
    required this.description,
    required this.comboPrice,
    required this.savings,
    this.imageUrl,
    required this.isActive,
    required this.isAvailable,
    required this.items,
  });

  factory Combo.fromJson(Map<String, dynamic> json) {
    return Combo(
      comboId: (json['combo_id'] as num).toInt(),
      name: json['name'] as String,
      description: json['description'] as String? ?? '',
      comboPrice: (json['combo_price'] as num).toDouble(),
      savings: (json['savings'] as num).toDouble(),
      imageUrl: json['image_url'] as String?,
      isActive: json['is_active'] == true || json['is_active'] == 1,
      isAvailable: json['is_available'] == true || json['is_available'] == 1,
      items: (json['items'] as List<dynamic>? ?? [])
          .map((item) => ComboItem.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'combo_id': comboId,
      'name': name,
      'description': description,
      'combo_price': comboPrice,
      'savings': savings,
      'image_url': imageUrl,
      'is_active': isActive,
      'is_available': isAvailable,
      'items': items.map((item) => item.toJson()).toList(),
    };
  }
}

class ComboItem {
  final MenuItem menuItem;
  final int quantity;

  const ComboItem({required this.menuItem, required this.quantity});

  factory ComboItem.fromJson(Map<String, dynamic> json) {
    return ComboItem(
      menuItem: MenuItem.fromJson(json),
      quantity: (json['quantity'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return {...menuItem.toJson(), 'quantity': quantity};
  }
}
