import 'package:flutter/foundation.dart';

import '../core/constants/api_constants.dart';
import '../core/services/api_service.dart';
import '../models/addon_model.dart';
import '../models/combo_model.dart';
import '../models/menu_item_model.dart';

class CatalogProvider extends ChangeNotifier {
  List<MenuItem> _menuItems = [];
  List<Addon> _addons = [];
  List<Combo> _combos = [];

  bool _isLoading = false;
  String? _errorMessage;

  String _selectedCategory = 'All';
  String _searchQuery = '';

  List<MenuItem> get menuItems => _menuItems;
  List<Addon> get addons => _addons;
  List<Combo> get combos => _combos;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  String get selectedCategory => _selectedCategory;
  String get searchQuery => _searchQuery;

  List<String> get categories => const [
    'All',
    'Coffee',
    'Matcha',
    'Milk Tea',
    'Cakes',
    'Brownies',
    'Waffles',
  ];

  List<MenuItem> get filteredMenuItems {
    return _menuItems.where((item) {
      final matchesCategory =
          _selectedCategory == 'All' || item.category == _selectedCategory;

      final query = _searchQuery.toLowerCase();

      final matchesSearch =
          query.isEmpty ||
          item.name.toLowerCase().contains(query) ||
          item.description.toLowerCase().contains(query);

      return matchesCategory && matchesSearch;
    }).toList();
  }

  Future<void> fetchCatalog() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await Future.wait([fetchMenu(), fetchAddons(), fetchCombos()]);
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> fetchMenu() async {
    final response = await ApiService.get(ApiConstants.menu);

    final List<dynamic> data = response['data'] ?? [];

    _menuItems = data
        .map((item) => MenuItem.fromJson(item as Map<String, dynamic>))
        .toList();

    notifyListeners();
  }

  Future<void> fetchAddons() async {
    final response = await ApiService.get(ApiConstants.addons);

    final List<dynamic> data = response['data'] ?? [];

    _addons = data
        .map((item) => Addon.fromJson(item as Map<String, dynamic>))
        .toList();

    notifyListeners();
  }

  Future<void> fetchCombos() async {
    final response = await ApiService.get(ApiConstants.combos);

    final List<dynamic> data = response['data'] ?? [];

    _combos = data
        .map((item) => Combo.fromJson(item as Map<String, dynamic>))
        .toList();

    notifyListeners();
  }

  void setCategory(String category) {
    _selectedCategory = category;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void clearSearch() {
    _searchQuery = '';
    notifyListeners();
  }

  void resetFilters() {
    _selectedCategory = 'All';
    _searchQuery = '';
    notifyListeners();
  }
}
