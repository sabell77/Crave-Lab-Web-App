class MenuItem {
  final int itemId;
  final String name;
  final String category;
  final String temperature;
  final double price;
  final String description;
  final String? imageUrl;
  final bool isAvailable;

  const MenuItem({
    required this.itemId,
    required this.name,
    required this.category,
    required this.temperature,
    required this.price,
    required this.description,
    this.imageUrl,
    required this.isAvailable,
  });

  factory MenuItem.fromJson(Map<String, dynamic> json) {
    return MenuItem(
      itemId: (json['item_id'] as num).toInt(),
      name: json['name'] as String,
      category: json['category'] as String,
      temperature: json['temperature'] as String,
      price: (json['price'] as num).toDouble(),
      description: json['description'] as String? ?? '',
      imageUrl: json['image_url'] as String?,
      isAvailable: json['is_available'] == true || json['is_available'] == 1,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'item_id': itemId,
      'name': name,
      'category': category,
      'temperature': temperature,
      'price': price,
      'description': description,
      'image_url': imageUrl,
      'is_available': isAvailable,
    };
  }
}
