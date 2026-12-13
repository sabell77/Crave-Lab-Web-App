import 'package:flutter/material.dart';

import '../../../services/admin_api_service.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key, AdminApiService? apiService})
    : _api = apiService;

  final AdminApiService? _api;

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  late final AdminApiService _api = widget._api ?? AdminApiService();
  final TextEditingController _pinController = TextEditingController();

  bool _loading = false;
  String? _statusMessage;
  Map<String, dynamic> _summary = {};
  List<dynamic> _menuItems = [];
  List<dynamic> _members = [];

  @override
  void initState() {
    super.initState();
    _loadAllAdminData();
  }

  @override
  void dispose() {
    _pinController.dispose();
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
      final reportData = results[0] as Map<String, dynamic>;
      setState(() {
        _summary = (reportData['summary'] as Map<String, dynamic>?) ?? {};
        _menuItems = results[1] as List<dynamic>;
        _members = results[2] as List<dynamic>;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('CraveLab Admin Dashboard'),
        actions: [
          IconButton(
            onPressed: _loadAllAdminData,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_statusMessage != null) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(_statusMessage!),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Text(
                  'Orders: ${_summary['total_orders'] ?? 0} | '
                  'Revenue: RM ${_summary['total_revenue'] ?? '0.00'} | '
                  'Menu Items: ${_menuItems.length} | '
                  'Members: ${_members.length}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _pinController,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  decoration: const InputDecoration(
                    labelText: '4-Digit Handover PIN',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                ElevatedButton(
                  onPressed: _handleVerifyPin,
                  child: const Text('Verify 4-Digit Code'),
                ),
              ],
            ),
    );
  }
}
