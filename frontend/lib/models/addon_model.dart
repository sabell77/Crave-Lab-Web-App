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

  bool isAllowedForCategory(String category) {
    final cat = category.trim().toLowerCase();
    final addonName = name.trim().toLowerCase();

    final isBakery = cat.contains('cake') ||
        cat.contains('brownie') ||
        cat.contains('pastry') ||
        cat.contains('dessert') ||
        cat.contains('bakery');
    final isWaffle = cat.contains('waffle');
    final isCoffee = cat.contains('coffee') ||
        cat.contains('espresso') ||
        cat.contains('latte');
    final isTeaOrMatcha = !isBakery &&
        !isWaffle &&
        (cat.contains('matcha') ||
            cat.contains('tea') ||
            cat.contains('chocolate') ||
            cat.contains('non-coffee') ||
            cat.contains('drink') ||
            cat.contains('beverage') ||
            cat.contains('refresh'));
    final isDrink = isCoffee || isTeaOrMatcha;

    if (addonName.contains('espresso')) {
      return isCoffee;
    }
    if (addonName.contains('pearl') || addonName.contains('boba')) {
      return isDrink && !isCoffee;
    }
    if (addonName.contains('waffle')) {
      return isWaffle;
    }
    if (addonName.contains('ice cream')) {
      return isBakery || isWaffle;
    }

    // Shared toppings (e.g., Whipped Cream, Extra Chocolate Sauce)
    return true;
  }

  static List<Addon> filterForCategory(
      Iterable<Addon> addons,
      String category,
      ) {
    return addons
        .where(
          (addon) => addon.isAvailable && addon.isAllowedForCategory(category),
    )
        .toList();
  }

  static List<Addon> filterForCategories(
      Iterable<Addon> addons,
      Iterable<String> categories,
      ) {
    final cats = categories.toList();
    return addons
        .where(
          (addon) =>
      addon.isAvailable &&
          cats.any((category) => addon.isAllowedForCategory(category)),
    )
        .toList();
  }
}