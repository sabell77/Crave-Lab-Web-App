import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/currency_formatter.dart';
import '../../providers/cart_provider.dart';
import '../../providers/order_provider.dart';
import '../../widgets/cravelab_app_bar.dart';
import 'ticket_screen.dart';

enum PaymentMethod {
  tng('tng', "Touch 'n Go eWallet", Icons.account_balance_wallet_outlined),
  duitnow('duitnow', 'DuitNow QR', Icons.qr_code_2),
  fpx('fpx', 'FPX Online Banking', Icons.account_balance_outlined);

  const PaymentMethod(this.code, this.label, this.icon);

  final String code;
  final String label;
  final IconData icon;
}

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  PaymentMethod _method = PaymentMethod.tng;
  String _bank = 'Maybank2u';

  final String _requestId =
  '${DateTime.now().millisecondsSinceEpoch}-${Random.secure().nextInt(4294967296)}';

  Future<void> _pay(bool succeeded) async {
    final cart = context.read<CartProvider>();
    final orders = context.read<OrderProvider>();

    final order = await orders.placeOrder(
      requestId: _requestId,
      paymentMethod: _method.code,
      paymentSucceeded: succeeded,
      fulfillment: cart.fulfillment,
      dropOffLocation: cart.dropOffLocation,
      items: cart.toCheckoutItems(),
    );
    if (order == null) return;

    cart.clear();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(builder: (_) => TicketScreen(order: order)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final orders = context.watch<OrderProvider>();
    final busy = orders.isPlacing;

    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: const CraveLabAppBar(subtitle: 'Checkout'),
        body: cart.items.isEmpty
            ? const Center(child: Text('Your cart is empty.'))
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _summaryCard(cart),
                      const SizedBox(height: 20),
                      const Text(
                        'Pay with',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final method in PaymentMethod.values)
                            ChoiceChip(
                              avatar: Icon(method.icon, size: 18),
                              label: Text(method.label),
                              selected: _method == method,
                              showCheckmark: false,
                              onSelected: busy
                                  ? null
                                  : (_) => setState(() => _method = method),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _simulatorCard(busy),
                      if (orders.errorMessage != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          orders.errorMessage!,
                          style: const TextStyle(color: AppColors.terracotta),
                        ),
                      ],
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: busy ? null : () => _pay(true),
                        child: busy
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Simulate successful payment'),
                      ),
                      TextButton(
                        onPressed: busy ? null : () => _pay(false),
                        child: const Text('Simulate failed payment'),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _summaryCard(CartProvider cart) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            for (final item in cart.items)
              _row('${item.quantity} × ${item.name}', item.lineTotal),
            const Divider(),
            _row('Subtotal', cart.subtotal),
            if (cart.deliveryFee > 0) _row('Campus delivery', cart.deliveryFee),
            _row('Total', cart.total, bold: true),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, double amount, {bool bold = false}) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w800 : FontWeight.normal,
      fontSize: bold ? 18 : 14,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(CurrencyFormatter.format(amount), style: style),
        ],
      ),
    );
  }

  Widget _simulatorCard(bool busy) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            if (_method == PaymentMethod.fpx)
              DropdownButton<String>(
                value: _bank,
                isExpanded: true,
                items: [
                  for (final bank in const [
                    'Maybank2u',
                    'CIMB Clicks',
                    'Public Bank',
                    'Bank Islam',
                    'RHB Now',
                  ])
                    DropdownMenuItem(value: bank, child: Text(bank)),
                ],
                onChanged: busy
                    ? null
                    : (value) => setState(() => _bank = value!),
              )
            else
              Icon(
                _method == PaymentMethod.duitnow
                    ? Icons.qr_code_2
                    : Icons.phone_iphone,
                size: 88,
                color: AppColors.espresso,
              ),
            const SizedBox(height: 8),
            const Text(
              'Test payment only. No money is charged. Do not enter real bank details.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
