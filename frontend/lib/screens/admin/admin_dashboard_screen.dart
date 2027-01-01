import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:web/web.dart' as web;

import '../../../providers/auth_provider.dart';
import '../../../services/admin_api_service.dart';
import '../../widgets/order_receipt_dialog.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key, AdminApiService? apiService})
      : _api = apiService;

  final AdminApiService? _api;

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  static const Color _bgCream = Color(0xFFFBF7F2);
  static const Color _espressoDark = Color(0xFF1A120B);
  static const Color _accentOrange = Color(0xFFE05A1E);
  static const Color _borderSoft = Color(0xFFE7DFD5);
  static const Color _textMuted = Color(0xFF6E6259);
  static const Color _greenStock = Color(0xFF2E7D32);

  bool _isSoldOut(dynamic row) {
    if (row is Map<String, dynamic>) {
      final avail = row['is_available'];
      return avail == 0 || avail == false || avail?.toString() == '0';
    }
    return false;
  }

  String _escapeCsv(Object? value) {
    final text = (value ?? '').toString().replaceAll('"', '""');
    return '"$text"';
  }

  void _downloadReconciliationCsv() {
    final netSales =
        _summary['total_revenue'] ?? _summary['net_sales'] ?? '0.00';
    final totalOrders = _summary['total_orders'] ?? 0;
    final totalItems = _menuItems.length;
    final soldOutCount = _menuItems.where(_isSoldOut).length;
    final activeItems = totalItems - soldOutCount;

    final lines = <String>[
      'Metric,Value',
      'Daily Net Sales (RM),${_escapeCsv(netSales)}',
      'Total Orders Today,${_escapeCsv(totalOrders)}',
      'Active Menu Items,$activeItems',
      'Sold-Out Items,$soldOutCount',
      'Total Items,$totalItems',
      'Registered Members,${_members.length}',
      '',
      'Item ID,Name,Category,Price (RM),Status',
      ..._menuItems.map((raw) {
        final map = raw is Map<String, dynamic> ? raw : <String, dynamic>{};
        final id = map['item_id'] ?? map['id'] ?? '';
        final name = map['name'] ?? map['item_name'] ?? 'Item';
        final category = map['category'] ?? 'General';
        final price = map['price'] ?? '0.00';
        final status = _isSoldOut(map) ? 'Sold Out' : 'In Stock';
        return '${_escapeCsv(id)},${_escapeCsv(name)},${_escapeCsv(category)},${_escapeCsv(price)},${_escapeCsv(status)}';
      }),
    ];

    final csvBytes = utf8.encode('\uFEFF${lines.join('\r\n')}');
    final blob = web.Blob(
      [csvBytes.toJS].toJS,
      web.BlobPropertyBag(type: 'text/csv;charset=utf-8'),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = url
      ..download = 'cravelab_reconciliation.csv';
    web.document.body?.appendChild(anchor);
    anchor.click();
    anchor.remove();
    web.URL.revokeObjectURL(url);

    setState(() {
      _statusMessage =
      'Downloaded cravelab_reconciliation.csv ($activeItems active of $totalItems items).';
    });
  }

  static const List<String> _menuCategories = [
    'Cakes',
    'Waffles',
    'Coffee',
    'Matcha',
    'Milk Tea',
    'Brownies',
  ];

  late final AdminApiService _api = widget._api ?? AdminApiService();
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _itemNameController = TextEditingController();
  final TextEditingController _itemPriceController = TextEditingController();

  String _selectedCategory = _menuCategories.first;
  int _selectedTab = 0;
  bool _loading = false;
  bool _hasLoadedInitialData = false;
  String? _statusMessage;
  Map<String, dynamic> _summary = {};
  List<dynamic> _menuItems = [];
  List<dynamic> _members = [];

  // Transaction Summary (Daily / Weekly / Monthly) state
  String _txPeriod = 'daily'; // daily | weekly | monthly
  String _txSource = 'all'; // all | online | walk_in
  String _txPaymentFilter = 'all'; // all | paid | unpaid | cancelled
  DateTime _txAnchorDate = DateTime.now();
  int _txPage = 1;
  static const int _txPageSize = 50;
  bool _txLoading = false;
  String? _txError;
  Map<String, dynamic>? _txData;
  int _txRequestId = 0;

  String? _loadingReceiptRef;

  final _broadcasts = [
    {
      'title': '2:30 PM Afternoon Slump',
      'time': 'Yesterday, 2:30 PM',
      'body': 'Need a boost? Get 15% off any iced coffee for the next hour!',
      'meta': 'Delivered to active campus subscribers',
    },
    {
      'title': '8:30 PM Study Session',
      'time': 'Recent Schedule',
      'body': 'Pair a warm pastry with your night study block.',
      'meta': 'Ready for manual trigger',
    },
  ];
  final _auditEntries = [
    {
      'badge': 'Stock Toggle',
      'detail': 'Synced live menu & stock availability via items_crud.php',
      'meta': 'Store Manager (Admin) • Live',
    },
    {
      'badge': 'Members Sync',
      'detail': 'Loaded registered member records via members.php',
      'meta': 'Store Manager (Admin) • Live',
    },
  ];

  @override
  void initState() {
    super.initState();
    _loadAllAdminData();
  }

  @override
  void dispose() {
    _pinController.dispose();
    _itemNameController.dispose();
    _itemPriceController.dispose();
    super.dispose();
  }

  Future<void> _handleLogout() async {
    final auth = context.read<AuthProvider>();
    final success = await auth.logout();
    if (!mounted) return;
    if (success) {
      Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.errorMessage ?? 'Unable to log out.'),
        ),
      );
    }
  }

  Future<void> _loadAllAdminData() async {
    setState(() {
      _loading = true;
      _statusMessage = null;
    });
    _loadTransactionSummary();
    try {
      final results = await Future.wait([
        _api.fetchReports(),
        _api.fetchMenuItems(),
        _api.fetchMembers(),
      ]);
      if (!mounted) return;
      final reportData = results[0];
      final summaryMap =
          (reportData['summary'] as Map<String, dynamic>?) ?? reportData;

      setState(() {
        _summary = summaryMap;
        _menuItems = results[1];
        _members = results[2];
        _hasLoadedInitialData = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _hasLoadedInitialData = true;
        });
      }
    }
  }

  Future<void> _handleViewReceipt(String orderRef) async {
    final cleanRef = orderRef.replaceFirst('#', '').trim();
    if (cleanRef.isEmpty || _loadingReceiptRef != null) return;

    setState(() => _loadingReceiptRef = cleanRef);
    try {
      final receipt = await _api.fetchOrderReceipt(cleanRef);
      if (!mounted) return;
      await OrderReceiptDialog.show(context, receipt);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFFD93025),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _loadingReceiptRef = null);
      }
    }
  }

  Future<void> _handleVerifyPin() async {
    final code = _pinController.text.trim();
    setState(() {
      _statusMessage = null;
    });
    try {
      final data = await _api.verifyFourDigitCode(code);
      final order = data['order'] as Map<String, dynamic>?;
      if (!mounted) return;
      setState(() {
        _statusMessage = order != null
            ? 'PIN $code verified for Order ${order['order_code']} (${order['order_status']}).'
            : 'PIN $code verified.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = e.toString();
      });
    }
  }

  Future<void> _handleAddMenuItem() async {
    final name = _itemNameController.text.trim();
    final price = double.tryParse(_itemPriceController.text.trim());
    final category = _selectedCategory;

    if (name.isEmpty || price == null || price <= 0) {
      setState(() {
        _statusMessage = 'Enter a valid item name and price.';
      });
      return;
    }

    setState(() {
      _statusMessage = null;
    });

    try {
      await _api.createMenuItem({
        'name': name,
        'price': price,
        'category': category,
        'is_available': 1,
      });
      _itemNameController.clear();
      _itemPriceController.clear();
      await _loadAllAdminData();
      if (!mounted) return;
      setState(() {
        _selectedCategory = _menuCategories.first;
        _statusMessage = 'Menu item "$name" ($category) created.';
        _auditEntries.insert(0, {
          'badge': 'Menu Item',
          'detail':
          'Created "$name" in $category (RM ${price.toStringAsFixed(2)})',
          'meta': 'Store Manager (Admin) • Just now',
        });
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = e.toString();
      });
    }
  }

  Future<void> _handleToggleStock(Map<String, dynamic> item) async {
    final idRaw = item['item_id'] ?? item['id'];
    final name = (item['name'] ?? item['item_name'] ?? 'Item').toString();
    final currentAvailable =
        item['is_available'] == 1 || item['is_available'] == true || item['is_available']?.toString() == '1';
    final nextAvailable = currentAvailable ? 0 : 1;

    setState(() {
      _statusMessage = null;
    });

    try {
      await _api.updateMenuItem({
        'item_id': ?idRaw,
        'is_available': nextAvailable,
      });
      await _loadAllAdminData();
      if (!mounted) return;
      setState(() {
        _statusMessage =
        'Updated "$name" to ${nextAvailable == 1 ? 'IN STOCK' : 'SOLD OUT'}.';
        _auditEntries.insert(0, {
          'badge': 'Stock Toggle',
          'detail':
          'Marked "$name" as ${nextAvailable == 1 ? 'In Stock' : 'Sold Out'}',
          'meta': 'Store Manager (Admin) • Just now',
        });
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = e.toString();
      });
    }
  }

  Future<void> _handleEditMenuItem(Map<String, dynamic> item) async {
    final itemId = int.tryParse((item['item_id'] ?? item['id'] ?? '').toString());
    if (itemId == null || itemId <= 0) {
      setState(() => _statusMessage = 'Invalid item ID.');
      return;
    }

    final payload = await showDialog<Map<String, dynamic>>(
    context: context,
    builder: (dialogContext) => _EditMenuItemDialog(
      itemId: itemId,
      item: item,
      categories: _menuCategories,
      accentColor: _accentOrange,
    ),
    );

    if (payload == null || !mounted) return;

    final updatedName = payload['name'] as String;
    final updatedCategory = payload['category'] as String;
    final updatedPrice = (payload['price'] as double).toStringAsFixed(2);

    setState(() => _statusMessage = null);

    try {
      await _api.updateMenuItem(payload);
      await _loadAllAdminData();
      if (!mounted) return;
      final msg = 'Updated "$updatedName" (RM $updatedPrice • $updatedCategory).';
      setState(() {
        _statusMessage = msg;
        _auditEntries.insert(0, {
          'badge': 'Menu Update',
          'detail': msg,
          'meta': 'Store Manager (Admin) • Just now',
        });
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: _greenStock),
      );
    } catch (e) {
      if (!mounted) return;
      final errMsg = e.toString().replaceFirst('Exception: ', '');
      setState(() => _statusMessage = errMsg);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errMsg),
          backgroundColor: const Color(0xFFD93025),
        ),
      );
    }
  }

  Future<void> _handleDeleteMenuItem(Map<String, dynamic> item) async {
    final itemId = int.tryParse((item['item_id'] ?? item['id'] ?? '').toString());
    final name = (item['name'] ?? item['item_name'] ?? 'Item').toString();
    if (itemId == null || itemId <= 0) {
      setState(() => _statusMessage = 'Invalid item ID.');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Menu Item'),
        content: Text(
          'Delete "$name" from the menu?\n\n'
              'Past orders keep their saved item name and price. '
              'Items linked to a combo deal cannot be deleted until removed from the combo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFD93025),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _statusMessage = null);

    try {
      await _api.deleteMenuItem(itemId);
      await _loadAllAdminData();
      if (!mounted) return;
      final msg = 'Deleted "$name" from the menu.';
      setState(() {
        _statusMessage = msg;
        _auditEntries.insert(0, {
          'badge': 'Menu Delete',
          'detail': msg,
          'meta': 'Store Manager (Admin) • Just now',
        });
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: _greenStock),
      );
    } catch (e) {
      if (!mounted) return;
      final errMsg = e.toString().replaceFirst('Exception: ', '');
      setState(() => _statusMessage = errMsg);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errMsg),
          backgroundColor: const Color(0xFFD93025),
        ),
      );
    }
  }

  bool _isMemberLocked(Map<String, dynamic> map) {
    final raw = map['locked_until']?.toString().trim() ?? '';
    if (raw.isEmpty) return false;
    final parsed = DateTime.tryParse(raw.replaceFirst(' ', 'T'));
    return parsed != null && parsed.isAfter(DateTime.now());
  }

  Future<void> _handleViewMember(Map<String, dynamic> member) async {
    final name =
    (member['full_name'] ?? member['name'] ?? 'Member').toString();
    final email = (member['email'] ?? '—').toString();
    final phone = (member['phone_number'] ?? '—').toString();
    final role = (member['role'] ?? 'customer').toString();
    final locRaw = (member['default_delivery_location'] ?? '').toString().trim();
    final refCode = (member['referral_code'] ?? '—').toString();
    final referredBy = (member['referred_by'] ?? '').toString().trim();
    final pdpa = member['pdpa_consent'] == 1 ||
        member['pdpa_consent'] == true ||
        member['pdpa_consent']?.toString() == '1';
    final stamps = _asInt(member['stamp_balance']);
    final voucherUsed = member['welcome_voucher_used'] == 1 ||
        member['welcome_voucher_used'] == true ||
        member['welcome_voucher_used']?.toString() == '1';
    final credit = _asDouble(member['web_credit']);
    final orderCount = _asInt(member['order_count']);
    final failedAttempts = _asInt(member['failed_login_attempts']);
    final lockedUntil = (member['locked_until'] ?? '').toString().trim();
    final createdAt = _formatTxTimestamp((member['created_at'] ?? '').toString());
    final isLocked = _isMemberLocked(member);

    Widget detailRow(String label, String value) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 140,
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _textMuted,
                ),
              ),
            ),
            Expanded(
              child: SelectableText(
                value,
                style: const TextStyle(fontSize: 13, color: _espressoDark),
              ),
            ),
          ],
        ),
      );
    }

    final openEdit = await showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: [
            Expanded(child: Text(name)),
            if (isLocked)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFDECEA),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'LOCKED',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFD93025),
                  ),
                ),
              ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                detailRow('User ID', '#${member['user_id'] ?? '—'}'),
                detailRow('Email', email),
                detailRow('Phone', phone),
                detailRow('Role', role),
                detailRow('Delivery Location', locRaw.isEmpty ? '—' : locRaw),
                detailRow('Referral Code', refCode),
                detailRow('Referred By', referredBy.isEmpty ? '—' : referredBy),
                detailRow('PDPA Consent', pdpa ? 'Accepted' : 'Not accepted'),
                const Divider(height: 20),
                detailRow('Orders', '$orderCount'),
                detailRow('Loyalty Stamps', '$stamps'),
                detailRow(
                  'Welcome Voucher',
                  voucherUsed ? 'Used' : 'Available',
                ),
                detailRow('Web Credit', _formatMoney(credit)),
                detailRow(
                  'Failed Logins',
                  lockedUntil.isEmpty
                      ? '$failedAttempts'
                      : '$failedAttempts (locked until $lockedUntil)',
                ),
                detailRow('Member Since', createdAt),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _accentOrange,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.edit_outlined, size: 16),
            label: const Text('Edit'),
          ),
        ],
      ),
    );

    if (openEdit == true && mounted) {
      await _handleEditMember(member);
    }
  }

  Future<void> _handleCreateMember() async {
    final rawPayload = await showDialog(
      context: context,
      builder: (dialogContext) => const _MemberFormDialog(
        accentColor: _accentOrange,
      ),
    );

    if (rawPayload == null || !mounted) return;
    final payload = _asMap(rawPayload);
    if (payload.isEmpty) return;

    final name = (payload['full_name'] ?? 'Member').toString();
    setState(() => _statusMessage = null);

    try {
      await _api.createMember(payload);
      await _loadAllAdminData();
      if (!mounted) return;
      final msg = 'Member "$name" created.';
      setState(() {
        _statusMessage = msg;
        _auditEntries.insert(0, {
          'badge': 'Member Create',
          'detail': 'Created member profile "$name" (${payload['email']})',
          'meta': 'Store Manager (Admin) • Just now',
        });
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: _greenStock),
      );
    } catch (e) {
      if (!mounted) return;
      final errMsg = e.toString().replaceFirst('Exception: ', '');
      setState(() => _statusMessage = errMsg);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errMsg),
          backgroundColor: const Color(0xFFD93025),
        ),
      );
    }
  }

  Future<void> _handleEditMember(Map<String, dynamic> member) async {
    final userId = int.tryParse((member['user_id'] ?? '').toString());
    if (userId == null || userId <= 0) {
      setState(() => _statusMessage = 'Invalid member ID.');
      return;
    }

    final rawPayload = await showDialog(
      context: context,
      builder: (dialogContext) => _MemberFormDialog(
        userId: userId,
        member: member,
        accentColor: _accentOrange,
      ),
    );

    if (rawPayload == null || !mounted) return;
    final payload = _asMap(rawPayload);
    if (payload.isEmpty) return;

    final updatedName = (payload['full_name'] ?? 'Member').toString();
    setState(() => _statusMessage = null);

    try {
      await _api.updateMember(payload);
      await _loadAllAdminData();
      if (!mounted) return;
      final msg = 'Updated member profile "$updatedName".';
      setState(() {
        _statusMessage = msg;
        _auditEntries.insert(0, {
          'badge': 'Member Update',
          'detail': msg,
          'meta': 'Store Manager (Admin) • Just now',
        });
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: _greenStock),
      );
    } catch (e) {
      if (!mounted) return;
      final errMsg = e.toString().replaceFirst('Exception: ', '');
      setState(() => _statusMessage = errMsg);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errMsg),
          backgroundColor: const Color(0xFFD93025),
        ),
      );
    }
  }

  Future<void> _handleDeleteMember(Map<String, dynamic> member) async {
    final userId = int.tryParse((member['user_id'] ?? '').toString());
    final name =
    (member['full_name'] ?? member['name'] ?? 'Member').toString();
    final orderCount = _asInt(member['order_count']);

    if (userId == null || userId <= 0) {
      setState(() => _statusMessage = 'Invalid member ID.');
      return;
    }

    final confirmed = await showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Member Profile'),
        content: Text(
          'Delete "$name" (ID #$userId)?\n\n'
              '${orderCount > 0 ? 'Note: This member has $orderCount order(s) on record and will be blocked to protect order history.' : 'This permanently removes the customer profile and loyalty account.'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFD93025),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _statusMessage = null);

    try {
      await _api.deleteMember(userId);
      await _loadAllAdminData();
      if (!mounted) return;
      final msg = 'Deleted member profile "$name".';
      setState(() {
        _statusMessage = msg;
        _auditEntries.insert(0, {
          'badge': 'Member Delete',
          'detail': msg,
          'meta': 'Store Manager (Admin) • Just now',
        });
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: _greenStock),
      );
    } catch (e) {
      if (!mounted) return;
      final errMsg = e.toString().replaceFirst('Exception: ', '');
      setState(() => _statusMessage = errMsg);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errMsg),
          backgroundColor: const Color(0xFFD93025),
        ),
      );
    }
  }

  void _handleTriggerPush(String title, String body) {
    setState(() {
      _broadcasts.insert(0, {
        'title': title,
        'time': 'Just now',
        'body': body,
        'meta': 'Dispatched from CraveLab Admin',
      });
      _auditEntries.insert(0, {
        'badge': 'Push Promo',
        'detail': 'Triggered campaign "$title"',
        'meta': 'Store Manager (Admin) • Just now',
      });
      _statusMessage = 'Web push queued: "$title".';
    });
  }

  @override
  Widget build(BuildContext context) {
    final isLoggingOut = context.watch<AuthProvider>().isLoading;
    final netSales =
        _summary['total_revenue'] ?? _summary['net_sales'] ?? '0.00';
    final totalOrders = _summary['total_orders'] ?? 0;
    final totalItems = _menuItems.length;
    final soldOutCount = _menuItems.where(_isSoldOut).length;
    final activeItemsCount = totalItems - soldOutCount;

    return Scaffold(
      backgroundColor: _bgCream,
      body: Column(
        children: [
          Container(
            color: _espressoDark,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              children: [
                const Text(
                  'Crave',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Text(
                  'Lab ',
                  style: TextStyle(
                    color: _accentOrange,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Text(
                  'Admin',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2B2017),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF473729)),
                  ),
                  child: const Text(
                    'Control Panel',
                    style: TextStyle(color: Color(0xFF9BE0A0), fontSize: 12),
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Refresh Data',
                  onPressed: _loading ? null : _loadAllAdminData,
                  icon: Icon(
                    Icons.refresh,
                    color: _loading ? Colors.white54 : Colors.white,
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accentOrange,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  onPressed: _downloadReconciliationCsv,
                  icon: const Icon(Icons.download, size: 16),
                  label: const Text('Export Reconciliation CSV'),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: isLoggingOut ? null : _handleLogout,
                  icon: const Icon(
                    Icons.logout_rounded,
                    size: 18,
                    color: Colors.white,
                  ),
                  label: const Text(
                    'Logout',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_loading && _hasLoadedInitialData)
            const LinearProgressIndicator(
              minHeight: 3,
              backgroundColor: Color(0xFFF3ECE3),
              valueColor: AlwaysStoppedAnimation<Color>(_accentOrange),
            ),
          Expanded(
            child: (_loading && !_hasLoadedInitialData)
                ? const Center(child: CircularProgressIndicator())
                : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _buildTabButtons(),
                const SizedBox(height: 18),
                if (_statusMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _borderSoft),
                    ),
                    child: Text(_statusMessage!),
                  ),
                  const SizedBox(height: 16),
                ],
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cardWidth = constraints.maxWidth > 900
                        ? (constraints.maxWidth - 48) / 4
                        : constraints.maxWidth > 550
                        ? (constraints.maxWidth - 16) / 2
                        : constraints.maxWidth;
                    return Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      children: [
                        _buildKpiCard(
                          width: cardWidth,
                          label: 'DAILY NET SALES',
                          value: 'RM $netSales',
                          subtext: 'Live summary',
                          valueColor: _espressoDark,
                          subColor: _greenStock,
                        ),
                        _buildKpiCard(
                          width: cardWidth,
                          label: 'TOTAL ORDERS TODAY',
                          value: '$totalOrders',
                          subtext: 'Online Order + Walk-In POS',
                          valueColor: _espressoDark,
                          subColor: _textMuted,
                        ),
                        _buildKpiCard(
                          width: cardWidth,
                          label: 'NUMBER OF MENU',
                          value: '$activeItemsCount Item(s)',
                          subtext: 'Available in stock',
                          valueColor: _accentOrange,
                          subColor: _textMuted,
                        ),
                        _buildKpiCard(
                          width: cardWidth,
                          label: 'SOLD-OUT',
                          value: '$soldOutCount Item(s)',
                          subtext: 'Out of Sale',
                          valueColor: const Color(0xFFD93025),
                          subColor: _textMuted,
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 20),
                if (_selectedTab == 0) _buildSalesAndPinPanel(),
                if (_selectedTab == 1) _buildReconciliationTab(),
                if (_selectedTab == 2) _buildMenuAndStockPanel(),
                if (_selectedTab == 3) _buildWebPushPanel(),
                if (_selectedTab == 4) _buildAuditLogsPanel(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButtons() {
    const tabs = [
      (label: 'Verifications & Members', icon: Icons.verified_user_outlined),
      (label: 'Reconciliation & Summary', icon: Icons.receipt_long_outlined),
      (label: 'Stock', icon: Icons.inventory_2_outlined),
      (label: 'CraveLab Promotions', icon: Icons.campaign_outlined),
      (label: 'Audit Logs', icon: Icons.history_outlined),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: List.generate(tabs.length, (index) {
          final tab = tabs[index];
          final isSelected = _selectedTab == index;

          return Padding(
            padding: const EdgeInsets.only(right: 10),
            child: InkWell(
              onTap: () => setState(() => _selectedTab = index),
              borderRadius: BorderRadius.circular(999),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: isSelected ? _espressoDark : Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isSelected ? _espressoDark : _borderSoft,
                    width: 1.2,
                  ),
                  boxShadow: isSelected
                      ? const [
                    BoxShadow(
                      color: Color(0x141A120B),
                      blurRadius: 8,
                      offset: Offset(0, 3),
                    ),
                  ]
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      tab.icon,
                      size: 18,
                      color: isSelected ? Colors.white : _textMuted,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      tab.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                        isSelected ? FontWeight.w800 : FontWeight.w600,
                        color: isSelected ? Colors.white : _espressoDark,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildKpiCard({
    required double width,
    required String label,
    required String value,
    required String subtext,
    required Color valueColor,
    required Color subColor,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _textMuted,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
          const SizedBox(height: 8),
          Text(subtext, style: TextStyle(fontSize: 12, color: subColor)),
        ],
      ),
    );
  }

  Widget _buildSalesAndPinPanel() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Handover PIN Verification',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _pinController,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  decoration: const InputDecoration(
                    labelText: '4-Digit PIN',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _espressoDark,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                ),
                onPressed: _handleVerifyPin,
                child: const Text('Verify'),
              ),
            ],
          ),
          const Divider(height: 28),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                'Registered Members (${_members.length})',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accentOrange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                onPressed: _handleCreateMember,
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                label: const Text('Add Member'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_members.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No registered customer members yet.',
                style: TextStyle(color: _textMuted),
              ),
            )
          else
            ..._members.map((member) {
              final map = _asMap(member);
              final name =
              (map['full_name'] ?? map['name'] ?? 'Member').toString();
              final email = (map['email'] ?? '').toString();
              final phone = (map['phone_number'] ?? '').toString();
              final orderCount = _asInt(map['order_count']);
              final isLocked = _isMemberLocked(map);
              final subtitleParts = [
                if (email.isNotEmpty) email,
                if (phone.isNotEmpty) phone,
                '$orderCount order${orderCount == 1 ? '' : 's'}',
              ];

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _borderSoft),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (isLocked) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFDECEA),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: const Text(
                                    'LOCKED',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFFD93025),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitleParts.join(' • '),
                            style: const TextStyle(
                              fontSize: 12,
                              color: _textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'View profile',
                          icon: const Icon(Icons.visibility_outlined, size: 20),
                          color: _espressoDark,
                          onPressed: () => _handleViewMember(map),
                        ),
                        IconButton(
                          tooltip: 'Edit profile',
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          color: _accentOrange,
                          onPressed: () => _handleEditMember(map),
                        ),
                        IconButton(
                          tooltip: 'Delete profile',
                          icon: const Icon(Icons.delete_outline, size: 20),
                          color: const Color(0xFFD93025),
                          onPressed: () => _handleDeleteMember(map),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildMenuAndStockPanel() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Stock Availability',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text(
            'Add new items or update the stock availability.',
            style: TextStyle(color: _textMuted),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _itemNameController,
                  decoration: const InputDecoration(
                    labelText: 'Item Name',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              SizedBox(
                width: 140,
                child: TextField(
                  controller: _itemPriceController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Price (RM)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              SizedBox(
                width: 180,
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedCategory,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    border: OutlineInputBorder(),
                  ),
                  items: _menuCategories
                      .map(
                        (cat) => DropdownMenuItem<String>(
                      value: cat,
                      child: Text(cat),
                    ),
                  )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _selectedCategory = value);
                    }
                  },
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accentOrange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 16,
                  ),
                ),
                onPressed: _handleAddMenuItem,
                child: const Text('Create Item'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          ..._menuItems.map((item) {
            final map = item is Map<String, dynamic>
                ? item
                : <String, dynamic>{};
            final title =
            (map['name'] ?? map['item_name'] ?? 'Item').toString();
            final price = map['price']?.toString() ?? '0.00';
            final category = map['category']?.toString() ?? 'General';
            final inStock = map['is_available'] == 1 ||
                map['is_available'] == true ||
                map['is_available']?.toString() == '1';

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _borderSoft),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'RM $price • $category',
                          style: const TextStyle(
                            color: _accentOrange,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor:
                          inStock ? _greenStock : const Color(0xFFD93025),
                        ),
                        onPressed: () => _handleToggleStock(map),
                        child: Text(inStock ? 'IN STOCK' : 'SOLD OUT'),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Edit item',
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        color: _accentOrange,
                        onPressed: () => _handleEditMenuItem(map),
                      ),
                      IconButton(
                        tooltip: 'Delete item',
                        icon: const Icon(Icons.delete_outline, size: 20),
                        color: const Color(0xFFD93025),
                        onPressed: () => _handleDeleteMenuItem(map),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildWebPushPanel() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _borderSoft),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Trigger Web Push',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                _buildPushPresetCard(
                  '2:30 PM Afternoon Slump',
                  'Need a boost? Get 15% off any iced coffee for the next hour!',
                ),
                const SizedBox(height: 10),
                _buildPushPresetCard(
                  '8:30 PM Study Session',
                  'Pair a warm waffle with your night session. Free topping included!',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _borderSoft),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Recent Broadcast History',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                ..._broadcasts.map(
                      (b) => Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFFAF3),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFB7E4C7)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${b['title']} • ${b['time']}',
                          style: const TextStyle(
                            color: _greenStock,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(b['body']?.toString() ?? ''),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPushPresetCard(String title, String body) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderSoft),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(body, style: const TextStyle(color: _textMuted)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _espressoDark,
              foregroundColor: Colors.white,
            ),
            onPressed: () => _handleTriggerPush(title, body),
            child: const Text('Send Push'),
          ),
        ],
      ),
    );
  }

  Widget _buildAuditLogsPanel() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Admin Security & Configuration',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          ..._auditEntries.map(
                (entry) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _borderSoft),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _espressoDark,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      entry['badge']?.toString() ?? 'Audit',
                      style: const TextStyle(
                        color: Color(0xFFFFC107),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(entry['detail']?.toString() ?? '')),
                  Text(
                    entry['meta']?.toString() ?? '',
                    style: const TextStyle(color: _textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateParam(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  String _formatMoney(num value) => 'RM ${value.toStringAsFixed(2)}';

  String _formatTxTimestamp(String raw) {
    final trimmed = raw.trim();
    if (trimmed.length >= 16) return trimmed.substring(0, 16);
    return trimmed.isEmpty ? '—' : trimmed;
  }

  Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{};
  }

  List<dynamic> _asList(dynamic value) {
    return value is List ? value : const <dynamic>[];
  }

  double _asDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }

  int _asInt(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  DateTime _shiftTxDate(DateTime base, int direction) {
    if (_txPeriod == 'daily') {
      return DateTime(base.year, base.month, base.day + direction);
    }
    if (_txPeriod == 'weekly') {
      return DateTime(base.year, base.month, base.day + (7 * direction));
    }
    // Pin to day 1 so Jan 31 -> Feb never overflows into Mar.
    return DateTime(base.year, base.month + direction, 1);
  }

  Future<void> _pickTxDate() async {
    final firstDate = DateTime(2024);
    final lastDate = DateTime.now().add(const Duration(days: 365));
    final initialDate = _txAnchorDate.isBefore(firstDate)
        ? firstDate
        : _txAnchorDate.isAfter(lastDate)
        ? lastDate
        : _txAnchorDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _txAnchorDate = picked;
      _txPage = 1;
    });
    _loadTransactionSummary();
  }

  Future<void> _loadTransactionSummary() async {
    final reqId = ++_txRequestId;
    setState(() {
      _txLoading = true;
      _txError = null;
    });

    final query = Uri(queryParameters: {
      'period': _txPeriod,
      'date': _formatDateParam(_txAnchorDate),
      'source': _txSource,
      'payment_status': _txPaymentFilter,
      'page': _txPage.toString(),
      'page_size': _txPageSize.toString(),
    }).query;

    try {
      final res = await _api.fetchTransactionSummary(
        '/admin/transaction_summary.php?$query',
      );
      if (!mounted || reqId != _txRequestId) return;

      if (res['status'] != 'ok') {
        setState(() {
          _txError = res['message']?.toString() ??
              'Failed to load transaction summary.';
          _txLoading = false;
        });
        return;
      }

      setState(() {
        _txData = res;
        _txLoading = false;
      });
    } catch (e) {
      if (!mounted || reqId != _txRequestId) return;
      setState(() {
        _txError = e.toString().replaceFirst('Exception: ', '');
        _txLoading = false;
      });
    }
  }

  Widget _buildReconciliationTab() {
    return _buildTransactionSummarySection();
  }

  Widget _buildTransactionSummarySection() {
    final range = _asMap(_txData?['range']);
    final rangeLabel =
        range['label']?.toString() ?? _formatDateParam(_txAnchorDate);
    final summary = _asMap(_txData?['summary']);
    final breakdown = _asMap(_txData?['breakdown']);
    final series = _asList(_txData?['series']);
    final transactions = _asList(_txData?['transactions']);
    final pagination = _asMap(_txData?['pagination']);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderSoft),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A1A120B),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Transaction Summary & Reconciliation (FR-ADM-13)',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: _espressoDark,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Net revenue counts paid, non-cancelled orders only.',
                    style: TextStyle(fontSize: 12, color: _textMuted),
                  ),
                ],
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _espressoDark,
                  side: const BorderSide(color: _borderSoft),
                ),
                onPressed: _txLoading ? null : _loadTransactionSummary,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Refresh Summary'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildTxControls(rangeLabel),
          const SizedBox(height: 16),
          if (_txLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_txError != null)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFDECEA),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF5C2C0)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: Color(0xFFB3261E)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _txError!,
                      style: const TextStyle(color: Color(0xFFB3261E)),
                    ),
                  ),
                  TextButton(
                    onPressed: _loadTransactionSummary,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            )
          else if (_txData != null) ...[
              _buildTxKpiGrid(summary),
              const SizedBox(height: 16),
              _buildTxTrendCard(series),
              const SizedBox(height: 16),
              _buildTxBreakdownRow(breakdown),
              const SizedBox(height: 16),
              _buildTxRecordsTable(transactions, pagination),
            ],
        ],
      ),
    );
  }

  Widget _buildTxControls(String rangeLabel) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _bgCream,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderSoft),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          SegmentedButton<String>(
            style: ButtonStyle(
              backgroundColor: WidgetStateProperty.resolveWith<Color?>(
                    (states) => states.contains(WidgetState.selected)
                    ? _espressoDark
                    : Colors.white,
              ),
              foregroundColor: WidgetStateProperty.resolveWith<Color?>(
                    (states) => states.contains(WidgetState.selected)
                    ? Colors.white
                    : _espressoDark,
              ),
              side: const WidgetStatePropertyAll<BorderSide>(
                BorderSide(color: _borderSoft),
              ),
            ),
            segments: const [
              ButtonSegment(value: 'daily', label: Text('Daily')),
              ButtonSegment(value: 'weekly', label: Text('Weekly')),
              ButtonSegment(value: 'monthly', label: Text('Monthly')),
            ],
            selected: {_txPeriod},
            onSelectionChanged: (values) {
              setState(() {
                _txPeriod = values.first;
                _txPage = 1;
              });
              _loadTransactionSummary();
            },
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 2,
            runSpacing: 4,
            children: [
              IconButton(
                tooltip: 'Previous period',
                visualDensity: VisualDensity.compact,
                onPressed: _txLoading
                    ? null
                    : () {
                  setState(() {
                    _txAnchorDate = _shiftTxDate(_txAnchorDate, -1);
                    _txPage = 1;
                  });
                  _loadTransactionSummary();
                },
                icon: const Icon(Icons.chevron_left),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: _espressoDark,
                  side: const BorderSide(color: _borderSoft),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
                onPressed: _txLoading ? null : _pickTxDate,
                icon: const Icon(Icons.calendar_today, size: 15),
                label: Text(rangeLabel),
              ),
              IconButton(
                tooltip: 'Next period',
                visualDensity: VisualDensity.compact,
                onPressed: _txLoading
                    ? null
                    : () {
                  setState(() {
                    _txAnchorDate = _shiftTxDate(_txAnchorDate, 1);
                    _txPage = 1;
                  });
                  _loadTransactionSummary();
                },
                icon: const Icon(Icons.chevron_right),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: _txLoading
                    ? null
                    : () {
                  setState(() {
                    _txAnchorDate = DateTime.now();
                    _txPage = 1;
                  });
                  _loadTransactionSummary();
                },
                child: const Text(
                  'Today',
                  style: TextStyle(color: _accentOrange),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Source:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _textMuted,
                ),
              ),
              for (final item in const [
                ('all', 'All'),
                ('online', 'Online'),
                ('walk_in', 'Walk-In'),
              ])
                _buildTxFilterChip(
                  label: item.$2,
                  selected: _txSource == item.$1,
                  onSelected: () {
                    setState(() {
                      _txSource = item.$1;
                      _txPage = 1;
                    });
                    _loadTransactionSummary();
                  },
                ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Table:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _textMuted,
                ),
              ),
              for (final item in const [
                ('all', 'All'),
                ('paid', 'Paid'),
                ('unpaid', 'Unpaid'),
                ('cancelled', 'Cancelled'),
              ])
                _buildTxFilterChip(
                  label: item.$2,
                  selected: _txPaymentFilter == item.$1,
                  onSelected: () {
                    setState(() {
                      _txPaymentFilter = item.$1;
                      _txPage = 1;
                    });
                    _loadTransactionSummary();
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTxFilterChip({
    required String label,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    return ChoiceChip(
      showCheckmark: false,
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: selected ? Colors.white : _espressoDark,
        ),
      ),
      selected: selected,
      selectedColor: _espressoDark,
      backgroundColor: Colors.white,
      side: BorderSide(color: selected ? _espressoDark : _borderSoft),
      onSelected: _txLoading ? null : (_) => onSelected(),
    );
  }

  Widget _buildTxKpiGrid(Map<String, dynamic> s) {
    final tiles = [
      (
      'NET REVENUE',
      _formatMoney(_asDouble(s['net_revenue'])),
      '${_asInt(s['paid_orders'])} paid order(s)',
      _espressoDark,
      _greenStock,
      ),
      (
      'AVG ORDER VALUE',
      _formatMoney(_asDouble(s['avg_order_value'])),
      'Subtotal ${_formatMoney(_asDouble(s['gross_subtotal']))}',
      _espressoDark,
      _textMuted,
      ),
      (
      'DISCOUNTS & FEES',
      '-${_formatMoney(_asDouble(s['total_discounts']))}',
      'Delivery +${_formatMoney(_asDouble(s['total_delivery_fees']))}',
      _accentOrange,
      _textMuted,
      ),
      (
      'ORDER TOTALS',
      '${_asInt(s['total_orders'])} total',
      '${_asInt(s['completed_orders'])} done • ${_asInt(s['cancelled_orders'])} cancelled • ${_asInt(s['unpaid_orders'])} unpaid',
      _espressoDark,
      _textMuted,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth > 900
            ? 4
            : constraints.maxWidth > 550
            ? 2
            : 1;
        final width =
        ((constraints.maxWidth - (12 * (cols - 1))) / cols).floorToDouble();

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: tiles
              .map(
                (t) => Container(
              width: width,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _bgCream,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _borderSoft),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.$1,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _textMuted,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    t.$2,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: t.$4,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    t.$3,
                    style: TextStyle(fontSize: 12, color: t.$5),
                  ),
                ],
              ),
            ),
          )
              .toList(),
        );
      },
    );
  }

  Widget _buildTxTrendCard(List<dynamic> series) {
    double maxRevenue = 0;
    for (final raw in series) {
      final rev = _asDouble(_asMap(raw)['net_revenue']);
      if (rev > maxRevenue) maxRevenue = rev;
    }

    final barRows = Column(
      children: series.map((raw) {
        final item = _asMap(raw);
        final rev = _asDouble(item['net_revenue']);
        final count = _asInt(item['order_count']);
        final double ratio = maxRevenue > 0 ? rev / maxRevenue : 0.0;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              SizedBox(
                width: 68,
                child: Text(
                  item['label']?.toString() ?? '',
                  style: const TextStyle(fontSize: 12, color: _textMuted),
                ),
              ),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 12,
                    backgroundColor: const Color(0xFFF3ECE3),
                    valueColor:
                    const AlwaysStoppedAnimation<Color>(_accentOrange),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 150,
                child: Text(
                  '${_formatMoney(rev)} ($count)',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _espressoDark,
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _bgCream,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _txPeriod == 'daily'
                ? 'Hourly Sales Trend (Paid)'
                : 'Daily Sales Trend (Paid)',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: _espressoDark,
            ),
          ),
          const SizedBox(height: 10),
          if (series.isEmpty || maxRevenue <= 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No paid sales recorded in this period.',
                style: TextStyle(color: _textMuted, fontSize: 13),
              ),
            )
          else if (series.length > 10)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: SingleChildScrollView(child: barRows),
            )
          else
            barRows,
        ],
      ),
    );
  }

  Widget _buildTxBreakdownRow(Map<String, dynamic> breakdown) {
    final byPayment = _asList(breakdown['by_payment_method']);
    final bySource = _asList(breakdown['by_source']);
    final byStatus = _asList(breakdown['by_status']);

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 900 ? 3 : 1;
        final width =
        ((constraints.maxWidth - (12 * (cols - 1))) / cols).floorToDouble();

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: width,
              child: _buildTxBreakdownCard(
                'By Payment Method (Paid)',
                byPayment,
                'payment_method',
              ),
            ),
            SizedBox(
              width: width,
              child: _buildTxBreakdownCard(
                'By Order Source (Paid)',
                bySource,
                'source',
              ),
            ),
            SizedBox(
              width: width,
              child: _buildTxBreakdownCard(
                'By Order Status (All)',
                byStatus,
                'status',
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTxBreakdownCard(
      String title,
      List<dynamic> items,
      String labelKey,
      ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _bgCream,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: _espressoDark,
            ),
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            const Text(
              'No records.',
              style: TextStyle(fontSize: 12, color: _textMuted),
            )
          else
            ...items.map((raw) {
              final m = _asMap(raw);
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${m[labelKey] ?? '—'} (${_asInt(m['order_count'])})',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          color: _espressoDark,
                        ),
                      ),
                    ),
                    Text(
                      _formatMoney(_asDouble(m['total_amount'])),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _accentOrange,
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  ({Color bg, Color fg}) _txStatusColors(String status) {
    switch (status.trim().toLowerCase()) {
      case 'completed':
      case 'paid':
        return (bg: const Color(0xFFD3F5E1), fg: const Color(0xFF1E7E34));
      case 'cancelled':
        return (bg: const Color(0xFFFDECEA), fg: const Color(0xFFB3261E));
      case 'unpaid':
      case 'pending':
        return (bg: const Color(0xFFFFF4E0), fg: const Color(0xFF9A5B00));
      case 'preparing':
        return (bg: const Color(0xFFFFEFE6), fg: _accentOrange);
      case 'ready for pickup':
      case 'ready for delivery':
      case 'out for delivery':
        return (bg: const Color(0xFFE3F2FD), fg: const Color(0xFF1565C0));
      default:
        return (bg: const Color(0xFFF5EFE6), fg: _espressoDark);
    }
  }

  Widget _buildTxRecordsTable(
      List<dynamic> rows,
      Map<String, dynamic> pagination,
      ) {
    final totalRows = _asInt(pagination['total_rows']);
    final rawTotalPages = _asInt(pagination['total_pages']);
    final totalPages = rawTotalPages < 1 ? 1 : rawTotalPages;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                'Transaction Records ($totalRows)',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _espressoDark,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Page $_txPage / $totalPages',
                    style: const TextStyle(fontSize: 12, color: _textMuted),
                  ),
                  IconButton(
                    onPressed: _txLoading || _txPage <= 1
                        ? null
                        : () {
                      setState(() => _txPage--);
                      _loadTransactionSummary();
                    },
                    icon: const Icon(Icons.chevron_left),
                  ),
                  IconButton(
                    onPressed: _txLoading || _txPage >= totalPages
                        ? null
                        : () {
                      setState(() => _txPage++);
                      _loadTransactionSummary();
                    },
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No transactions match these filters.',
                  style: TextStyle(color: _textMuted),
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final tableWidth =
                constraints.maxWidth < 1040 ? 1040.0 : constraints.maxWidth;

                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: tableWidth,
                    child: Column(
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'ORDER ID',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _textMuted,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 76,
                                child: Text(
                                  'RECEIPT',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _textMuted,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(
                                  'DATE / TIME',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _textMuted,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(
                                  'CUSTOMER',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _textMuted,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'SOURCE',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _textMuted,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 1,
                                child: Text(
                                  'ITEMS',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _textMuted,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(
                                  'PAYMENT',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _textMuted,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'STATUS',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _textMuted,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'TOTAL',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _textMuted,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1, color: _borderSoft),
                        for (int i = 0; i < rows.length; i++) ...[
                          _buildTxRecordRow(_asMap(rows[i])),
                          if (i < rows.length - 1)
                            const Divider(height: 1, color: _borderSoft),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildTxRecordRow(Map<String, dynamic> r) {
    final rawCode = (r['order_code'] ?? '').toString().trim();
    final orderId = (r['order_id'] ?? '').toString().trim();
    final receiptRef =
    (rawCode.isNotEmpty ? rawCode : orderId).replaceFirst('#', '').trim();
    final code = receiptRef.isNotEmpty ? receiptRef : '0';
    final isLoadingReceipt =
        receiptRef.isNotEmpty && _loadingReceiptRef == receiptRef;
    final status = r['order_status']?.toString() ?? 'Unknown';
    final colors = _txStatusColors(status);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              code.startsWith('#') ? code : '#$code',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: _espressoDark,
              ),
            ),
          ),
          SizedBox(
            width: 76,
            child: Center(
              child: isLoadingReceipt
                  ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: _accentOrange,
                ),
              )
                  : IconButton(
                tooltip: 'View receipt',
                icon: const Icon(Icons.receipt_long_outlined, size: 20),
                color: _accentOrange,
                onPressed: receiptRef.isEmpty || _loadingReceiptRef != null
                    ? null
                    : () => _handleViewReceipt(receiptRef),
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              _formatTxTimestamp(r['created_at']?.toString() ?? ''),
              style: const TextStyle(fontSize: 12, color: _textMuted),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              r['customer_name']?.toString() ?? 'Walk-In / Guest',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _espressoDark,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5EFE6),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  (r['source']?.toString() ?? 'ONLINE').toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: _espressoDark,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              _asInt(r['item_count']).toString(),
              style: const TextStyle(fontSize: 13, color: _espressoDark),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              '${r['payment_method'] ?? 'Unspecified'} (${r['payment_status'] ?? 'Unknown'})',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: _espressoDark),
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: colors.bg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  status,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: colors.fg,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              _formatMoney(_asDouble(r['total_amount'])),
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: _accentOrange,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditMenuItemDialog extends StatefulWidget {
  const _EditMenuItemDialog({
    required this.itemId,
    required this.item,
    required this.categories,
    required this.accentColor,
  });

  final int itemId;
  final Map<String, dynamic> item;
  final List<String> categories;
  final Color accentColor;

  @override
  State<_EditMenuItemDialog> createState() => _EditMenuItemDialogState();
}

class _MemberFormDialog extends StatefulWidget {
  const _MemberFormDialog({
    this.userId,
    this.member,
    required this.accentColor,
  });

  final int? userId;
  final Map<String, dynamic>? member;
  final Color accentColor;

  @override
  State<_MemberFormDialog> createState() => _MemberFormDialogState();
}

class _MemberFormDialogState extends State<_MemberFormDialog> {
  late final bool _isEdit = widget.member != null;
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;
  late final TextEditingController _locationController;
  late final TextEditingController _referralController;
  late final TextEditingController _passwordController;
  late bool _pdpaConsent;
  late bool _canUnlock;
  bool _unlockAccount = false;
  bool _obscurePassword = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final m = widget.member ?? {};
    final rawPdpa = m['pdpa_consent'];
    final failedAttempts =
        int.tryParse((m['failed_login_attempts'] ?? '0').toString()) ?? 0;
    final lockedUntil = (m['locked_until'] ?? '').toString().trim();

    _nameController = TextEditingController(
      text: (m['full_name'] ?? m['name'] ?? '').toString(),
    );
    _emailController = TextEditingController(
      text: (m['email'] ?? '').toString(),
    );
    _phoneController = TextEditingController(
      text: (m['phone_number'] ?? '').toString(),
    );
    _locationController = TextEditingController(
      text: (m['default_delivery_location'] ?? '').toString(),
    );
    _referralController = TextEditingController();
    _passwordController = TextEditingController();

    _pdpaConsent = _isEdit
        ? (rawPdpa != 0 && rawPdpa != false && rawPdpa?.toString() != '0')
        : true;
    _canUnlock = _isEdit && (failedAttempts > 0 || lockedUntil.isNotEmpty);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _locationController.dispose();
    _referralController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String _normalizePhone(String raw) {
    var compact = raw.trim().replaceAll(RegExp(r'[\s\-()]+'), '');
    if (compact.startsWith('+60')) {
      compact = '0${compact.substring(3)}';
    } else if (compact.startsWith('601') && compact.length >= 11) {
      compact = '0${compact.substring(2)}';
    }
    return compact;
  }

  void _submit() {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim().toLowerCase();
    final phone = _normalizePhone(_phoneController.text);
    final location = _locationController.text.trim();
    final referral = _referralController.text.trim().toUpperCase();
    final password = _passwordController.text;

    if (name.length < 3 ||
        name.length > 100 ||
        RegExp(r'[<>\x00-\x1F]').hasMatch(name)) {
      setState(() => _error = 'Full name must be 3 to 100 characters.');
      return;
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email) ||
        email.length > 120) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    if (!RegExp(r'^01[0-9]{8,9}$').hasMatch(phone)) {
      setState(
            () => _error = 'Enter a valid Malaysian mobile number (e.g. 0123456789).',
      );
      return;
    }
    if (location.length > 150) {
      setState(
            () => _error = 'Delivery location must be 150 characters or fewer.',
      );
      return;
    }

    final needsPassword = !_isEdit || password.isNotEmpty;
    if (needsPassword) {
      final validPass = password.length >= 8 &&
          password.length <= 72 &&
          RegExp(r'[A-Za-z]').hasMatch(password) &&
          RegExp(r'[0-9]').hasMatch(password);
      if (!validPass) {
        setState(
              () => _error =
          'Password must be 8–72 characters with at least a letter and a number.',
        );
        return;
      }
    }

    if (!_isEdit && !_pdpaConsent) {
      setState(() => _error = 'PDPA consent must be accepted.');
      return;
    }

    final payload = <String, dynamic>{
      if (_isEdit) 'user_id': widget.userId,
      'full_name': name,
      'email': email,
      'phone_number': phone,
      'default_delivery_location': location.isEmpty ? null : location,
      'pdpa_consent': _pdpaConsent,
      if (password.isNotEmpty) 'password': password,
      if (!_isEdit && referral.isNotEmpty) 'referred_by': referral,
      if (_isEdit && _unlockAccount) 'unlock_account': true,
    };

    Navigator.of(context).pop(payload);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEdit ? 'Edit Member Profile' : 'Add Member Profile'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Full Name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email Address',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone Number (e.g. 0123456789)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                decoration: InputDecoration(
                  labelText: _isEdit
                      ? 'New Password (leave blank to keep)'
                      : 'Password',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _locationController,
                decoration: const InputDecoration(
                  labelText: 'Default Delivery Location (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              if (!_isEdit) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _referralController,
                  decoration: const InputDecoration(
                    labelText: 'Referred By Code (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
              const SizedBox(height: 6),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'PDPA Consent Accepted',
                  style: TextStyle(fontSize: 13),
                ),
                value: _pdpaConsent,
                onChanged: (value) =>
                    setState(() => _pdpaConsent = value ?? false),
              ),
              if (_canUnlock)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Unlock account & reset failed login attempts',
                    style: TextStyle(fontSize: 13),
                  ),
                  value: _unlockAccount,
                  onChanged: (value) =>
                      setState(() => _unlockAccount = value ?? false),
                ),
              if (_error != null) ...[
                const SizedBox(height: 4),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFD93025),
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: widget.accentColor,
            foregroundColor: Colors.white,
          ),
          onPressed: _submit,
          child: Text(_isEdit ? 'Save Changes' : 'Create Member'),
        ),
      ],
    );
  }
}

class _EditMenuItemDialogState extends State<_EditMenuItemDialog> {
  static const List<String> _temps = ['Hot', 'Iced', 'N/A'];
  static const List<String> _foodCategories = ['Cakes', 'Brownies', 'Waffles'];

  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _imageUrlController;
  late String _category;
  late String _temperature;
  late bool _inStock;
  String? _error;

  @override
  void initState() {
    super.initState();
    final rawName =
    (widget.item['name'] ?? widget.item['item_name'] ?? '').toString();
    final parsedPrice = double.tryParse((widget.item['price'] ?? '').toString());
    final rawCat = (widget.item['category'] ?? '').toString();
    final rawTemp = (widget.item['temperature'] ?? '').toString().trim();
    final rawAvail = widget.item['is_available'];

    _nameController = TextEditingController(text: rawName);
    _priceController = TextEditingController(
      text: parsedPrice != null ? parsedPrice.toStringAsFixed(2) : '',
    );
    _descriptionController = TextEditingController(
      text: (widget.item['description'] ?? '').toString(),
    );
    _imageUrlController = TextEditingController(
      text: (widget.item['image_url'] ?? '').toString(),
    );

    _category = widget.categories.contains(rawCat)
        ? rawCat
        : widget.categories.first;
    _temperature = _temps.contains(rawTemp)
        ? rawTemp
        : (_foodCategories.contains(_category) ? 'N/A' : 'Iced');
    _inStock =
        rawAvail == 1 || rawAvail == true || rawAvail?.toString() == '1';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    _imageUrlController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    final price = double.tryParse(_priceController.text.trim());
    final desc = _descriptionController.text.trim();
    final imageUrl = _imageUrlController.text.trim();

    if (name.isEmpty) {
      setState(() => _error = 'Item name cannot be empty.');
      return;
    }
    if (price == null || price <= 0) {
      setState(() => _error = 'Enter a valid price greater than 0.');
      return;
    }

    Navigator.of(context).pop(<String, dynamic>{
      'item_id': widget.itemId,
      'name': name,
      'category': _category,
      'temperature': _temperature,
      'price': price,
      'description': desc.isEmpty ? null : desc,
      'image_url': imageUrl.isEmpty ? null : imageUrl,
      'is_available': _inStock ? 1 : 0,
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Menu Item'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Item Name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _priceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Price (RM)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(
                  labelText: 'Category',
                  border: OutlineInputBorder(),
                ),
                items: widget.categories
                    .map(
                      (cat) => DropdownMenuItem<String>(
                    value: cat,
                    child: Text(cat),
                  ),
                )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _category = value);
                  }
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _temperature,
                decoration: const InputDecoration(
                  labelText: 'Temperature',
                  border: OutlineInputBorder(),
                ),
                items: _temps
                    .map(
                      (temp) => DropdownMenuItem<String>(
                    value: temp,
                    child: Text(temp),
                  ),
                )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _temperature = value);
                  }
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _descriptionController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _imageUrlController,
                decoration: const InputDecoration(
                  labelText: 'Image URL (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('In Stock'),
                value: _inStock,
                onChanged: (value) => setState(() => _inStock = value),
              ),
              if (_error != null) ...[
                const SizedBox(height: 4),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFD93025),
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: widget.accentColor,
            foregroundColor: Colors.white,
          ),
          onPressed: _submit,
          child: const Text('Save Changes'),
        ),
      ],
    );
  }
}