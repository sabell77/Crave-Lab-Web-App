import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:web/web.dart' as web;

import '../../../providers/auth_provider.dart';
import '../../../services/admin_api_service.dart';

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

  static const _fallbackReconciliationRows = [
    {
      'order_id': '#CL-8842',
      'channel': 'ONLINE',
      'customer': 'Victoria Natasha',
      'payment_provider': "Touch 'n Go eWallet",
      'total': '19.60',
      'status': 'Ready for Pickup',
    },
    {
      'order_id': '#CL-8841',
      'channel': 'ONLINE',
      'customer': 'Aiman Hakim',
      'payment_provider': 'DuitNow QR',
      'total': '23.50',
      'status': 'Ready for Delivery',
    },
    {
      'order_id': '#CL-8840',
      'channel': 'WALK-IN',
      'customer': 'Walk-In Counter #14',
      'payment_provider': 'Cash',
      'total': '18.00',
      'status': 'Ready for Pickup',
    },
  ];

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
    'Milk tea',
    'Brownies',
  ];

  late final AdminApiService _api = widget._api ?? AdminApiService();
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _itemNameController = TextEditingController();
  final TextEditingController _itemPriceController = TextEditingController();

  String _selectedCategory = _menuCategories.first;
  int _selectedTab = 0;
  bool _loading = false;
  String? _statusMessage;
  Map<String, dynamic> _summary = {};
  List<dynamic> _reconciliationOrders = [];
  List<dynamic> _menuItems = [];
  List<dynamic> _members = [];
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
      final rawOrders =
          reportData['orders'] ??
              reportData['reconciliation'] ??
              summaryMap['recent_orders'];

      setState(() {
        _summary = summaryMap;
        _reconciliationOrders = rawOrders is List ? rawOrders : [];
        _menuItems = results[1];
        _members = results[2];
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
        });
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
        item['is_available'] == 1 || item['is_available'] == true;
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
                  onPressed: _loadAllAdminData,
                  icon: const Icon(Icons.refresh, color: Colors.white),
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
          Expanded(
            child: _loading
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
                if (_selectedTab == 1) _buildReconciliationCard(),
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
      (label: 'Reconciliation', icon: Icons.receipt_long_outlined),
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
                        fontWeight: isSelected
                            ? FontWeight.w800
                            : FontWeight.w600,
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

  Widget _buildReconciliationCard() {
    final List<dynamic> rows = _reconciliationOrders.isNotEmpty
        ? _reconciliationOrders
        : _fallbackReconciliationRows;
    final unmatchedCount = _summary['unmatched_callbacks'] ?? 0;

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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              const Text(
                'Daily Order & Payment Gateway Reconciliation (FR-ADM-13)',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _espressoDark,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: _greenStock,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '$unmatchedCount Unmatched Gateway Callbacks',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _greenStock,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final tableWidth = constraints.maxWidth < 780
                  ? 780.0
                  : constraints.maxWidth;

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
                            Expanded(
                              flex: 2,
                              child: Text(
                                'CHANNEL',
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
                              flex: 3,
                              child: Text(
                                'PAYMENT PROVIDER',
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
                                'TOTAL (MYR)',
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
                          ],
                        ),
                      ),
                      const Divider(height: 1, color: _borderSoft),
                      for (int i = 0; i < rows.length; i++) ...[
                        _buildReconciliationRow(rows[i]),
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

  Widget _buildReconciliationRow(dynamic rawRow) {
    final map = rawRow is Map<String, dynamic>
        ? rawRow
        : rawRow is Map
        ? Map<String, dynamic>.from(rawRow)
        : <String, dynamic>{};

    final rawCode = (map['order_id'] ?? map['order_code'] ?? '#CL-0000')
        .toString();
    final orderId = rawCode.startsWith('#') ? rawCode : '#$rawCode';
    final channel =
    (map['channel'] ?? map['order_source'] ?? 'ONLINE')
        .toString()
        .toUpperCase();
    final customer =
    (map['customer'] ??
        map['customer_name'] ??
        map['full_name'] ??
        'Walk-In Counter')
        .toString();
    final provider =
    (map['payment_provider'] ?? map['payment_method'] ?? 'Cash')
        .toString();
    final rawTotal = map['total'] ?? map['total_amount'] ?? '0.00';
    final numericTotal = double.tryParse(rawTotal.toString());
    final formattedTotal = numericTotal != null
        ? 'RM ${numericTotal.toStringAsFixed(2)}'
        : rawTotal.toString().startsWith('RM')
        ? rawTotal.toString()
        : 'RM $rawTotal';
    final status =
    (map['status'] ?? map['order_status'] ?? 'Ready for Pickup').toString();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              orderId,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: _espressoDark,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5EFE6),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  channel,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: _espressoDark,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              customer,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _espressoDark,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              provider,
              style: const TextStyle(
                fontSize: 13,
                color: _espressoDark,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formattedTotal,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: _accentOrange,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFD3F5E1),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  status,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1E7E34),
                  ),
                ),
              ),
            ),
          ),
        ],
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
          Text(
            'Registered Members (${_members.length})',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          ..._members.map((member) {
            final map = member is Map<String, dynamic>
                ? member
                : <String, dynamic>{};
            final name = (map['full_name'] ?? map['name'] ?? 'Member')
                .toString();
            final email = (map['email'] ?? '').toString();
            final role = (map['role'] ?? 'customer').toString();
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                name,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(email.isEmpty ? role : '$email • $role'),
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
            final title = (map['name'] ?? map['item_name'] ?? 'Item')
                .toString();
            final price = map['price']?.toString() ?? '0.00';
            final category = map['category']?.toString() ?? 'General';
            final inStock =
                map['is_available'] == 1 || map['is_available'] == true;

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
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: inStock
                          ? _greenStock
                          : const Color(0xFFD93025),
                    ),
                    onPressed: () => _handleToggleStock(map),
                    child: Text(inStock ? 'IN STOCK' : 'SOLD OUT'),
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
}