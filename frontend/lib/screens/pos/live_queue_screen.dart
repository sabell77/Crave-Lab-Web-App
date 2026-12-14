import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:frontend/core/constants/api_constants.dart';
import 'package:frontend/core/services/api_service.dart';
import 'package:frontend/widgets/cravelab_app_bar.dart';
import 'pos_walkin_screen.dart';

class CafeOrderItem {
  final String name;
  final String details;
  final int qty;
  final double total;

  const CafeOrderItem({
    required this.name,
    required this.details,
    required this.qty,
    required this.total,
  });

  factory CafeOrderItem.fromJson(Map<String, dynamic> json) {
    return CafeOrderItem(
      name: json['name']?.toString() ?? '',
      details: json['details']?.toString() ?? 'Standard',
      qty: int.tryParse(json['qty']?.toString() ?? '1') ?? 1,
      total: double.tryParse(json['total']?.toString() ?? '0') ?? 0.0,
    );
  }
}

class CafeOrder {
  final String orderId;
  final String source; // 'ONLINE' | 'WALK-IN'
  final String customerName;
  final String customerPhone;
  final List<CafeOrderItem> items;
  final String fulfilmentMethod; // 'pickup' | 'delivery'
  final String fulfilmentDetail;
  final double subtotal;
  final double discountTotal;
  final double deliveryFee;
  final double totalPayable;
  final String paymentMethod;
  String status; // 'Preparing' | 'Ready for Pickup' | 'Ready for Delivery' | 'Out for Delivery' | 'Completed'
  String? runnerName;
  final String pinCode;
  int verifyAttempts;
  bool locked;
  final String timestamp;

  CafeOrder({
    required this.orderId,
    required this.source,
    required this.customerName,
    required this.customerPhone,
    required this.items,
    required this.fulfilmentMethod,
    required this.fulfilmentDetail,
    required this.subtotal,
    this.discountTotal = 0.0,
    this.deliveryFee = 0.0,
    required this.totalPayable,
    required this.paymentMethod,
    required this.status,
    this.runnerName,
    required this.pinCode,
    this.verifyAttempts = 0,
    this.locked = false,
    required this.timestamp,
  });

  factory CafeOrder.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List<dynamic>?) ?? [];
    return CafeOrder(
      orderId: json['order_id']?.toString() ?? '',
      source: json['source']?.toString() ?? 'ONLINE',
      customerName: json['customer_name']?.toString() ?? 'Customer',
      customerPhone: json['customer_phone']?.toString() ?? '',
      items: rawItems
          .map((e) => CafeOrderItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      fulfilmentMethod: json['fulfilment_method']?.toString() ?? 'pickup',
      fulfilmentDetail: json['fulfilment_detail']?.toString() ?? 'Store Pickup',
      subtotal: double.tryParse(json['subtotal']?.toString() ?? '0') ?? 0.0,
      discountTotal:
      double.tryParse(json['discount_total']?.toString() ?? '0') ?? 0.0,
      deliveryFee:
      double.tryParse(json['delivery_fee']?.toString() ?? '0') ?? 0.0,
      totalPayable:
      double.tryParse(json['total_payable']?.toString() ?? '0') ?? 0.0,
      paymentMethod: json['payment_method']?.toString() ?? 'Cash',
      status: json['status']?.toString() ?? 'Preparing',
      runnerName: json['runner_name']?.toString(),
      pinCode: json['verification_code']?.toString() ?? '1234',
      verifyAttempts:
      int.tryParse(json['verify_attempts']?.toString() ?? '0') ?? 0,
      locked: json['locked'] == true || json['locked'] == 1,
      timestamp: json['created_at']?.toString() ?? 'Just now',
    );
  }
}

/// Shared state across LiveQueueScreen, PosWalkinScreen, and RunnerDeliveryScreen
class CraveLabOrderStore {
  static final List<CafeOrder> orders = [
    CafeOrder(
      orderId: 'CL-8842',
      source: 'ONLINE',
      customerName: 'Victoria Natasha',
      customerPhone: '+60 11-2345 6789',
      items: const [
        CafeOrderItem(
          name: 'Iced Matcha Latte',
          details: 'Iced • 50% Sugar • Regular Ice • +1x Pearl / Boba',
          qty: 1,
          total: 12.50,
        ),
        CafeOrderItem(
          name: 'Burnt Cheesecake',
          details: 'Dessert',
          qty: 1,
          total: 12.00,
        ),
      ],
      fulfilmentMethod: 'pickup',
      fulfilmentDetail: 'Store Pickup (11:45 AM)',
      subtotal: 24.50,
      discountTotal: 4.90,
      totalPayable: 19.60,
      paymentMethod: "Touch 'n Go eWallet",
      status: 'Preparing',
      pinCode: '1306',
      timestamp: '11:32 AM',
    ),
    CafeOrder(
      orderId: 'CL-8841',
      source: 'ONLINE',
      customerName: 'Aiman Hakim',
      customerPhone: '+60 13-889 1022',
      items: const [
        CafeOrderItem(
          name: 'Study Break Pack (Combo)',
          details: 'Classic Milk Tea (30% Sugar) + Classic Chocolate Brownie',
          qty: 1,
          total: 13.50,
        ),
        CafeOrderItem(
          name: 'Iced Americano',
          details: 'Iced • 0% Sugar • Extra Ice',
          qty: 1,
          total: 8.00,
        ),
      ],
      fulfilmentMethod: 'delivery',
      fulfilmentDetail: 'Main Library Lobby (CAIS)',
      subtotal: 21.50,
      deliveryFee: 2.00,
      totalPayable: 23.50,
      paymentMethod: 'DuitNow QR',
      status: 'Ready for Delivery',
      pinCode: '4921',
      timestamp: '11:25 AM',
    ),
    CafeOrder(
      orderId: 'CL-8840',
      source: 'WALK-IN',
      customerName: 'Walk-In Counter #14',
      customerPhone: 'Counter',
      items: const [
        CafeOrderItem(
          name: 'Café Latte',
          details: 'Hot • 50% Sugar',
          qty: 2,
          total: 18.00,
        ),
      ],
      fulfilmentMethod: 'pickup',
      fulfilmentDetail: 'Counter Immediate',
      subtotal: 18.00,
      totalPayable: 18.00,
      paymentMethod: 'Cash',
      status: 'Ready for Pickup',
      pinCode: '7750',
      timestamp: '11:18 AM',
    ),
  ];
}

class LiveQueueScreen extends StatefulWidget {
  const LiveQueueScreen({super.key});

  @override
  State<LiveQueueScreen> createState() => _LiveQueueScreenState();
}

class _LiveQueueScreenState extends State<LiveQueueScreen> {
  static const Color _espresso = Color(0xFF1C1410);
  static const Color _matcha = Color(0xFF2E6F40);
  static const Color _caramel = Color(0xFFD97724);
  static const Color _oat = Color(0xFFFAF7F2);
  static const Color _sand = Color(0xFFEAE2D6);
  static const Color _terracotta = Color(0xFFDC2626);

  Timer? _pollTimer;
  String _selectedFilter = 'All'; // 'All' | 'Preparing' | 'Ready'
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    _syncOrdersFromBackend();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 10),
          (_) => _syncOrdersFromBackend(),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _syncOrdersFromBackend() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);
    try {
      final res = await ApiService.get('${ApiConstants.baseUrl}/orders/list.php');
      if (res['status'] == 'ok' && res['orders'] is List) {
        final fetched = (res['orders'] as List)
            .map((e) => CafeOrder.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        if (mounted) {
          setState(() {
            CraveLabOrderStore.orders
              ..clear()
              ..addAll(fetched);
          });
        }
      }
    } catch (_) {
      // Fall back seamlessly to local CraveLabOrderStore when API endpoint is offline
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  Future<void> _markOrderReady(CafeOrder order) async {
    final nextStatus = order.fulfilmentMethod == 'delivery'
        ? 'Ready for Delivery'
        : 'Ready for Pickup';

    setState(() => order.status = nextStatus);

    try {
      await ApiService.post('${ApiConstants.baseUrl}/orders/update_status.php', {
        'order_id': order.orderId,
        'status': nextStatus,
      });
    } catch (_) {}

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Order #${order.orderId} marked "$nextStatus"'),
        backgroundColor: _espresso,
      ),
    );
  }

  Future<void> _openVerifyPinDialog(CafeOrder order) async {
    final pinController = TextEditingController();
    String? errorText;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: const BorderSide(color: _sand),
              ),
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'FR-VER-02 Handover Check',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF78350F),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
              content: SizedBox(
                width: 360,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Verify Order #${order.orderId}',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _espresso,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Ask ${order.customerName} for their 4-digit handover code. (Demo PIN: ${order.pinCode})',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF57534E),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (order.locked)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: const Text(
                          'Verification locked after 5 failed attempts (FR-VER-03). Admin override required.',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _terracotta,
                          ),
                        ),
                      )
                    else ...[
                      TextField(
                        controller: pinController,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        autofocus: true,
                        textAlign: TextAlign.center,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 14,
                          color: _espresso,
                        ),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: '••••',
                          filled: true,
                          fillColor: _oat,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide:
                            const BorderSide(color: _espresso, width: 2),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide:
                            const BorderSide(color: _espresso, width: 2),
                          ),
                        ),
                      ),
                      if (errorText != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          errorText!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _terracotta,
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              actions: [
                if (!order.locked)
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _matcha,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      onPressed: () async {
                        final entered = pinController.text.trim();
                        if (entered != order.pinCode) {
                          setDialogState(() {
                            order.verifyAttempts += 1;
                            if (order.verifyAttempts >= 5) {
                              order.locked = true;
                            } else {
                              errorText =
                              'Incorrect 4-digit code. Attempt ${order.verifyAttempts}/5 (FR-VER-03).';
                            }
                          });
                          return;
                        }

                        setState(() => order.status = 'Completed');
                        try {
                          await ApiService.post(
                            '${ApiConstants.baseUrl}/orders/verify_pin.php',
                            {'order_id': order.orderId, 'pin': entered},
                          );
                        } catch (_) {}

                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Order #${order.orderId} verified & marked Completed!',
                              ),
                              backgroundColor: _matcha,
                            ),
                          );
                        }
                      },
                      child: const Text(
                        'Confirm Handover & Complete Order',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeOrders = CraveLabOrderStore.orders
        .where((o) => o.status != 'Completed')
        .where((o) {
      if (_selectedFilter == 'Preparing') return o.status == 'Preparing';
      if (_selectedFilter == 'Ready') {
        return o.status == 'Ready for Pickup' ||
            o.status == 'Ready for Delivery';
      }
      return true;
    }).toList();

    final completedOrders = CraveLabOrderStore.orders
        .where((o) => o.status == 'Completed')
        .toList();

    return Scaffold(
      backgroundColor: _oat,
      appBar: CraveLabAppBar(
        subtitle: 'Live Kitchen Queue',
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PosWalkinScreen()),
              ).then((_) => setState(() {}));
            },
            icon: const Icon(Icons.point_of_sale_rounded,
                size: 18, color: _caramel),
            label: const Text(
              'Walk-In POS',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: 'Sync Queue Now',
            onPressed: _syncOrdersFromBackend,
            icon: _isSyncing
                ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
                : const Icon(Icons.refresh_rounded, color: Colors.white),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 820;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'UNIFIED LIVE KITCHEN QUEUE',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.6,
                                  color: _espresso,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Synchronised Online & Walk-In orders • Verify 4-digit PIN upon handover',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF78716C),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: _caramel.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${activeOrders.length} Active',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: _caramel,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      children: ['All', 'Preparing', 'Ready'].map((filter) {
                        final selected = _selectedFilter == filter;
                        return ChoiceChip(
                          label: Text(filter),
                          selected: selected,
                          onSelected: (_) =>
                              setState(() => _selectedFilter = filter),
                          selectedColor: _espresso,
                          backgroundColor: Colors.white,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: selected ? Colors.white : _espresso,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                            side: const BorderSide(color: _sand),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18),
                    if (activeOrders.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(36),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: _sand),
                        ),
                        child: const Column(
                          children: [
                            Icon(Icons.check_circle_outline_rounded,
                                size: 40, color: _matcha),
                            SizedBox(height: 10),
                            Text(
                              'No active orders in this queue',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: _espresso,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: activeOrders.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: isWide ? 2 : 1,
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 16,
                          mainAxisExtent: 265,
                        ),
                        itemBuilder: (_, idx) =>
                            _buildOrderCard(activeOrders[idx]),
                      ),
                    if (completedOrders.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      Text(
                        'RECENTLY COMPLETED (${completedOrders.length})',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF78716C),
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: completedOrders.map((c) {
                          return Chip(
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: _sand),
                            label: Text(
                              '✓ #${c.orderId} (RM ${c.totalPayable.toStringAsFixed(2)})',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                color: Color(0xFF57534E),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildOrderCard(CafeOrder order) {
    final isOnline = order.source == 'ONLINE';
    final isPreparing = order.status == 'Preparing';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _sand),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F1C1410),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(
                    '#${order.orderId}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _espresso,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: isOnline
                          ? const Color(0xFFE0E7FF)
                          : const Color(0xFFE7E5E4),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      order.source,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: isOnline
                            ? const Color(0xFF3730A3)
                            : const Color(0xFF44403C),
                      ),
                    ),
                  ),
                ],
              ),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: isPreparing
                      ? const Color(0xFFFEF3C7)
                      : const Color(0xFFD1FAE5),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  order.status,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: isPreparing ? const Color(0xFF78350F) : _matcha,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              text: '${order.customerName} • ',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF44403C),
              ),
              children: [
                TextSpan(
                  text: order.fulfilmentDetail,
                  style: const TextStyle(color: _caramel),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _oat,
                borderRadius: BorderRadius.circular(14),
              ),
              child: ListView.separated(
                itemCount: order.items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (_, idx) {
                  final item = order.items[idx];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${item.qty}x ${item.name}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _espresso,
                        ),
                      ),
                      Text(
                        item.details,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF92400E),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: isPreparing
                ? ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _espresso,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              onPressed: () => _markOrderReady(order),
              child: Text(
                order.fulfilmentMethod == 'delivery'
                    ? 'Mark Ready for Runner →'
                    : 'Mark Ready for Pickup →',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
                : ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _matcha,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              onPressed: () => _openVerifyPinDialog(order),
              icon: const Icon(Icons.lock_outline_rounded, size: 16),
              label: Text(
                'Verify 4-Digit PIN (${order.pinCode})',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}