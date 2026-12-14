import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/currency_formatter.dart';
import '../../models/loyalty_model.dart';
import '../../models/member_models.dart';
import '../../providers/auth_provider.dart';
import '../../providers/member_provider.dart';
import '../../widgets/cravelab_app_bar.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.onLoginRequested});

  final VoidCallback? onLoginRequested;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Object? _loadedForUser;

  void _syncAccount(AuthProvider auth, MemberProvider provider) {
    final currentUser = auth.user;

    if (!auth.isAuthenticated || currentUser == null) {
      if (_loadedForUser != null || provider.profile != null) {
        _loadedForUser = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) provider.reset();
        });
      }
      return;
    }

    if (!identical(_loadedForUser, currentUser)) {
      _loadedForUser = currentUser;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        provider.reset();
        provider.load();
      });
    }
  }

  void _goToLogin(BuildContext context) {
    if (widget.onLoginRequested != null) {
      widget.onLoginRequested!();
      return;
    }
    Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final provider = context.watch<MemberProvider>();

    _syncAccount(auth, provider);

    return Scaffold(
      backgroundColor: AppColors.oat,
      appBar: const CraveLabAppBar(subtitle: 'My Account'),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: !auth.isAuthenticated
                ? _MessagePanel(
              title: 'Join CraveLab Rewards',
              message:
              'Sign in or create an account to earn loyalty stamps, unlock free drinks, and track your referral credits.',
              buttonLabel: 'Sign In / Register',
              onPressed: () => _goToLogin(context),
            )
                : _buildBody(context, provider),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, MemberProvider provider) {
    if (provider.sessionExpired) {
      return _MessagePanel(
        title: 'Your session has expired',
        message: 'Please log in again to see your account.',
        buttonLabel: 'Log in',
        onPressed: () => _goToLogin(context),
      );
    }

    final profile = provider.profile;
    final loyalty = provider.loyalty;

    if (provider.state == LoadState.error && profile == null) {
      return _MessagePanel(
        title: "Couldn't load your account",
        message: provider.errorMessage ?? 'Please try again.',
        buttonLabel: 'Try again',
        onPressed: provider.load,
      );
    }

    if (profile == null || loyalty == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.espresso),
      );
    }

    return RefreshIndicator(
      color: AppColors.espresso,
      onRefresh: provider.load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _ProfileHeader(
            profile: profile,
            onEdit: () => _openEditSheet(context, provider, profile),
          ),
          const SizedBox(height: 16),
          _StampCard(loyalty: loyalty),
          const SizedBox(height: 16),
          _PerksRow(loyalty: loyalty),
          const SizedBox(height: 16),
          _ReferralCard(referral: loyalty.referral),
          const SizedBox(height: 24),
          _OrderHistory(provider: provider),
        ],
      ),
    );
  }

  Future<void> _openEditSheet(
      BuildContext context,
      MemberProvider provider,
      MemberProfile profile,
      ) async {
    final messenger = ScaffoldMessenger.of(context);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.cream,
      builder: (sheetContext) =>
          _EditProfileSheet(provider: provider, profile: profile),
    );
    if (saved == true) {
      messenger.showSnackBar(const SnackBar(content: Text('Profile updated.')));
    }
  }
}

class _MessagePanel extends StatelessWidget {
  const _MessagePanel({
    required this.title,
    required this.message,
    required this.buttonLabel,
    required this.onPressed,
  });

  final String title;
  final String message;
  final String buttonLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.sand),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppColors.espresso,
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, height: 1.4),
            ),
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.espresso,
                minimumSize: const Size(180, 48),
              ),
              onPressed: onPressed,
              child: Text(buttonLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.profile, required this.onEdit});

  final MemberProfile profile;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final since = profile.memberSince;
    final details = <String>[
      if ((profile.phone ?? '').isNotEmpty) profile.phone!,
      if ((profile.defaultLocation ?? '').isNotEmpty)
        'Delivers to ${profile.defaultLocation}',
      if (since != null) 'Member since ${formatMyDate(since)}',
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.espresso,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: AppColors.caramel,
                child: Text(
                  profile.initials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 20,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      profile.email,
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white70),
                  minimumSize: const Size(48, 48),
                ),
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit'),
              ),
            ],
          ),
          if (details.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final line in details)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  line,
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _StampCard extends StatelessWidget {
  const _StampCard({required this.loyalty});

  final LoyaltySummary loyalty;

  @override
  Widget build(BuildContext context) {
    final next = loyalty.nextReward;
    final String hint;
    if (next == null) {
      hint = 'You can redeem any reward at checkout.';
    } else {
      final word = next.stampsNeeded == 1 ? 'stamp' : 'stamps';
      hint =
      '${next.stampsNeeded} more $word for a ${next.label.toLowerCase()}.';
    }

    return Card(
      color: AppColors.cream,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.sand),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Loyalty stamps',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: AppColors.espresso,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '${loyalty.balance}',
                  style: const TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.bold,
                    color: AppColors.espresso,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  loyalty.balance == 1 ? 'stamp' : 'stamps',
                  style: const TextStyle(color: AppColors.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(hint, style: const TextStyle(color: AppColors.espresso)),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: loyalty.progress,
                minHeight: 12,
                color: AppColors.caramel,
                backgroundColor: AppColors.sand,
                semanticsLabel: 'Stamp progress',
                semanticsValue:
                '${loyalty.balance} of ${kRewardMilestones.last} stamps',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final tier in loyalty.tiers)
                  Expanded(child: _TierTile(tier: tier)),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '1 stamp for every RM ${loyalty.perRm} spent. Stamps are added when your order is completed.',
              style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _TierTile extends StatelessWidget {
  const _TierTile({required this.tier});

  final RewardTier tier;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label:
      '${tier.stamps} stamps, ${tier.label}, ${tier.reached ? 'unlocked' : 'locked'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: tier.reached
                ? AppColors.matcha.withValues(alpha: 0.12)
                : AppColors.oat,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: tier.reached
                  ? AppColors.matcha.withValues(alpha: 0.35)
                  : AppColors.sand,
            ),
          ),
          child: Column(
            children: [
              Icon(
                tier.reached ? Icons.check_circle : Icons.lock_outline,
                color: tier.reached ? AppColors.matcha : AppColors.textMuted,
                size: 20,
              ),
              const SizedBox(height: 4),
              Text(
                '${tier.stamps} stamps',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.espresso,
                ),
              ),
              Text(
                tier.label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: AppColors.espresso),
              ),
              Text(
                tier.reached ? 'Unlocked' : 'Locked',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: tier.reached ? AppColors.matcha : AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PerksRow extends StatelessWidget {
  const _PerksRow({required this.loyalty});

  final LoyaltySummary loyalty;

  @override
  Widget build(BuildContext context) {
    final voucher = loyalty.voucher;
    final String voucherText;
    if (voucher == null) {
      voucherText = 'No welcome voucher';
    } else if (voucher.isAvailable) {
      voucherText =
      '${voucher.percent}% OFF your first order - ${voucher.statusLabel}';
    } else {
      voucherText = 'Welcome voucher - ${voucher.statusLabel}';
    }
    final voucherActive = voucher != null && voucher.isAvailable;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _Chip(
          icon: Icons.local_offer_outlined,
          text: voucherText,
          background: voucherActive
              ? AppColors.pinAmberBg
              : AppColors.sand.withValues(alpha: 0.5),
          foreground: voucherActive ? AppColors.caramel : AppColors.textMuted,
        ),
        _Chip(
          icon: Icons.account_balance_wallet_outlined,
          text: 'Web credit ${CurrencyFormatter.format(loyalty.creditBalance)}',
          background: loyalty.creditBalance > 0
              ? AppColors.matcha.withValues(alpha: 0.12)
              : AppColors.sand.withValues(alpha: 0.5),
          foreground: loyalty.creditBalance > 0
              ? AppColors.matcha
              : AppColors.textMuted,
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.icon,
    required this.text,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: foreground),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: TextStyle(color: foreground, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReferralCard extends StatelessWidget {
  const _ReferralCard({required this.referral});

  final ReferralInfo referral;

  @override
  Widget build(BuildContext context) {
    final code = referral.code;

    return Card(
      color: AppColors.cream,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.sand),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Invite a friend',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: AppColors.espresso,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'You get ${CurrencyFormatter.format(referral.creditPerReferral)} web credit when your friend completes their first order.',
              style: const TextStyle(color: AppColors.textMuted),
            ),
            const SizedBox(height: 12),
            if (code == null || code.isEmpty)
              const Text('Your referral code is not ready yet.')
            else
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.oat,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.sand),
                      ),
                      child: SelectableText(
                        code,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 2,
                          color: AppColors.espresso,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: AppColors.espresso,
                      side: const BorderSide(color: AppColors.sand),
                    ),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      await Clipboard.setData(ClipboardData(text: code));
                      messenger.showSnackBar(
                        const SnackBar(content: Text('Referral code copied.')),
                      );
                    },
                    icon: const Icon(Icons.copy, size: 18),
                    label: const Text('Copy'),
                  ),
                ],
              ),
            const SizedBox(height: 12),
            Text(
              'Invited: ${referral.invited}   Rewarded: ${referral.rewarded}    '
                  'Earned: ${CurrencyFormatter.format(referral.creditEarned)}',
              style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrderHistory extends StatelessWidget {
  const _OrderHistory({required this.provider});

  final MemberProvider provider;

  @override
  Widget build(BuildContext context) {
    final orders = provider.orders;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Order history',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
            color: AppColors.espresso,
          ),
        ),
        const SizedBox(height: 8),
        if (orders.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'No orders yet. Your orders will appear here after checkout.',
              style: TextStyle(color: AppColors.textMuted),
            ),
          )
        else
          for (final order in orders) _OrderTile(order: order),
        if (provider.moreError != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              provider.moreError!,
              style: const TextStyle(color: AppColors.terracotta),
            ),
          ),
        if (provider.hasMoreOrders)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Center(
              child: provider.loadingMore
                  ? const CircularProgressIndicator(color: AppColors.espresso)
                  : OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(160, 48),
                  foregroundColor: AppColors.espresso,
                  side: const BorderSide(color: AppColors.sand),
                ),
                onPressed: provider.loadMoreOrders,
                child: const Text('Load more orders'),
              ),
            ),
          ),
      ],
    );
  }
}

class _OrderTile extends StatelessWidget {
  const _OrderTile({required this.order});

  final OrderSummary order;

  @override
  Widget build(BuildContext context) {
    final created = order.createdAt;
    final when = created == null ? '' : formatMytDateTime(created);

    return Card(
      color: AppColors.cream,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.sand),
      ),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        title: Row(
          children: [
            Expanded(
              child: Text(
                '#${order.orderCode}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.espresso,
                ),
              ),
            ),
            Text(
              CurrencyFormatter.format(order.total),
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.caramel,
              ),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (when.isNotEmpty)
                Text(when, style: const TextStyle(color: AppColors.textMuted)),
              _StatusChip(order: order),
            ],
          ),
        ),
        children: [
          for (final item in order.items) _ItemRow(item: item),
          const Divider(color: AppColors.sand),
          _AmountRow(
            label: 'Subtotal',
            value: CurrencyFormatter.format(order.subtotal),
          ),
          if (order.discountTotal > 0)
            _AmountRow(
              label: 'Discount',
              value: CurrencyFormatter.formatDiscount(order.discountTotal),
            ),
          if (order.deliveryFee > 0)
            _AmountRow(
              label: 'Delivery fee',
              value: CurrencyFormatter.format(order.deliveryFee),
            ),
          _AmountRow(
            label: 'Total',
            value: CurrencyFormatter.format(order.total),
            bold: true,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              order.stampsEarned > 0
                  ? '${order.fulfilmentLabel} | Stamps earned: +${order.stampsEarned}'
                  : order.fulfilmentLabel,
              style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.order});

  final OrderSummary order;

  @override
  Widget build(BuildContext context) {
    final Color background;
    final Color foreground;
    if (order.isCompleted) {
      background = AppColors.matcha.withValues(alpha: 0.12);
      foreground = AppColors.matcha;
    } else if (order.isCancelled) {
      background = AppColors.terracotta.withValues(alpha: 0.12);
      foreground = AppColors.terracotta;
    } else {
      background = AppColors.pinAmberBg;
      foreground = AppColors.caramel;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        order.statusLabel,
        style: TextStyle(
          color: foreground,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item});

  final OrderItem item;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item.quantity} x ${item.name}',
                  style: const TextStyle(color: AppColors.espresso),
                ),
                if (item.options.isNotEmpty)
                  Text(
                    item.options,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            CurrencyFormatter.format(item.lineTotal),
            style: const TextStyle(color: AppColors.espresso),
          ),
        ],
      ),
    );
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow({
    required this.label,
    required this.value,
    this.bold = false,
  });

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      color: AppColors.espresso,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(value, style: style),
        ],
      ),
    );
  }
}

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet({required this.provider, required this.profile});

  final MemberProvider provider;
  final MemberProfile profile;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _location;
  Map<String, String> _serverErrors = <String, String>{};
  String? _formError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.profile.name);
    _phone = TextEditingController(text: widget.profile.phone ?? '');
    _location = TextEditingController(
      text: widget.profile.defaultLocation ?? '',
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _location.dispose();
    super.dispose();
  }

  void _clearServerError(String field) {
    if (_serverErrors.containsKey(field) || _formError != null) {
      setState(() {
        _serverErrors = Map<String, String>.of(_serverErrors)..remove(field);
        _formError = null;
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _formError = null;
    });

    final result = await widget.provider.saveProfile(
      name: _name.text.trim(),
      phone: _phone.text.trim(),
      defaultLocation: _location.text.trim().isEmpty
          ? null
          : _location.text.trim(),
    );

    if (!mounted) return;
    if (result.success) {
      Navigator.of(context).pop(true);
      return;
    }

    setState(() {
      _saving = false;
      _serverErrors = result.fieldErrors;
      _formError = result.fieldErrors.isEmpty ? result.message : null;
    });
    _formKey.currentState?.validate();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Edit profile',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  color: AppColors.espresso,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => _clearServerError('name'),
                validator: (value) =>
                _serverErrors['name'] ?? validateName(value),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Mobile number',
                  hintText: '012-345 6789',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => _clearServerError('phone'),
                validator: (value) =>
                _serverErrors['phone'] ?? validateMyPhone(value),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _location,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Default delivery location (optional)',
                  hintText: 'e.g. Main Library Lobby (CAIS)',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => _clearServerError('default_location'),
                validator: (value) =>
                _serverErrors['default_location'] ??
                    validateLocation(value),
                onFieldSubmitted: (_) => _save(),
              ),
              if (_formError != null) ...[
                const SizedBox(height: 12),
                Text(
                  _formError!,
                  style: const TextStyle(color: AppColors.terracotta),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.espresso,
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Text('Save changes'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}