import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

class OrderReceiptDialog extends StatelessWidget {
  const OrderReceiptDialog({
    super.key,
    required this.receipt,
  });

  final Map<String, dynamic> receipt;

  static const Color _bgCream = Color(0xFFFBF7F2);
  static const Color _espressoDark = Color(0xFF1A120B);
  static const Color _accentOrange = Color(0xFFE05A1E);
  static const Color _borderSoft = Color(0xFFE7DFD5);
  static const Color _textMuted = Color(0xFF6E6259);
  static const Color _greenPaid = Color(0xFF2E7D32);

  static Future<void> show(
      BuildContext context,
      Map<String, dynamic> receipt,
      ) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => OrderReceiptDialog(receipt: receipt),
    );
  }

  static double _asDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }

  static int _asInt(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static String _rm(double value) => 'RM ${value.toStringAsFixed(2)}';

  String _safeFileCode(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    return cleaned.isEmpty ? 'order' : cleaned;
  }

  List<Map<String, dynamic>> get _items {
    final raw = receipt['items'];
    if (raw is! List) return const [];
    return raw
        .whereType()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  String _buildPrintableHtml() {
    const esc = HtmlEscape();
    String e(Object? v) => esc.convert((v ?? '').toString());

    final orderCode = (receipt['order_code'] ?? receipt['order_id'] ?? '—').toString();
    final createdAt = (receipt['created_at'] ?? '').toString();
    final customerName = (receipt['customer_name'] ?? 'Walk-In / Guest').toString();
    final customerEmail = (receipt['customer_email'] ?? '').toString();
    final customerPhone = (receipt['customer_phone'] ?? '').toString();
    final fulfillment = (receipt['fulfillment_method'] ?? '—').toString();
    final orderStatus = (receipt['order_status'] ?? '—').toString();
    final payMethod = (receipt['payment_method'] ?? 'Unspecified').toString();
    final payStatus = (receipt['payment_status'] ?? 'Unknown').toString();
    final subtotal = _asDouble(receipt['subtotal_amount']);
    final discount = _asDouble(receipt['discount_amount']);
    final deliveryFee = _asDouble(receipt['delivery_fee']);
    final total = _asDouble(receipt['total_amount']);

    final rowsBuffer = StringBuffer();
    if (_items.isEmpty) {
      rowsBuffer.writeln(
        '<tr><td colspan="2" class="muted">No itemized records found.</td></tr>',
      );
    } else {
      for (final item in _items) {
        final name = e(item['item_name'] ?? 'Item');
        final qty = _asInt(item['quantity']);
        final unit = _asDouble(item['unit_price']);
        final line = item.containsKey('line_total')
            ? _asDouble(item['line_total'])
            : qty * unit;
        rowsBuffer.writeln(
          '<tr>'
              '<td>$name <span class="muted">&times; $qty (${_rm(unit)})</span></td>'
              '<td class="right">${_rm(line)}</td>'
              '</tr>',
        );
      }
    }

    return '''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>CraveLab Receipt #${e(orderCode)}</title>
<style>
  body { font-family: Arial, sans-serif; background: #fbf7f2; color: #1a120b; margin: 0; padding: 24px; }
  .card { max-width: 480px; margin: 0 auto; background: #fff; border: 1px solid #e7dfd5; border-radius: 14px; padding: 24px; }
  .brand { font-size: 24px; font-weight: 800; margin: 0; }
  .brand span { color: #e05a1e; }
  .sub { color: #6e6259; font-size: 13px; margin: 4px 0 18px; }
  .meta { font-size: 13px; line-height: 1.7; border-top: 1px solid #e7dfd5; border-bottom: 1px solid #e7dfd5; padding: 12px 0; margin-bottom: 16px; }
  .meta strong { display: inline-block; width: 120px; color: #6e6259; }
  table { width: 100%; border-collapse: collapse; font-size: 14px; margin-bottom: 16px; }
  td { padding: 8px 0; border-bottom: 1px dashed #e7dfd5; vertical-align: top; }
  .right { text-align: right; white-space: nowrap; font-family: monospace; }
  .muted { color: #6e6259; font-size: 12px; }
  .totals { font-size: 14px; line-height: 1.8; text-align: right; }
  .grand { font-size: 18px; font-weight: 800; color: #e05a1e; margin-top: 6px; padding-top: 8px; border-top: 2px solid #1a120b; }
  .actions { margin-top: 20px; text-align: center; }
  .btn { background: #1a120b; color: #fff; border: none; border-radius: 8px; padding: 10px 18px; font-size: 14px; font-weight: 700; cursor: pointer; }
  .footer { text-align: center; color: #6e6259; font-size: 12px; margin-top: 18px; }
  @media print {
    body { background: #fff; padding: 0; }
    .card { border: none; box-shadow: none; max-width: 100%; padding: 0; }
    .no-print { display: none !important; }
  }
</style>
</head>
<body>
  <div class="card">
    <p class="brand">Crave<span>Lab</span></p>
    <p class="sub">Digital Order Receipt &bull; #${e(orderCode)}</p>
    <div class="meta">
      <div><strong>Order ID</strong> #${e(orderCode)}</div>
      <div><strong>Date</strong> ${e(createdAt.isEmpty ? '—' : createdAt)}</div>
      <div><strong>Customer</strong> ${e(customerName)}</div>
      ${customerPhone.isNotEmpty ? '<div><strong>Phone</strong> ${e(customerPhone)}</div>' : ''}
      ${customerEmail.isNotEmpty ? '<div><strong>Email</strong> ${e(customerEmail)}</div>' : ''}
      <div><strong>Fulfillment</strong> ${e(fulfillment)}</div>
      <div><strong>Status</strong> ${e(orderStatus)}</div>
      <div><strong>Payment</strong> ${e('$payMethod ($payStatus)')}</div>
    </div>
    <table>${rowsBuffer.toString()}</table>
    <div class="totals">
      <div>Subtotal: <span class="right">${_rm(subtotal)}</span></div>
      ${discount > 0 ? '<div>Discount: <span class="right">-${_rm(discount)}</span></div>' : ''}
      ${deliveryFee > 0 ? '<div>Delivery Fee: <span class="right">${_rm(deliveryFee)}</span></div>' : ''}
      <div class="grand">Total: ${_rm(total)}</div>
    </div>
    <div class="actions no-print">
      <button class="btn" onclick="window.print()">Print / Save as PDF</button>
    </div>
    <p class="footer">Thank you for ordering with CraveLab.</p>
  </div>
</body>
</html>''';
  }

  void _downloadHtml(String html, String filename) {
    final bytes = utf8.encode(html);
    final blob = web.Blob(
      [bytes.toJS].toJS,
      web.BlobPropertyBag(type: 'text/html;charset=utf-8'),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = url
      ..download = filename;
    web.document.body?.appendChild(anchor);
    anchor.click();
    anchor.remove();
    web.URL.revokeObjectURL(url);
  }

  void _openPrintableTab(BuildContext context) {
    final html = _buildPrintableHtml();
    final code = _safeFileCode(
      (receipt['order_code'] ?? receipt['order_id'] ?? 'order').toString(),
    );
    final bytes = utf8.encode(html);
    final blob = web.Blob(
      [bytes.toJS].toJS,
      web.BlobPropertyBag(type: 'text/html;charset=utf-8'),
    );
    final url = web.URL.createObjectURL(blob);
    final newWin = web.window.open(url, '_blank');

    if (newWin == null) {
      web.URL.revokeObjectURL(url);
      _downloadHtml(html, 'cravelab_receipt_$code.html');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Popup blocked — downloaded receipt HTML instead.'),
        ),
      );
      return;
    }

    Future<void>.delayed(
      const Duration(seconds: 60),
          () => web.URL.revokeObjectURL(url),
    );
  }

  Widget _metaRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 105,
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

  Widget _totalRow(String label, String value, {bool isGrand = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: isGrand ? 16 : 13,
              fontWeight: isGrand ? FontWeight.w800 : FontWeight.w600,
              color: isGrand ? _espressoDark : _textMuted,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: isGrand ? 16 : 13,
              fontWeight: isGrand ? FontWeight.w800 : FontWeight.w600,
              color: isGrand ? _accentOrange : _espressoDark,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final orderCode =
    (receipt['order_code'] ?? receipt['order_id'] ?? '—').toString();
    final createdAt = (receipt['created_at'] ?? '').toString();
    final customerName =
    (receipt['customer_name'] ?? 'Walk-In / Guest').toString();
    final fulfillment = (receipt['fulfillment_method'] ?? '—').toString();
    final status = (receipt['order_status'] ?? '—').toString();
    final payMethod = (receipt['payment_method'] ?? 'Unspecified').toString();
    final payStatus = (receipt['payment_status'] ?? 'Unknown').toString();
    final subtotal = _asDouble(receipt['subtotal_amount']);
    final discount = _asDouble(receipt['discount_amount']);
    final deliveryFee = _asDouble(receipt['delivery_fee']);
    final total = _asDouble(receipt['total_amount']);
    final isPaid = payStatus.trim().toLowerCase() == 'paid';

    return AlertDialog(
      backgroundColor: Colors.white,
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      title: Row(
        children: [
          const Text(
            'Crave',
            style: TextStyle(
              color: _espressoDark,
              fontWeight: FontWeight.w800,
              fontSize: 20,
            ),
          ),
          const Text(
            'Lab',
            style: TextStyle(
              color: _accentOrange,
              fontWeight: FontWeight.w800,
              fontSize: 20,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Receipt #$orderCode',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _espressoDark,
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isPaid ? const Color(0xFFD3F5E1) : const Color(0xFFFFF4E0),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              payStatus.toUpperCase(),
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: isPaid ? _greenPaid : const Color(0xFF9A5B00),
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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _bgCream,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _borderSoft),
                ),
                child: Column(
                  children: [
                    _metaRow('Date', createdAt.isEmpty ? '—' : createdAt),
                    _metaRow('Customer', customerName),
                    _metaRow('Fulfillment', fulfillment),
                    _metaRow('Status', status),
                    _metaRow('Payment', '$payMethod ($payStatus)'),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Items',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _espressoDark,
                ),
              ),
              const Divider(height: 12, color: _borderSoft),
              if (_items.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No itemized records found.',
                    style: TextStyle(color: _textMuted, fontSize: 13),
                  ),
                )
              else
                ..._items.map((item) {
                  final name = (item['item_name'] ?? 'Item').toString();
                  final qty = _asInt(item['quantity']);
                  final unit = _asDouble(item['unit_price']);
                  final line = item.containsKey('line_total')
                      ? _asDouble(item['line_total'])
                      : qty * unit;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: _espressoDark,
                                ),
                              ),
                              Text(
                                '$qty × ${_rm(unit)}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: _textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          _rm(line),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _espressoDark,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              const Divider(height: 18, color: _borderSoft),
              _totalRow('Subtotal', _rm(subtotal)),
              if (discount > 0) _totalRow('Discount', '-${_rm(discount)}'),
              if (deliveryFee > 0)
                _totalRow('Delivery Fee', _rm(deliveryFee)),
              const Divider(height: 14, color: _espressoDark),
              _totalRow('Total', _rm(total), isGrand: true),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        OutlinedButton.icon(
          onPressed: () {
            final code = _safeFileCode(orderCode);
            _downloadHtml(
              _buildPrintableHtml(),
              'cravelab_receipt_$code.html',
            );
          },
          icon: const Icon(Icons.download_outlined, size: 17),
          label: const Text('Download'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: _espressoDark,
            foregroundColor: Colors.white,
          ),
          onPressed: () => _openPrintableTab(context),
          icon: const Icon(Icons.print_outlined, size: 17),
          label: const Text('Print / Save PDF'),
        ),
      ],
    );
  }
}