import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:frontend/core/constants/api_constants.dart';
import 'package:frontend/core/services/api_service.dart';
import 'package:frontend/models/menu_item_model.dart';
import 'package:frontend/providers/catalog_provider.dart';
import 'package:frontend/widgets/cravelab_app_bar.dart';
import 'live_queue_screen.dart';

class _PosCartLine {
  final MenuItem item;
  int qty;

  _PosCartLine({required this.item, this.qty = 1});
}

class PosWalkinScreen extends StatefulWidget {
  const PosWalkinScreen({super.key});

  @override
  State<PosWalkinScreen> createState() => _PosWalkinScreenState();
}

class _PosWalkinScreenState extends State<PosWalkinScreen> {
  static const Color _espresso = Color(0xFF1C1410);
  static const Color _matcha = Color(0xFF2E6F40);
  static const Color _caramel = Color(0xFFD97724);
  static const Color _oat = Color(0xFFFAF7F2);
  static const Color _sand = Color(0xFFEAE2D6);
  static const Color _terracotta = Color(0xFFDC2626);

  final List<_PosCartLine> _posCart = [];
  String _selectedCategory = 'All';
  String _paymentMethod = 'Cash'; // 'Cash' | 'DuitNow QR'
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final catalog = context.read<CatalogProvider>();
      if (catalog.menuItems.isEmpty && !catalog.isLoading) {
        catalog.fetchCatalog();
      }
    });
  }

  double get _posTotal =>
      _posCart.fold(0.0, (sum, line) => sum + (line.item.price * line.qty));

  void _addPosItem(MenuItem item) {
    if (!item.isAvailable) return;
    setState(() {
      final idx = _posCart.indexWhere((line) => line.item.itemId == item.itemId);
      if (idx >= 0) {
        _posCart[idx].qty += 1;
      } else {
        _posCart.add(_PosCartLine(item: item));
      }
    });
  }

  void _updateLineQty(_PosCartLine line, int delta) {
    setState(() {
      line.qty += delta;
      if (line.qty <= 0) {
        _posCart.remove(line);
      }
    });
  }

  String _formatItemDetails(MenuItem item) {
    final temp = item.temperature.trim();
    final isDrink = temp.toLowerCase() != 'dessert' && temp.isNotEmpty;
    return isDrink ? '$temp • 50% Sugar' : 'Dessert';
  }

  Future<void> _submitWalkInOrder() async {
    if (_posCart.isEmpty || _isSubmitting) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select walk-in items first.'),
          backgroundColor: _caramel,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final rand = Random();
    final newOrderId = 'CL-${8843 + rand.nextInt(900)}';
    final pinCode = '${1000 + rand.nextInt(9000)}';
    final counterLabel = 'Walk-In Counter #${15 + rand.nextInt(40)}';
    final total = double.parse(_posTotal.toStringAsFixed(2));

    final orderItems = _posCart.map((line) {
      return CafeOrderItem(
        name: line.item.name,
        details: _formatItemDetails(line.item),
        qty: line.qty,
        total: double.parse((line.item.price * line.qty).toStringAsFixed(2)),
      );
    }).toList();

    final createdOrder = CafeOrder(
      orderId: newOrderId,
      source: 'WALK-IN',
      customerName: counterLabel,
      customerPhone: 'Counter',
      items: orderItems,
      fulfilmentMethod: 'pickup',
      fulfilmentDetail: 'Counter Immediate',
      subtotal: total,
      totalPayable: total,
      paymentMethod: _paymentMethod,
      status: 'Preparing',
      pinCode: pinCode,
      timestamp: 'Just now',
    );

    try {
      await ApiService.post('${ApiConstants.baseUrl}/orders/create_walkin.php', {
        'order_id': newOrderId,
        'customer_name': counterLabel,
        'payment_method': _paymentMethod,
        'total_payable': total,
        'pin_code': pinCode,
        'items': _posCart
            .map((line) => {
          'item_id': line.item.itemId,
          'name': line.item.name,
          'details': _formatItemDetails(line.item),
          'qty': line.qty,
          'total': double.parse(
              (line.item.price * line.qty).toStringAsFixed(2)),
        })
            .toList(),
      });
    } catch (_) {
      // Continues with local queue update when offline
    }

    CraveLabOrderStore.orders.insert(0, createdOrder);

    if (!mounted) return;
    setState(() {
      _posCart.clear();
      _isSubmitting = false;
    });

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text(
          'Walk-In Order Sent to Kitchen',
          style: TextStyle(fontWeight: FontWeight.w800, color: _espresso),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Order #$newOrderId ($_paymentMethod) is now in the Live Kitchen Queue.',
              style: const TextStyle(fontSize: 13, color: Color(0xFF57534E)),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _caramel, width: 1.5),
              ),
              child: Column(
                children: [
                  const Text(
                    'HANDOVER PIN',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                      color: Color(0xFF78350F),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    pinCode,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 8,
                      color: _espresso,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('New Walk-In'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _espresso,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const LiveQueueScreen()),
              );
            },
            child: const Text('Open Live Queue →'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogProvider>();
    final filteredCatalog = _selectedCategory == 'All'
        ? catalog.menuItems
        : catalog.menuItems
        .where((i) => i.category == _selectedCategory)
        .toList();

    return Scaffold(
      backgroundColor: _oat,
      appBar: CraveLabAppBar(
        subtitle: 'Walk-In POS (FR-POS-01)',
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const LiveQueueScreen()),
              );
            },
            icon: const Icon(Icons.kitchen_rounded, size: 18, color: _caramel),
            label: const Text(
              'Live Queue',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 860;

          final catalogPane = _buildCatalogPane(
            catalog: catalog,
            items: filteredCatalog,
            isWide: isWide,
          );
          final ticketPane = _buildTicketPane(isWide);

          if (isWide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 6, child: catalogPane),
                Container(width: 1, color: _sand),
                Expanded(flex: 4, child: ticketPane),
              ],
            );
          }

          return SingleChildScrollView(
            child: Column(
              children: [
                catalogPane,
                const Divider(height: 1, color: _sand),
                ticketPane,
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildCatalogPane({
    required CatalogProvider catalog,
    required List<MenuItem> items,
    required bool isWide,
  }) {
    Widget bodyContent;

    if (catalog.isLoading && catalog.menuItems.isEmpty) {
      bodyContent = const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: CircularProgressIndicator(color: _espresso),
        ),
      );
    } else if (catalog.errorMessage != null && catalog.menuItems.isEmpty) {
      bodyContent = Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 36, color: _terracotta),
              const SizedBox(height: 8),
              const Text(
                'Failed to load menu from database',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _espresso,
                ),
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: () => catalog.fetchCatalog(),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    } else if (items.isEmpty) {
      bodyContent = const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 36),
          child: Text(
            'No items available in this category.',
            style: TextStyle(fontSize: 12, color: Color(0xFF78716C)),
          ),
        ),
      );
    } else {
      bodyContent = GridView.builder(
        shrinkWrap: !isWide,
        physics: isWide
            ? const BouncingScrollPhysics()
            : const NeverScrollableScrollPhysics(),
        itemCount: items.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: isWide ? 3 : 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          mainAxisExtent: 86,
        ),
        itemBuilder: (_, idx) {
          final item = items[idx];
          final tempUpper = item.temperature.trim().toUpperCase();
          final tag = tempUpper == 'DESSERT' || tempUpper.isEmpty
              ? 'DSRT'
              : tempUpper;

          return InkWell(
            onTap: item.isAvailable ? () => _addPosItem(item) : null,
            borderRadius: BorderRadius.circular(14),
            child: Opacity(
              opacity: item.isAvailable ? 1.0 : 0.48,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: item.isAvailable ? _oat : const Color(0xFFF5F5F4),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _sand),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _espresso,
                        height: 1.2,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          item.isAvailable
                              ? 'RM ${item.price.toStringAsFixed(2)}'
                              : 'SOLD OUT',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: item.isAvailable ? _caramel : _terracotta,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            tag,
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF57534E),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    }

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'WALK-IN QUICK POS',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: _espresso,
                ),
              ),
              Row(
                children: [
                  const Text(
                    'Tap item to add',
                    style: TextStyle(fontSize: 12, color: Color(0xFF78716C)),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Sync Menu Stock',
                    visualDensity: VisualDensity.compact,
                    onPressed: catalog.isLoading
                        ? null
                        : () => catalog.fetchCatalog(),
                    icon: const Icon(Icons.sync_rounded,
                        size: 18, color: _espresso),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: catalog.categories.map((cat) {
                final selected = _selectedCategory == cat;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(cat),
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedCategory = cat),
                    selectedColor: _espresso,
                    backgroundColor: _oat,
                    labelStyle: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : _espresso,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                      side: const BorderSide(color: _sand),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),
          if (isWide) Expanded(child: bodyContent) else bodyContent,
        ],
      ),
    );
  }

  Widget _buildTicketPane(bool isWide) {
    final ticketCard = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _sand),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Walk-In Ticket',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: _espresso,
                ),
              ),
              if (_posCart.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() => _posCart.clear()),
                  child: const Text(
                    'Clear',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _terracotta,
                    ),
                  ),
                ),
            ],
          ),
          const Divider(color: _sand),
          if (_posCart.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Center(
                child: Text(
                  'No walk-in items selected',
                  style: TextStyle(fontSize: 12, color: Color(0xFFA8A29E)),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _posCart.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, idx) {
                final line = _posCart[idx];
                return Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: _oat,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _sand),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              line.item.name,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _espresso,
                              ),
                            ),
                            Text(
                              'RM ${(line.item.price * line.qty).toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _caramel,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _updateLineQty(line, -1),
                        icon: const Icon(Icons.remove_circle_outline, size: 18),
                      ),
                      Text(
                        '${line.qty}',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _updateLineQty(line, 1),
                        icon: const Icon(Icons.add_circle_outline,
                            size: 18, color: _espresso),
                      ),
                    ],
                  ),
                );
              },
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildPaymentOption('Cash', Icons.payments_outlined),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildPaymentOption('DuitNow QR', Icons.qr_code_2),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _matcha,
                foregroundColor: Colors.white,
                padding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              onPressed: _isSubmitting ? null : _submitWalkInOrder,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Submit Walk-In Order',
                    style:
                    TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    'RM ${_posTotal.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    return Container(
      color: _oat,
      padding: const EdgeInsets.all(20),
      child: isWide ? SingleChildScrollView(child: ticketCard) : ticketCard,
    );
  }

  Widget _buildPaymentOption(String label, IconData icon) {
    final selected = _paymentMethod == label;
    return InkWell(
      onTap: () => setState(() => _paymentMethod = label),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: selected ? _espresso : _oat,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? _espresso : _sand),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: selected ? Colors.white : _espresso),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : _espresso,
              ),
            ),
          ],
        ),
      ),
    );
  }
}