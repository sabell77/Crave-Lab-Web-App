import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/addon_model.dart';
import '../../models/combo_model.dart';
import '../../providers/catalog_provider.dart';

class ComboCustomiseScreen extends StatefulWidget {
  final Combo combo;

  const ComboCustomiseScreen({super.key, required this.combo});

  @override
  State<ComboCustomiseScreen> createState() => _ComboCustomiseScreenState();
}

class _ComboCustomiseScreenState extends State<ComboCustomiseScreen> {
  static const Color primaryColor = Color(0xFF21150F);
  static const Color accentColor = Color(0xFFB66B28);
  static const Color backgroundColor = Color(0xFFFAF7F0);

  final Map<int, String> _sweetness = {};
  final Map<int, String> _iceLevels = {};
  final Map<int, Set<int>> _selectedAddons = {};

  double _calculateAddonTotal(List<Addon> addons) {
    double total = 0;

    for (int index = 0; index < widget.combo.items.length; index++) {
      final comboItem = widget.combo.items[index];
      final quantity = comboItem.quantity;
      final selectedIds = _selectedAddons[index] ?? {};
      final allowedAddons = Addon.filterForCategory(
        addons,
        comboItem.menuItem.category,
      );

      for (final addon in allowedAddons) {
        if (selectedIds.contains(addon.addonId)) {
          total += addon.price * quantity;
        }
      }
    }

    return total;
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<CatalogProvider>(
      builder: (context, catalog, child) {
        final availableAddons = catalog.addons
            .where((addon) => addon.isAvailable)
            .toList();

        final addonTotal = _calculateAddonTotal(availableAddons);

        final finalPrice = widget.combo.comboPrice + addonTotal;

        return Scaffold(
          backgroundColor: backgroundColor,
          appBar: AppBar(
            title: const Text(
              'Customise Combo',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            backgroundColor: primaryColor,
            foregroundColor: Colors.white,
          ),
          body: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _buildComboHeader(),
                    const SizedBox(height: 24),
                    const Text(
                      'Customise Your Items',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: primaryColor,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...List.generate(
                      widget.combo.items.length,
                          (index) => _buildItemCustomisation(
                        index,
                        widget.combo.items[index],
                        availableAddons,
                      ),
                    ),
                    const SizedBox(height: 20),
                    _buildPriceSummary(addonTotal, finalPrice),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
              _buildConfirmButton(finalPrice, availableAddons),
            ],
          ),
        );
      },
    );
  }

  Widget _buildComboHeader() {
    final combo = widget.combo;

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
            combo.name,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: primaryColor,
            ),
          ),
          if (combo.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              combo.description,
              style: TextStyle(color: Colors.grey.shade700),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Combo price: RM ${combo.comboPrice.toStringAsFixed(2)}',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: accentColor,
            ),
          ),
          if (combo.savings > 0)
            Text(
              'You save RM ${combo.savings.toStringAsFixed(2)}',
              style: const TextStyle(
                color: Colors.green,
                fontWeight: FontWeight.bold,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildItemCustomisation(
      int index,
      ComboItem comboItem,
      List<Addon> availableAddons,
      ) {
    final item = comboItem.menuItem;
    final temperature = item.temperature.trim().toLowerCase();

    final isDrink = temperature == 'hot' || temperature == 'iced';

    final isIced = temperature == 'iced';

    final selectedSweetness = _sweetness[index] ?? '100%';

    final selectedIce = _iceLevels[index] ?? 'Normal Ice';

    final selectedAddonIds = _selectedAddons[index] ?? <int>{};

    final itemAddons = Addon.filterForCategory(availableAddons, item.category);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.name,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: primaryColor,
                  ),
                ),
              ),
              Text(
                'x${comboItem.quantity}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: accentColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(item.category, style: TextStyle(color: Colors.grey.shade600)),
          if (isDrink) ...[
            const SizedBox(height: 18),
            const Text(
              'Sweetness Level',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            _buildOptions(
              options: const ['0%', '25%', '50%', '75%', '100%'],
              selected: selectedSweetness,
              onSelected: (value) {
                setState(() {
                  _sweetness[index] = value;
                });
              },
            ),
          ],
          if (isIced) ...[
            const SizedBox(height: 18),
            const Text(
              'Ice Level',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            _buildOptions(
              options: const ['No Ice', 'Less Ice', 'Normal Ice', 'Extra Ice'],
              selected: selectedIce,
              onSelected: (value) {
                setState(() {
                  _iceLevels[index] = value;
                });
              },
            ),
          ],
          const SizedBox(height: 18),
          const Text('Add-ons', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (itemAddons.isEmpty)
            const Text(
              'No add-ons available for this item.',
              style: TextStyle(color: Colors.grey),
            )
          else
            ...itemAddons.map((addon) {
              final selected = selectedAddonIds.contains(addon.addonId);

              return CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                activeColor: accentColor,
                value: selected,
                title: Text(addon.name),
                subtitle: Text(
                  '+ RM ${addon.price.toStringAsFixed(2)} per item',
                ),
                onChanged: (value) {
                  setState(() {
                    final updated = Set<int>.from(_selectedAddons[index] ?? {});

                    if (value == true) {
                      updated.add(addon.addonId);
                    } else {
                      updated.remove(addon.addonId);
                    }

                    _selectedAddons[index] = updated;
                  });
                },
              );
            }),
        ],
      ),
    );
  }

  Widget _buildOptions({
    required List<String> options,
    required String selected,
    required ValueChanged<String> onSelected,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((option) {
        final isSelected = selected == option;

        return ChoiceChip(
          label: Text(option),
          selected: isSelected,
          selectedColor: primaryColor,
          backgroundColor: backgroundColor,
          labelStyle: TextStyle(
            color: isSelected ? Colors.white : primaryColor,
            fontWeight: FontWeight.w600,
          ),
          onSelected: (_) => onSelected(option),
        );
      }).toList(),
    );
  }

  Widget _buildPriceSummary(double addonTotal, double finalPrice) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Price Summary',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: primaryColor,
            ),
          ),
          const SizedBox(height: 12),
          _priceRow('Combo price', widget.combo.comboPrice),
          _priceRow('Additional add-ons', addonTotal),
          const Divider(height: 24),
          _priceRow('Final total', finalPrice, isTotal: true),
          if (widget.combo.savings > 0) ...[
            const SizedBox(height: 8),
            Text(
              'Combo savings: RM ${widget.combo.savings.toStringAsFixed(2)}',
              style: const TextStyle(
                color: Colors.green,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _priceRow(String label, double price, {bool isTotal = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: isTotal ? FontWeight.bold : FontWeight.normal,
              fontSize: isTotal ? 16 : 14,
            ),
          ),
          Text(
            'RM ${price.toStringAsFixed(2)}',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: isTotal ? 19 : 14,
              color: isTotal ? accentColor : primaryColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConfirmButton(double finalPrice, List<Addon> availableAddons) {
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
            final customisedItems = List.generate(widget.combo.items.length, (
                index,
                ) {
              final comboItem = widget.combo.items[index];

              final temperature = comboItem.menuItem.temperature
                  .trim()
                  .toLowerCase();

              final isDrink = temperature == 'hot' || temperature == 'iced';

              final isIced = temperature == 'iced';

              final allowedIds = Addon.filterForCategory(
                availableAddons,
                comboItem.menuItem.category,
              ).map((addon) => addon.addonId).toSet();

              return {
                'item_id': comboItem.menuItem.itemId,
                'item_name': comboItem.menuItem.name,
                'quantity': comboItem.quantity,
                'sweetness': isDrink ? (_sweetness[index] ?? '100%') : null,
                'ice_level': isIced
                    ? (_iceLevels[index] ?? 'Normal Ice')
                    : null,
                'addon_ids': (_selectedAddons[index] ?? <int>{})
                    .where(allowedIds.contains)
                    .toList(),
              };
            });

            Navigator.pop(context, {
              'combo_id': widget.combo.comboId,
              'combo_name': widget.combo.name,
              'items': customisedItems,
              'combo_price': widget.combo.comboPrice,
              'addon_total': finalPrice - widget.combo.comboPrice,
              'total_price': finalPrice,
              'savings': widget.combo.savings,
            });
          },
          child: const Text(
            'Confirm Combo Customisation',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }
}