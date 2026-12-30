import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:frontend/core/constants/api_constants.dart';
import 'package:frontend/core/services/api_service.dart';
import 'package:frontend/providers/auth_provider.dart';
import 'package:frontend/widgets/cravelab_app_bar.dart';
import 'package:frontend/screens/pos/live_queue_screen.dart';

class RunnerDeliveryScreen extends StatefulWidget {
  const RunnerDeliveryScreen({super.key});

  @override
  State<RunnerDeliveryScreen> createState() => _RunnerDeliveryScreenState();
}

class _RunnerDeliveryScreenState extends State<RunnerDeliveryScreen> {
  static const Color _espresso = Color(0xFF1C1410);
  static const Color _matcha = Color(0xFF2E6F40);
  static const Color _caramel = Color(0xFFD97724);
  static const Color _oat = Color(0xFFFAF7F2);
  static const Color _sand = Color(0xFFEAE2D6);
  static const Color _terracotta = Color(0xFFDC2626);

  int _selectedTab = 0; // 0 = Available Jobs, 1 = My Active Drop-Off

  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _syncOrders();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _syncOrders(),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _syncOrders() async {
    try {
      final res = await ApiService.get('${ApiConstants.baseUrl}/orders/list.php');
      if (!mounted || res['orders'] is! List) return;
      final fetched = (res['orders'] as List)
          .map((e) => CafeOrder.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      setState(() {
        CraveLabOrderStore.orders
          ..clear()
          ..addAll(fetched);
      });
    } catch (e) {
      debugPrint('Runner sync failed: $e');
    }
  }

  Future<void> _claimJob(CafeOrder order, String runnerName) async {
    setState(() {
      order.status = 'Out for Delivery';
      order.runnerName = runnerName;
      _selectedTab = 1;
    });

    try {
      await ApiService.post('${ApiConstants.baseUrl}/orders/claim_delivery.php', {
        'order_id': order.orderId,
      });
    } catch (e) {
      await _syncOrders();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not claim the job: $e')),
      );
      return;
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Claimed #${order.orderId}! Status updated to Out for Delivery.',
        ),
        backgroundColor: _matcha,
      ),
    );
  }

  Future<void> _openRunnerPinDialog(CafeOrder order) async {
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
                      'FR-VER-02 Delivery Handover',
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
                      'Verify Delivery #${order.orderId}',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _espresso,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Ask ${order.customerName} at ${order.fulfilmentDetail} for their 4-digit handover PIN. (Demo PIN: ${order.pinCode})',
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
                                'Delivery #${order.orderId} completed! RM 2.00 trip logged.',
                              ),
                              backgroundColor: _matcha,
                            ),
                          );
                        }
                      },
                      child: const Text(
                        'Confirm Drop-Off & Complete Order',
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
    final runnerName =
        context.watch<AuthProvider>().user?.fullName ?? 'Student Runner';

    final availableJobs = CraveLabOrderStore.orders
        .where((o) =>
    o.fulfilmentMethod == 'delivery' && o.status == 'Ready for Delivery')
        .toList();

    final activeDropOffs = CraveLabOrderStore.orders
        .where((o) =>
    o.fulfilmentMethod == 'delivery' &&
        o.status == 'Out for Delivery' &&
        o.runnerName == runnerName)
        .toList();

    return Scaffold(
      backgroundColor: _oat,
      appBar: const CraveLabAppBar(
        subtitle: 'Student Runner • RM 2.00 / Trip',
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            children: [
              // Shift Status Header
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(bottom: BorderSide(color: _sand)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Runner: $runnerName',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _espresso,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFD1FAE5),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            '● On Duty',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: _matcha,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // 2-Tab Switcher
                    Row(
                      children: [
                        Expanded(
                          child: _buildTabButton(
                            index: 0,
                            label: 'Available Jobs (${availableJobs.length})',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildTabButton(
                            index: 1,
                            label:
                            'My Active Drop-Off (${activeDropOffs.length})',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Tab Body
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: _selectedTab == 0
                      ? _buildAvailableJobsList(availableJobs, runnerName)
                      : _buildActiveDropOffsList(activeDropOffs),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabButton({required int index, required String label}) {
    final active = _selectedTab == index;
    return InkWell(
      onTap: () => setState(() => _selectedTab = index),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? _espresso : _oat,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: active ? _espresso : _sand),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: active ? Colors.white : const Color(0xFF57534E),
          ),
        ),
      ),
    );
  }

  Widget _buildAvailableJobsList(List<CafeOrder> jobs, String runnerName) {
    if (jobs.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(36),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _sand),
        ),
        child: const Column(
          children: [
            Icon(Icons.delivery_dining_rounded, size: 42, color: _caramel),
            SizedBox(height: 10),
            Text(
              'No pending campus deliveries',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: _espresso,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'Delivery orders marked "Ready for Runner" in the Live Queue appear here automatically.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Color(0xFF78716C)),
            ),
          ],
        ),
      );
    }

    return Column(
      children: jobs.map((order) {
        final itemsSummary =
        order.items.map((i) => '${i.qty}x ${i.name}').join(', ');

        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _sand),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                  Container(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'READY FOR PICKUP',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF075985),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _oat,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.location_on_rounded,
                            size: 16, color: _terracotta),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            order.fulfilmentDetail,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: _espresso,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Customer: ${order.customerName} (${order.customerPhone})',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF57534E),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      itemsSummary,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF78716C),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _espresso,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  onPressed: () => _claimJob(order, runnerName),
                  child: const Text(
                    'Claim Delivery Job →',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildActiveDropOffsList(List<CafeOrder> active) {
    if (active.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(36),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _sand),
        ),
        child: const Column(
          children: [
            Text(
              'No active delivery in progress',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: _espresso,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'Claim an order from the Available Jobs tab first.',
              style: TextStyle(fontSize: 12, color: Color(0xFF78716C)),
            ),
          ],
        ),
      );
    }

    return Column(
      children: active.map((order) {
        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFF6366F1), width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                  Container(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE0E7FF),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'OUT FOR DELIVERY',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF3730A3),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF2FF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Drop-Off: ${order.fulfilmentDetail}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: _espresso,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Recipient: ${order.customerName}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF44403C),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Contact: ${order.customerPhone}',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF312E81),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _matcha,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  onPressed: () => _openRunnerPinDialog(order),
                  icon: const Icon(Icons.lock_outline_rounded, size: 16),
                  label: Text(
                    'Verify Customer 4-Digit PIN (${order.pinCode}) & Complete',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}