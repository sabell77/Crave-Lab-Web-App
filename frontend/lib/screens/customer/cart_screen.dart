import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/currency_formatter.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../widgets/cravelab_app_bar.dart';
import 'checkout_screen.dart';

class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  void _checkout(BuildContext context) {
    final cart = context.read<CartProvider>();
    if (context.read<AuthProvider>().isGuest) {
      Navigator.pushNamed(context, '/register');
      return;
    }
    if (cart.fulfillment == 'delivery' && cart.dropOffLocation.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a delivery location.')),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const CheckoutScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();

    return Scaffold(
      appBar: const CraveLabAppBar(subtitle: 'Cart'),
      body: cart.items.isEmpty
          ? const Center(child: Text('Your cart is empty. Add something tasty.'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final item in cart.items)
                  ListTile(
                    title: Text('${item.quantity} × ${item.name}'),
                    subtitle: Text(CurrencyFormatter.format(item.lineTotal)),
                    trailing: IconButton(
                      tooltip: 'Remove',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => cart.remove(item),
                    ),
                  ),
                SwitchListTile(
                  title: const Text('Campus delivery (+RM 2.00)'),
                  value: cart.fulfillment == 'delivery',
                  onChanged: (on) =>
                      cart.setFulfillment(on ? 'delivery' : 'pickup'),
                ),
                if (cart.fulfillment == 'delivery')
                  TextFormField(
                    initialValue: cart.dropOffLocation,
                    maxLength: 150,
                    decoration: const InputDecoration(
                      labelText: 'Delivery location',
                    ),
                    onChanged: (value) => cart.dropOffLocation = value,
                  ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => _checkout(context),
                  child: Text(
                    'Checkout ${CurrencyFormatter.format(cart.total)}',
                  ),
                ),
              ],
            ),
    );
  }
}
