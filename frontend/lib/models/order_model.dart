import '../core/utils/currency_formatter.dart';

class OrderLine {
  final String name;
  final int quantity;
  final double lineTotal;
  final String options;

  const OrderLine({
    required this.name,
    required this.quantity,
    required this.lineTotal,
    this.options = '',
  });

  factory OrderLine.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options']?.toString() ?? '';
    return OrderLine(
      name: json['name']?.toString() ?? '',
      quantity: int.tryParse('${json['quantity'] ?? 1}') ?? 1,
      lineTotal: CurrencyFormatter.toDouble(json['line_total']),
      options: rawOptions.isNotEmpty ? rawOptions : _describe(json),
    );
  }

  static String _describe(Map<String, dynamic> json) {
    final parts = <String>[
      if (json['sweetness'] != null) 'Sweetness ${json['sweetness']}',
      if (json['ice_level'] != null) '${json['ice_level']}',
    ];
    final rawAddons = json['addons'];
    final addonList = rawAddons is List ? rawAddons : const [];
    for (final entry in addonList) {
      if (entry is! Map) continue;
      final addon = Map<String, dynamic>.from(entry);
      if (addon.containsKey('component')) {
        final detail = _describe(addon);
        parts.add(
          detail.isEmpty
              ? '${addon['component']}'
              : '${addon['component']} (${detail.replaceAll(' · ', ', ')})',
        );
      } else if (addon['name'] != null) {
        parts.add('${addon['name']}');
      }
    }
    return parts.join(' · ');
  }
}

class OrderModel {
  final int orderId;
  final String orderCode;
  final String status;
  final String fulfillment;
  final String? dropOffLocation;
  final String paymentMethod;
  final String pin;
  final String createdAt;
  final double subtotal;
  final double discount;
  final double deliveryFee;
  final double total;
  final List<OrderLine> items;

  const OrderModel({
    required this.orderId,
    required this.orderCode,
    required this.status,
    required this.fulfillment,
    required this.dropOffLocation,
    required this.paymentMethod,
    required this.pin,
    required this.createdAt,
    required this.subtotal,
    required this.discount,
    required this.deliveryFee,
    required this.total,
    required this.items,
  });

  bool get isDelivery =>
      fulfillment.toLowerCase() == 'delivery' ||
          fulfillment.toLowerCase() == 'delevery';

  bool get isFinished {
    final s = status.trim().toLowerCase();
    return s == 'completed' || s == 'cancelled';
  }

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final itemList = rawItems is List
        ? rawItems
        : (rawItems is Map ? rawItems.values.toList() : const []);

    return OrderModel(
      orderId: int.tryParse('${json['order_id'] ?? json['id'] ?? 0}') ?? 0,
      orderCode: '${json['order_code'] ?? ''}',
      status: '${json['order_status'] ?? json['status'] ?? ''}',
      fulfillment:
      '${json['fulfillment_method'] ?? json['fulfilment_type'] ?? 'pickup'}',
      dropOffLocation: json['drop_off_location']?.toString(),
      paymentMethod: '${json['payment_method'] ?? 'Online'}',
      pin: '${json['four_digit_code'] ?? json['pin'] ?? '----'}',
      createdAt: '${json['created_at'] ?? ''}',
      subtotal: CurrencyFormatter.toDouble(json['subtotal']),
      discount: CurrencyFormatter.toDouble(
        json['discount_amount'] ?? json['discount_total'],
      ),
      deliveryFee: CurrencyFormatter.toDouble(json['delivery_fee']),
      total: CurrencyFormatter.toDouble(
        json['total_amount'] ?? json['total'],
      ),
      items: [
        for (final line in itemList)
          if (line is Map)
            OrderLine.fromJson(Map<String, dynamic>.from(line)),
      ],
    );
  }
}