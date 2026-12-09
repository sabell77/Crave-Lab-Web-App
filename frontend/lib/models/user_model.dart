class UserModel {
  final int userId;
  final String fullName;
  final String email;
  final String phoneNumber;
  final String role;
  final String? referralCode;
  final String? defaultDeliveryLocation;

  const UserModel({
    required this.userId,
    required this.fullName,
    required this.email,
    required this.phoneNumber,
    required this.role,
    this.referralCode,
    this.defaultDeliveryLocation,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      userId: int.parse(json['user_id'].toString()),
      fullName: json['full_name'] as String,
      email: json['email'] as String,
      phoneNumber: json['phone_number'] as String,
      role: (json['role'] as String).toLowerCase(),
      referralCode: json['referral_code'] as String?,
      defaultDeliveryLocation: json['default_delivery_location'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      'full_name': fullName,
      'email': email,
      'phone_number': phoneNumber,
      'role': role,
      'referral_code': referralCode,
      'default_delivery_location': defaultDeliveryLocation,
    };
  }

  bool get isCustomer => role == 'customer';
  bool get isAdmin => role == 'admin';
  bool get isCrew => role == 'crew';
  bool get isRunner => role == 'runner';
}
