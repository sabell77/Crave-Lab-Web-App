import 'dart:async';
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

  final _tngPhoneController = TextEditingController(text: '012-3456789');
  final _tngPinController = TextEditingController();
  bool _qrConfirmed = false;

  String? _localValidationError;
  String? _processingStage;
  Timer? _qrTimer;
  int _qrSecondsRemaining = 300; // 5-minute QR validity

  final String _requestId =
      '${DateTime.now().millisecondsSinceEpoch}-${Random.secure().nextInt(4294967296)}';

  @override
  void initState() {
    super.initState();
    _qrTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_qrSecondsRemaining > 0) {
        setState(() => _qrSecondsRemaining--);
      } else {
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    _qrTimer?.cancel();
    _tngPhoneController.dispose();
    _tngPinController.dispose();
    super.dispose();
  }

  String get _formattedQrTimer {
    final mins = (_qrSecondsRemaining ~/ 60).toString().padLeft(2, '0');
    final secs = (_qrSecondsRemaining % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  String? _validatePaymentInputs() {
    if (_method == PaymentMethod.tng) {
      if (_tngPhoneController.text.trim().length < 9) {
        return 'Enter a valid mobile number registered with Touch \'n Go eWallet.';
      }
      if (_tngPinController.text.trim().length != 6) {
        return 'Enter your 6-digit Touch \'n Go eWallet PIN.';
      }
    } else if (_method == PaymentMethod.duitnow) {
      if (_qrSecondsRemaining <= 0) {
        return 'DuitNow QR session expired. Tap Refresh QR to generate a new code.';
      }
      if (!_qrConfirmed) {
        return 'Tick the confirmation box after scanning the DuitNow QR code.';
      }
    }
    return null;
  }

  Future<void> _startGatewayFlow(CartProvider cart) async {
    final validationError = _validatePaymentInputs();
    if (validationError != null) {
      setState(() => _localValidationError = validationError);
      return;
    }
    setState(() => _localValidationError = null);

    // Show realistic Payment Gateway Authorization Modal
    final authorized = await _showGatewayAuthorizationDialog(cart);
    if (authorized == null || !mounted) return;

    await _executeCheckout(authorized);
  }

  Future<bool?> _showGatewayAuthorizationDialog(CartProvider cart) {
    final channelTitle = switch (_method) {
      PaymentMethod.tng => "Touch 'n Go eWallet Gateway",
      PaymentMethod.duitnow => 'PayNet DuitNow QR Gateway',
      PaymentMethod.fpx => 'FPX Online Banking ($_bank)',
    };

    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(_method.icon, color: AppColors.espresso),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                channelTitle,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Merchant: CraveLab Campus Cafe',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              'Ref: $_requestId',
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Amount Payable'),
                Text(
                  CurrencyFormatter.format(cart.total),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.espresso,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Confirm authorization to complete payment and dispatch your order directly to the CraveLab kitchen crew.',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Decline / Cancel',
              style: TextStyle(color: AppColors.terracotta),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.verified_user_outlined, size: 18),
            label: const Text('Authorize Payment'),
          ),
        ],
      ),
    );
  }

  Future<void> _executeCheckout(bool succeeded) async {
    final cart = context.read<CartProvider>();
    final orders = context.read<OrderProvider>();

    if (succeeded) {
      setState(() => _processingStage = 'Verifying gateway authorization...');
      await Future.delayed(const Duration(milliseconds: 700));
      if (!mounted) return;
      setState(() => _processingStage = 'Sending order to CraveLab crew queue...');
    }

    final order = await orders.placeOrder(
      requestId: _requestId,
      paymentMethod: _method.code,
      paymentSucceeded: succeeded,
      fulfillment: cart.fulfillment,
      dropOffLocation: cart.dropOffLocation,
      items: cart.toCheckoutItems(),
    );

    if (!mounted) return;
    setState(() => _processingStage = null);

    if (order == null) return;

    cart.clear();
    Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(builder: (_) => TicketScreen(order: order)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final orders = context.watch<OrderProvider>();
    final busy = orders.isPlacing || _processingStage != null;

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
                _fulfillmentBanner(cart),
                const SizedBox(height: 12),
                _summaryCard(cart),
                const SizedBox(height: 20),
                const Text(
                  'Select Payment Method',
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
                            : (_) => setState(() {
                          _method = method;
                          _localValidationError = null;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                _paymentDetailsCard(cart, busy),
                if (_localValidationError != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _localValidationError!,
                    style: const TextStyle(color: AppColors.terracotta),
                  ),
                ],
                if (orders.errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    orders.errorMessage!,
                    style: const TextStyle(color: AppColors.terracotta),
                  ),
                ],
                const SizedBox(height: 16),
                if (busy)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            _processingStage ?? 'Processing payment...',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ElevatedButton.icon(
                    onPressed: () => _startGatewayFlow(cart),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: const Icon(Icons.lock_outline),
                    label: Text(
                      'Pay ${CurrencyFormatter.format(cart.total)}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _fulfillmentBanner(CartProvider cart) {
    final isDelivery = cart.fulfillment == 'delivery';
    return Card(
      child: ListTile(
        leading: Icon(
          isDelivery ? Icons.delivery_dining : Icons.storefront_outlined,
          color: AppColors.espresso,
        ),
        title: Text(
          isDelivery ? 'Campus Delivery' : 'Store Pickup',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          isDelivery
              ? 'Drop-off: ${cart.dropOffLocation}'
              : 'Collect at CraveLab counter with your 4-digit PIN',
          style: const TextStyle(fontSize: 12),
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
            _row('Total Payable', cart.total, bold: true),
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

  Widget _paymentDetailsCard(CartProvider cart, bool busy) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_method == PaymentMethod.tng) ...[
              const Text(
                "Touch 'n Go eWallet Details",
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _tngPhoneController,
                enabled: !busy,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'eWallet Mobile Number',
                  prefixIcon: Icon(Icons.phone_android),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _tngPinController,
                enabled: !busy,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 6,
                decoration: const InputDecoration(
                  labelText: '6-Digit eWallet PIN',
                  hintText: '123456',
                  prefixIcon: Icon(Icons.pin_outlined),
                  border: OutlineInputBorder(),
                  counterText: '',
                ),
              ),
            ] else if (_method == PaymentMethod.duitnow) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'CraveLab Merchant DuitNow QR',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'Expires in $_formattedQrTimer',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.terracotta,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Center(
                child: Column(
                  children: [
                    const Icon(
                      Icons.qr_code_2,
                      size: 112,
                      color: AppColors.espresso,
                    ),
                    Text(
                      'Payable: ${CurrencyFormatter.format(cart.total)}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (_qrSecondsRemaining <= 0)
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                    _qrSecondsRemaining = 300;
                    _qrConfirmed = false;
                  }),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh QR Code'),
                )
              else
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _qrConfirmed,
                  onChanged: busy
                      ? null
                      : (v) => setState(() => _qrConfirmed = v ?? false),
                  title: const Text(
                    'I have scanned and transferred the exact amount',
                    style: TextStyle(fontSize: 13),
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
            ] else ...[
              const Text(
                'Select FPX Bank',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _bank,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.account_balance_outlined),
                ),
                items: [
                  for (final bank in const [
                    'Maybank2u',
                    'CIMB Clicks',
                    'Public Bank',
                    'Bank Islam',
                    'RHB Now',
                    'Hong Leong Connect',
                  ])
                    DropdownMenuItem(value: bank, child: Text(bank)),
                ],
                onChanged: busy
                    ? null
                    : (value) => setState(() => _bank = value!),
              ),
            ],
            const SizedBox(height: 10),
            const Text(
              'Sandbox checkout simulation. Do not enter real banking passwords or PINs.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}