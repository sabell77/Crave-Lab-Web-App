class Addon {
  final int addonId;
  final String name;
  final double price;
  final bool isAvailable;

  const Addon({
    required this.addonId,
    required this.name,
    required this.price,
    required this.isAvailable,
  });

  factory Addon.fromJson(Map<String, dynamic> json) {
    return Addon(
      addonId: (json['addon_id'] as num).toInt(),
      name: json['name'] as String,
      price: (json['price'] as num).toDouble(),
      isAvailable: json['is_available'] == true || json['is_available'] == 1,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'addon_id': addonId,
      'name': name,
      'price': price,
      'is_available': isAvailable,
    };
  }
}
