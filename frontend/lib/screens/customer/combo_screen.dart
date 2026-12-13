import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/cart_item_model.dart';
import '../../providers/cart_provider.dart';

import '../../providers/catalog_provider.dart';
import '../../models/combo_model.dart';
import 'combo_customise_screen.dart';

class ComboScreen extends StatefulWidget {
  const ComboScreen({super.key});

  @override
  State<ComboScreen> createState() => _ComboScreenState();
}

class _ComboScreenState extends State<ComboScreen> {
  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      final catalog = context.read<CatalogProvider>();

      if (catalog.combos.isEmpty && !catalog.isLoading) {
        catalog.fetchCombos();
      }
    });
  }

  Future<void> _refreshCombos() async {
    await context.read<CatalogProvider>().fetchCombos();
  }

  Future<void> _openComboCustomiser(Combo combo) async {
    if (!combo.isActive || !combo.isAvailable) return;

    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (context) {
          return ComboCustomiseScreen(combo: combo);
        },
      ),
    );

    if (!mounted || result == null) return;

    context.read<CartProvider>().add(CartItem.fromCustomiser(result));

    final comboName = result['combo_name'] as String;
    final totalPrice = (result['total_price'] as num).toDouble();

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '$comboName added to cart. '
            'Total: RM ${totalPrice.toStringAsFixed(2)}',
          ),
          backgroundColor: const Color(0xFF21150F),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<CatalogProvider>(
      builder: (context, catalog, child) {
        if (catalog.isLoading && catalog.combos.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }

        if (catalog.combos.isEmpty && catalog.errorMessage != null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline, size: 48, color: Colors.red),
                  const SizedBox(height: 12),
                  const Text(
                    'Unable to load combo deals.',
                    style: TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _refreshCombos,
                    child: const Text('Try Again'),
                  ),
                ],
              ),
            ),
          );
        }

        if (catalog.combos.isEmpty) {
          return const Center(child: Text('No combo deals available yet.'));
        }

        return RefreshIndicator(
          onRefresh: _refreshCombos,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Combo Deals',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              const Text(
                'Enjoy more for less with our special combos.',
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 20),
              ...catalog.combos.map((combo) => _buildComboCard(combo)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildComboCard(Combo combo) {
    final available = combo.isActive && combo.isAvailable;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    combo.name,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _availabilityBadge(available),
              ],
            ),
            if (combo.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                combo.description,
                style: const TextStyle(color: Colors.grey),
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              'Included Items',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 8),
            if (combo.items.isEmpty)
              const Text(
                'No item details available.',
                style: TextStyle(color: Colors.grey),
              )
            else
              ...combo.items.map(
                (comboItem) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.restaurant_menu,
                        size: 17,
                        color: Colors.grey,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(comboItem.menuItem.name)),
                      Text('x${comboItem.quantity}'),
                    ],
                  ),
                ),
              ),
            const Divider(height: 24),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Combo Price',
                        style: TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                      Text(
                        'RM ${combo.comboPrice.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                if (combo.savings > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Save RM ${combo.savings.toStringAsFixed(2)}',
                      style: const TextStyle(
                        color: Colors.green,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: available ? () => _openComboCustomiser(combo) : null,
                child: Text(available ? 'Customise Combo' : 'Sold Out'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _availabilityBadge(bool available) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: available
            ? Colors.green.withValues(alpha: 0.12)
            : Colors.red.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        available ? 'In Stock' : 'Sold Out',
        style: TextStyle(
          color: available ? Colors.green : Colors.red,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
