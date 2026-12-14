import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/order_provider.dart';
import '../../widgets/cravelab_app_bar.dart';
import 'cart_screen.dart';
import 'combo_screen.dart';
import 'menu_screen.dart';
import 'profile_screen.dart';
import 'ticket_screen.dart';

class CustomerShell extends StatefulWidget {
  final int initialIndex;

  const CustomerShell({super.key, this.initialIndex = 0});

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  late int _currentIndex;
  Object? _syncedUser;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, 4);
  }

  void _syncOrderForUser(AuthProvider auth, OrderProvider orderProvider) {
    final currentUser = auth.user;
    if (!auth.isAuthenticated || currentUser == null) {
      _syncedUser = null;
      return;
    }
    if (!identical(_syncedUser, currentUser)) {
      _syncedUser = currentUser;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          orderProvider.loadActiveOrder();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final orderProvider = context.watch<OrderProvider>();
    final cartCount = context.watch<CartProvider>().items.length;

    _syncOrderForUser(auth, orderProvider);

    final activeOrder = auth.isAuthenticated ? orderProvider.activeOrder : null;

    final pages = [
      const MenuScreen(),
      const ComboScreen(),
      const CartScreen(),
      activeOrder != null
          ? TicketScreen(
        key: ValueKey(activeOrder.orderId),
        order: activeOrder,
        onBackToMenu: () => setState(() => _currentIndex = 0),
      )
          : _buildEmptyTicketTab(orderProvider),
      const ProfileScreen(),
    ];

    return Scaffold(
      backgroundColor: AppColors.oat,
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: Container(
        color: AppColors.oat,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.sand, width: 1.2),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x141C1410),
                      blurRadius: 18,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    _buildNavTab(
                      index: 0,
                      label: 'Menu',
                      icon: Icons.local_cafe_outlined,
                      activeIcon: Icons.local_cafe_rounded,
                    ),
                    _buildNavTab(
                      index: 1,
                      label: 'Combos',
                      icon: Icons.local_offer_outlined,
                      activeIcon: Icons.local_offer_rounded,
                    ),
                    _buildNavTab(
                      index: 2,
                      label: 'Cart',
                      icon: Icons.shopping_bag_outlined,
                      activeIcon: Icons.shopping_bag_rounded,
                      badgeCount: cartCount,
                    ),
                    _buildNavTab(
                      index: 3,
                      label: 'Ticket',
                      icon: Icons.receipt_long_outlined,
                      activeIcon: Icons.receipt_long_rounded,
                      showDot: activeOrder != null,
                    ),
                    _buildNavTab(
                      index: 4,
                      label: 'Loyalty',
                      icon: Icons.stars_outlined,
                      activeIcon: Icons.stars_rounded,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavTab({
    required int index,
    required String label,
    required IconData icon,
    required IconData activeIcon,
    int badgeCount = 0,
    bool showDot = false,
  }) {
    final isSelected = _currentIndex == index;
    final contentColor = isSelected ? Colors.white : AppColors.textMuted;

    final iconWidget = Icon(
      isSelected ? activeIcon : icon,
      size: 19,
      color: contentColor,
    );

    Widget badgedIcon = iconWidget;
    if (badgeCount > 0) {
      badgedIcon = Badge.count(
        count: badgeCount,
        backgroundColor: AppColors.caramel,
        textColor: Colors.white,
        child: iconWidget,
      );
    } else if (showDot) {
      badgedIcon = Badge(
        backgroundColor: AppColors.caramel,
        child: iconWidget,
      );
    }

    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() => _currentIndex = index);
          if (index == 3 && context.read<AuthProvider>().isAuthenticated) {
            context.read<OrderProvider>().loadActiveOrder();
          }
        },
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.espresso : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              badgedIcon,
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    color: contentColor,
                    letterSpacing: 0.1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyTicketTab(OrderProvider orderProvider) {
    return Scaffold(
      backgroundColor: AppColors.oat,
      appBar: const CraveLabAppBar(subtitle: 'Live Order Ticket'),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            margin: const EdgeInsets.all(20),
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.sand),
            ),
            child: orderProvider.isLoadingActive
                ? const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: AppColors.espresso),
                SizedBox(height: 16),
                Text(
                  'Checking for active order ticket...',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.espresso,
                  ),
                ),
              ],
            )
                : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.caramel.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.receipt_long_rounded,
                    size: 32,
                    color: AppColors.caramel,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'No Active Order Ticket',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.espresso,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Place an order from the menu to track your live kitchen status and 4-digit handover PIN here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textMuted,
                    height: 1.4,
                  ),
                ),
                if (orderProvider.pollError != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    orderProvider.pollError!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.terracotta,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.espresso,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 14,
                    ),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => setState(() => _currentIndex = 0),
                  child: const Text(
                    'Browse Menu →',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => orderProvider.loadActiveOrder(),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Refresh Ticket'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}