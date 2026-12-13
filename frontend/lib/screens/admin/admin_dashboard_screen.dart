import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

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
      setState(() {
        _summary =
            (reportData['summary'] as Map<String, dynamic>?) ?? reportData;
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
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      _buildTabDropdown(),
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
                              const Divider(height: 20),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 20),
                      if (_selectedTab == 0) _buildSalesAndPinPanel(),
                      if (_selectedTab == 1) _buildMenuAndStockPanel(),
                      if (_selectedTab == 2) _buildWebPushPanel(),
                      if (_selectedTab == 3) _buildAuditLogsPanel(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabDropdown() {
    const tabLabels = [
      'Verifications & Members',
      'Stock ',
      'CraveLab Promotions',
      'Audit Logs',
    ];

    return SizedBox(
      width: 320,
      child: DropdownButtonFormField<int>(
        initialValue: _selectedTab,
        decoration: InputDecoration(
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _borderSoft),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _espressoDark),
          ),
        ),
        items: List.generate(
          tabLabels.length,
          (index) => DropdownMenuItem<int>(
            value: index,
            child: Text(
              tabLabels[index],
              style: const TextStyle(
                color: _espressoDark,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        onChanged: (value) {
          if (value != null) {
            setState(() => _selectedTab = value);
          }
        },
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
