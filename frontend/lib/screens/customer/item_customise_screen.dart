import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/menu_item_model.dart';
import '../../models/addon_model.dart';
import '../../providers/catalog_provider.dart';

class ItemCustomiseScreen extends StatefulWidget {
  final MenuItem item;

  const ItemCustomiseScreen({super.key, required this.item});

  @override
  State<ItemCustomiseScreen> createState() => _ItemCustomiseScreenState();
}

class _ItemCustomiseScreenState extends State<ItemCustomiseScreen> {
  String _sweetness = '100%';
  String _iceLevel = 'Normal Ice';

  final Set<int> _selectedAddons = {};
  int _quantity = 1;

  static const Color primaryColor = Color(0xFF21150F);
  static const Color accentColor = Color(0xFFB66B28);
  static const Color backgroundColor = Color(0xFFFAF7F0);

  // Normalise temperature to handle uppercase and whitespace.
  String get _temperature => widget.item.temperature.trim().toLowerCase();

  bool get _isDrink => _temperature == 'hot' || _temperature == 'iced';

  bool get _isIced => _temperature == 'iced';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: const Text(
          'Customise Your Item',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
      ),
      body: Consumer<CatalogProvider>(
        builder: (context, catalog, child) {
          final availableAddons = Addon.filterForCategory(
            catalog.addons,
            widget.item.category,
          );

          final addonTotal = availableAddons
              .where((addon) => _selectedAddons.contains(addon.addonId))
              .fold<double>(0, (total, addon) => total + addon.price);

          final unitPrice = widget.item.price + addonTotal;
          final totalPrice = unitPrice * _quantity;

          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _buildItemHeader(),

                    const SizedBox(height: 24),

                    if (_isDrink) ...[
                      _buildSectionTitle('Sweetness Level'),
                      const SizedBox(height: 10),
                      _buildSelectionOptions(
                        options: const ['0%', '25%', '50%', '75%', '100%'],
                        selectedValue: _sweetness,
                        onSelected: (value) {
                          setState(() {
                            _sweetness = value;
                          });
                        },
                      ),
                      const SizedBox(height: 24),
                    ],

                    if (_isIced) ...[
                      _buildSectionTitle('Ice Level'),
                      const SizedBox(height: 10),
                      _buildSelectionOptions(
                        options: const [
                          'No Ice',
                          'Less Ice',
                          'Normal Ice',
                          'Extra Ice',
                        ],
                        selectedValue: _iceLevel,
                        onSelected: (value) {
                          setState(() {
                            _iceLevel = value;
                          });
                        },
                      ),
                      const SizedBox(height: 24),
                    ],

                    _buildSectionTitle('Add-ons'),
                    const SizedBox(height: 10),

                    if (catalog.isLoading && catalog.addons.isEmpty)
                      const Center(child: CircularProgressIndicator())
                    else if (catalog.addons.isEmpty)
                      const Text('No add-ons available.')
                    else
                      ...availableAddons.map((addon) => _buildAddonTile(addon)),

                    if (availableAddons.isEmpty && catalog.addons.isNotEmpty)
                      const Text('All add-ons are currently sold out.'),

                    const SizedBox(height: 24),

                    _buildSectionTitle('Quantity'),
                    const SizedBox(height: 10),
                    _buildQuantitySelector(),

                    const SizedBox(height: 24),

                    _buildSectionTitle('Price Summary'),
                    const SizedBox(height: 12),

                    _buildPriceRow('Base price', widget.item.price),

                    _buildPriceRow('Add-ons', addonTotal),

                    const Divider(height: 24),

                    _buildPriceRow('Total', totalPrice, isTotal: true),

                    const SizedBox(height: 20),
                  ],
                ),
              ),

              _buildConfirmButton(totalPrice),
            ],
          );
        },
      ),
    );
  }

  Widget _buildItemHeader() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.item.name,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: primaryColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.item.description,
            style: TextStyle(color: Colors.grey.shade700, fontSize: 14),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                widget.item.category,
                style: const TextStyle(
                  color: accentColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                'RM ${widget.item.price.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: primaryColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: primaryColor,
      ),
    );
  }

  Widget _buildSelectionOptions({
    required List<String> options,
    required String selectedValue,
    required ValueChanged<String> onSelected,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((option) {
        final isSelected = selectedValue == option;

        return ChoiceChip(
          label: Text(option),
          selected: isSelected,
          selectedColor: primaryColor,
          backgroundColor: Colors.white,
          labelStyle: TextStyle(
            color: isSelected ? Colors.white : primaryColor,
            fontWeight: FontWeight.w600,
          ),
          onSelected: (_) => onSelected(option),
        );
      }).toList(),
    );
  }

  Widget _buildAddonTile(Addon addon) {
    final isSelected = _selectedAddons.contains(addon.addonId);

    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      child: CheckboxListTile(
        value: isSelected,
        activeColor: accentColor,
        title: Text(
          addon.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text('+ RM ${addon.price.toStringAsFixed(2)}'),
        onChanged: (selected) {
          setState(() {
            if (selected == true) {
              _selectedAddons.add(addon.addonId);
            } else {
              _selectedAddons.remove(addon.addonId);
            }
          });
        },
      ),
    );
  }

  Widget _buildQuantitySelector() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'Select quantity',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          Row(
            children: [
              IconButton(
                onPressed: _quantity > 1
                    ? () {
                        setState(() {
                          _quantity--;
                        });
                      }
                    : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text(
                '$_quantity',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              IconButton(
                onPressed: () {
                  setState(() {
                    _quantity++;
                  });
                },
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPriceRow(String label, double amount, {bool isTotal = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: isTotal ? 17 : 14,
              fontWeight: isTotal ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            'RM ${amount.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: isTotal ? 19 : 14,
              fontWeight: FontWeight.bold,
              color: isTotal ? accentColor : primaryColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConfirmButton(double totalPrice) {
    return Container(
      padding: const EdgeInsets.all(16),
      color: Colors.white,
      child: SizedBox(
        width: double.infinity,
        height: 52,
        child: ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: primaryColor,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: () {
            Navigator.pop(context, {
              'item_id': widget.item.itemId,
              'item_name': widget.item.name,
              'quantity': _quantity,
              'sweetness': _isDrink ? _sweetness : null,
              'ice_level': _isIced ? _iceLevel : null,
              'addon_ids': _selectedAddons.toList(),
              'unit_price': totalPrice / _quantity,
              'total_price': totalPrice,
            });
          },
          child: const Text(
            'Confirm Customisation',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }
}
