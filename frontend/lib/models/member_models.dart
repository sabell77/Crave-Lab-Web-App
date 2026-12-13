double parseMoney(dynamic value) {
  if (value == null) return 0;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? 0;
}

DateTime? parseUtc(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString())?.toUtc();
}

DateTime toMyt(DateTime utc) => utc.toUtc().add(const Duration(hours: 8));

String formatRm(double value) => 'RM ${value.toStringAsFixed(2)}';

const List<String> _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String formatMyDate(DateTime utc) {
  final d = toMyt(utc);
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}

String formatMytDateTime(DateTime utc) {
  final d = toMyt(utc);
  final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  final suffix = d.hour < 12 ? 'AM' : 'PM';
  return '${formatMyDate(utc)}, $hour12:$minute $suffix';
}

final RegExp _nameChars = RegExp(
  r"^\p{L}[\p{L}\p{M}\s.'\u2019-]*$",
  unicode: true,
);

final RegExp _myMobile = RegExp(r'^(?:\+?60|0)1[0-9]{8,9}$');

String? normalizeMyPhone(String input) {
  final digits = input.trim().replaceAll(RegExp(r'[\s\-()]'), '');
  if (!_myMobile.hasMatch(digits)) return null;
  if (digits.startsWith('+60')) return digits;
  if (digits.startsWith('60')) return '+$digits';
  return '+60${digits.substring(1)}';
}

String? validateName(String? value) {
  final name = (value ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
  if (name.isEmpty) return 'Please enter your name.';
  if (name.length < 2 || name.length > 80) {
    return 'Name must be 2 to 80 characters.';
  }
  if (!_nameChars.hasMatch(name)) {
    return "Name can only contain letters, spaces and . ' -";
  }
  return null;
}

String? validateMyPhone(String? value) {
  final text = (value ?? '').trim();
  if (text.isEmpty) return 'Please enter your mobile number.';
  if (normalizeMyPhone(text) == null) {
    return 'Enter a valid Malaysian mobile number, e.g. 012-345 6789.';
  }
  return null;
}

String? validateLocation(String? value) {
  final text = (value ?? '').trim();
  if (text.length > 100) return 'Location must be 100 characters or fewer.';
  return null;
}

class MemberProfile {
  const MemberProfile({
    required this.userId,
    required this.name,
    required this.email,
    this.phone,
    this.defaultLocation,
    this.referralCode,
    this.memberSince,
  });

  final int userId;
  final String name;
  final String email;
  final String? phone;
  final String? defaultLocation;
  final String? referralCode;
  final DateTime? memberSince;

  factory MemberProfile.fromJson(Map<String, dynamic> json) {
    return MemberProfile(
      userId: (json['user_id'] as num?)?.toInt() ?? 0,
      name: (json['name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      phone: json['phone']?.toString(),
      defaultLocation: json['default_location']?.toString(),
      referralCode: json['referral_code']?.toString(),
      memberSince: parseUtc(json['member_since']),
    );
  }

  String get initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) +
        parts.last.substring(0, 1).toUpperCase());
  }

  MemberProfile copyWith({
    String? name,
    String? phone,
    String? defaultLocation,
  }) {
    return MemberProfile(
      userId: userId,
      name: name ?? this.name,
      email: email,
      phone: phone ?? this.phone,
      defaultLocation: defaultLocation ?? this.defaultLocation,
      referralCode: referralCode,
      memberSince: memberSince,
    );
  }
}

class OrderItem {
  const OrderItem({
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
    this.options = '',
  });

  final String name;
  final int quantity;
  final double unitPrice;
  final double lineTotal;
  final String options;

  factory OrderItem.fromJson(Map<String, dynamic> json) {
    return OrderItem(
      name: (json['name'] ?? '').toString(),
      quantity: (json['quantity'] as num?)?.toInt() ?? 1,
      unitPrice: parseMoney(json['unit_price']),
      lineTotal: parseMoney(json['line_total']),
      options: (json['options'] ?? '').toString(),
    );
  }
}

class OrderSummary {
  const OrderSummary({
    required this.orderId,
    required this.orderCode,
    required this.status,
    required this.fulfilmentType,
    required this.subtotal,
    required this.discountTotal,
    required this.deliveryFee,
    required this.total,
    required this.stampsEarned,
    required this.createdAt,
    required this.items,
  });

  final int orderId;
  final String orderCode;
  final String status;
  final String fulfilmentType;
  final double subtotal;
  final double discountTotal;
  final double deliveryFee;
  final double total;
  final int stampsEarned;
  final DateTime? createdAt;
  final List<OrderItem> items;

  factory OrderSummary.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    return OrderSummary(
      orderId: (json['order_id'] as num?)?.toInt() ?? 0,
      orderCode: (json['order_code'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      fulfilmentType: (json['fulfilment_type'] ?? '').toString(),
      subtotal: parseMoney(json['subtotal']),
      discountTotal: parseMoney(json['discount_total']),
      deliveryFee: parseMoney(json['delivery_fee']),
      total: parseMoney(json['total']),
      stampsEarned: (json['stamps_earned'] as num?)?.toInt() ?? 0,
      createdAt: parseUtc(json['created_at']),
      items: rawItems is List
          ? rawItems
                .whereType<Map<String, dynamic>>()
                .map(OrderItem.fromJson)
                .toList()
          : const <OrderItem>[],
    );
  }

  bool get isCompleted => status.toLowerCase() == 'completed';
  bool get isCancelled => status.toLowerCase() == 'cancelled';

  String get statusLabel {
    final s = status.trim();
    if (s.isEmpty) return 'Unknown';
    return s.substring(0, 1).toUpperCase() + s.substring(1).toLowerCase();
  }

  String get fulfilmentLabel => fulfilmentType.toLowerCase() == 'delevery'
      ? 'Campus delivery'
      : 'Store pickup';
}

class OrdersPagination {
  const OrdersPagination({
    required this.page,
    required this.perPage,
    required this.total,
    required this.totalPages,
  });

  final int page;
  final int perPage;
  final int total;
  final int totalPages;

  factory OrdersPagination.fromJson(Map<String, dynamic> json) {
    return OrdersPagination(
      page: (json['page'] as num?)?.toInt() ?? 1,
      perPage: (json['per_page'] as num?)?.toInt() ?? 10,
      total: (json['total'] as num?)?.toInt() ?? 0,
      totalPages: (json['total_pages'] as num?)?.toInt() ?? 1,
    );
  }

  bool get hasMore => page < totalPages;
}

class OrdersPage {
  const OrdersPage({required this.orders, required this.pagination});

  final List<OrderSummary> orders;
  final OrdersPagination pagination;

  factory OrdersPage.fromJson(Map<String, dynamic> json) {
    final raw = json['orders'];
    return OrdersPage(
      orders: raw is List
          ? raw
                .whereType<Map<String, dynamic>>()
                .map(OrderSummary.fromJson)
                .toList()
          : const <OrderSummary>[],
      pagination: OrdersPagination.fromJson(
        (json['pagination'] as Map<String, dynamic>?) ??
            const <String, dynamic>{},
      ),
    );
  }
}
