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
    return OrderLine(
      name: json['name']?.toString() ?? '',
      quantity: int.tryParse('${json['quantity']}') ?? 1,
      lineTotal: CurrencyFormatter.toDouble(json['line_total']),
      options: _describe(json),
    );
  }

  static String _describe(Map<String, dynamic> json) {
    final parts = <String>[
      if (json['sweetness'] != null) 'Sweetness ${json['sweetness']}',
      if (json['ice_level'] != null) '${json['ice_level']}',
    ];
    for (final entry in (json['addons'] as List? ?? const [])) {
      final addon = Map<String, dynamic>.from(entry as Map);
      if (addon.containsKey('component')) {
        // Combo component with its own choices.
        final detail = _describe(addon);
        parts.add(
          detail.isEmpty
              ? '${addon['component']}'
              : '${addon['component']} (${detail.replaceAll(' · ', ', ')})',
        );
      } else {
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

  bool get isDelivery => fulfillment == 'delivery';

  bool get isFinished => status == 'Completed' || status == 'Cancelled';

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    return OrderModel(
      orderId: int.parse('${json['order_id']}'),
      orderCode: '${json['order_code']}',
      status: '${json['order_status']}',
      fulfillment: '${json['fulfillment_method']}',
      dropOffLocation: json['drop_off_location'] as String?,
      paymentMethod: '${json['payment_method']}',
      pin: '${json['four_digit_code']}',
      createdAt: '${json['created_at']}',
      subtotal: CurrencyFormatter.toDouble(json['subtotal']),
      discount: CurrencyFormatter.toDouble(json['discount_amount']),
      deliveryFee: CurrencyFormatter.toDouble(json['delivery_fee']),
      total: CurrencyFormatter.toDouble(json['total_amount']),
      items: [
        for (final line in (json['items'] as List? ?? const []))
          OrderLine.fromJson(Map<String, dynamic>.from(line as Map)),
      ],
    );
  }
}
