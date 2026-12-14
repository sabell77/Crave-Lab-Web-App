import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/currency_formatter.dart';
import '../../models/order_model.dart';
import '../../providers/order_provider.dart';
import '../../widgets/cravelab_app_bar.dart';
import '../../widgets/four_digit_code_box.dart';
import '../../widgets/status_badge.dart';

class TicketScreen extends StatefulWidget {
  const TicketScreen({
    super.key,
    required this.order,
    this.onBackToMenu,
  });

  final OrderModel order;
  final VoidCallback? onBackToMenu;

  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  late final OrderProvider _provider;

  @override
  void initState() {
    super.initState();
    _provider = context.read<OrderProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _provider.startPolling(widget.order.orderId);
    });
  }

  @override
  void dispose() {
    if (_provider.order?.isFinished ?? true) {
      _provider.stopPolling();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OrderProvider>();
    final live = provider.order;
    final order = live != null && live.orderId == widget.order.orderId
        ? live
        : widget.order;

    return Scaffold(
      appBar: const CraveLabAppBar(subtitle: 'Your ticket'),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              FourDigitCodeBox(code: order.pin),
              const SizedBox(height: 12),
              Center(child: StatusBadge(status: order.status)),
              const SizedBox(height: 6),
              Text(
                provider.pollError ??
                    (order.isFinished
                        ? 'This order is closed.'
                        : 'Status updates every 10 seconds.'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: provider.pollError != null
                      ? AppColors.terracotta
                      : AppColors.textMuted,
                ),
              ),
              if (provider.emailSent != null) ...[
                const SizedBox(height: 6),
                Text(
                  provider.emailSent!
                      ? 'A confirmation was sent to your email.'
                      : 'We could not email you. Keep this code or download the receipt.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12),
                ),
              ],
              const SizedBox(height: 16),
              _Receipt(order: order),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Download PDF receipt'),
                onPressed: () => _downloadReceipt(order),
              ),
              TextButton(
                onPressed: () {
                  if (Navigator.of(context).canPop()) {
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  } else {
                    widget.onBackToMenu?.call();
                  }
                },
                child: const Text('Back to menu'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _downloadReceipt(OrderModel order) async {
    try {
      await Printing.sharePdf(
        bytes: await buildReceiptPdf(order),
        filename: 'CraveLab-${order.orderCode}.pdf',
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not create the PDF. Try again.')),
      );
    }
  }
}

List<(String, String)> _totalRows(OrderModel order) => [
  ('Subtotal', CurrencyFormatter.format(order.subtotal)),
  if (order.discount > 0)
    ('Discount', CurrencyFormatter.formatDiscount(order.discount)),
  if (order.deliveryFee > 0)
    ('Campus delivery', CurrencyFormatter.format(order.deliveryFee)),
  ('Total paid', CurrencyFormatter.format(order.total)),
];

List<(String, String)> _infoRows(OrderModel order) => [
  ('Order', order.orderCode),
  ('Date', order.createdAt),
  ('Paid with', '${order.paymentMethod} (simulated)'),
  (
  order.isDelivery ? 'Deliver to' : 'Collect at',
  order.isDelivery ? order.dropOffLocation ?? '' : 'CraveLab counter',
  ),
];

class _Receipt extends StatelessWidget {
  const _Receipt({required this.order});

  final OrderModel order;

  Widget _row((String, String) row) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(row.$1),
        const SizedBox(width: 12),
        Expanded(child: Text(row.$2, textAlign: TextAlign.end)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final row in _infoRows(order)) _row(row),
            const Divider(),
            for (final line in order.items) ...[
              _row((
              '${line.quantity} × ${line.name}',
              CurrencyFormatter.format(line.lineTotal),
              )),
              if (line.options.isNotEmpty)
                Text(
                  line.options,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
            ],
            const Divider(),
            for (final row in _totalRows(order)) _row(row),
          ],
        ),
      ),
    );
  }
}

String _latin1(String text) => String.fromCharCodes(
  text.replaceAll('×', 'x').runes.map((rune) => rune <= 255 ? rune : 63),
);

Future<Uint8List> buildReceiptPdf(OrderModel order) {
  final document = pw.Document();

  pw.Widget row((String, String) value, {bool bold = false}) {
    final style = pw.TextStyle(fontWeight: bold ? pw.FontWeight.bold : null);
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(_latin1(value.$1), style: style),
          pw.SizedBox(width: 12),
          pw.Expanded(
            child: pw.Text(
              _latin1(value.$2),
              style: style,
              textAlign: pw.TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a5,
      build: (context) => [
        pw.Text(
          'CraveLab receipt',
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 8),
        pw.Text(
          'Handover code: ${order.pin}',
          style: pw.TextStyle(fontSize: 26, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 10),
        for (final info in _infoRows(order)) row(info),
        pw.Divider(),
        for (final line in order.items) ...[
          row((
          '${line.quantity} x ${line.name}',
          CurrencyFormatter.format(line.lineTotal),
          )),
          if (line.options.isNotEmpty)
            pw.Text(
              _latin1(line.options),
              style: const pw.TextStyle(fontSize: 9),
            ),
        ],
        pw.Divider(),
        for (final total in _totalRows(order))
          row(total, bold: total.$1 == 'Total paid'),
      ],
    ),
  );
  return document.save();
}