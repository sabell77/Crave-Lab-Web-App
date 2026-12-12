import 'dart:math' as math;

import 'member_models.dart';

const int kStampStepRm = 10;

const List<int> kRewardMilestones = [5, 10, 15];

int stampsForAmount(double amountRm) {
  final sen = (amountRm * 100).round();
  if (sen <= 0) return 0;
  return sen ~/ (kStampStepRm * 100);
}

class RewardTier {
  const RewardTier({
    required this.stamps,
    required this.label,
    required this.maxValue,
    required this.reached,
  });

  final int stamps;
  final String label;
  final double maxValue;
  final bool reached;

  factory RewardTier.fromJson(Map<String, dynamic> json) {
    return RewardTier(
      stamps: (json['stamps'] as num?)?.toInt() ?? 0,
      label: (json['label'] ?? '').toString(),
      maxValue: parseMoney(json['max_value']),
      reached: json['reached'] == true,
    );
  }
}

class NextReward {
  const NextReward({
    required this.stamps,
    required this.stampsNeeded,
    required this.label,
  });

  final int stamps;
  final int stampsNeeded;
  final String label;

  factory NextReward.fromJson(Map<String, dynamic> json) {
    return NextReward(
      stamps: (json['stamps'] as num?)?.toInt() ?? 0,
      stampsNeeded: (json['stamps_needed'] as num?)?.toInt() ?? 0,
      label: (json['label'] ?? '').toString(),
    );
  }
}

class StampEntry {
  const StampEntry({
    required this.entryType,
    required this.stamps,
    this.orderCode,
    this.createdAt,
  });

  final String entryType;
  final int stamps;
  final String? orderCode;
  final DateTime? createdAt;

  factory StampEntry.fromJson(Map<String, dynamic> json) {
    return StampEntry(
      entryType: (json['entry_type'] ?? '').toString(),
      stamps: (json['stamps'] as num?)?.toInt() ?? 0,
      orderCode: json['order_code']?.toString(),
      createdAt: parseUtc(json['created_at']),
    );
  }

  String get title {
    switch (entryType) {
      case 'earn':
        return 'Stamps earned';
      case 'redeem':
        return 'Reward redeemed';
      case 'reversal':
        return 'Order cancelled or refunded';
      default:
        return 'Stamp activity';
    }
  }
}

class WelcomeVoucher {
  const WelcomeVoucher({
    required this.status,
    required this.percent,
    this.expiresAt,
  });

  final String status;
  final int percent;
  final DateTime? expiresAt;

  factory WelcomeVoucher.fromJson(Map<String, dynamic> json) {
    return WelcomeVoucher(
      status: (json['status'] ?? '').toString(),
      percent: (json['percent'] as num?)?.toInt() ?? 20,
      expiresAt: parseUtc(json['expires_at']),
    );
  }

  bool get isAvailable => status == 'available';

  String get statusLabel {
    switch (status) {
      case 'available':
        return 'Available';
      case 'used':
        return 'Used';
      case 'expired':
        return 'Expired';
      default:
        return status;
    }
  }
}

class ReferralInfo {
  const ReferralInfo({
    required this.code,
    required this.invited,
    required this.rewarded,
    required this.creditEarned,
    required this.creditPerReferral,
  });

  final String? code;
  final int invited;
  final int rewarded;
  final double creditEarned;
  final double creditPerReferral;

  factory ReferralInfo.fromJson(Map<String, dynamic> json) {
    return ReferralInfo(
      code: json['code']?.toString(),
      invited: (json['invited'] as num?)?.toInt() ?? 0,
      rewarded: (json['rewarded'] as num?)?.toInt() ?? 0,
      creditEarned: parseMoney(json['credit_earned']),
      creditPerReferral: parseMoney(json['credit_per_referral'] ?? '3.00'),
    );
  }
}

class LoyaltySummary {
  const LoyaltySummary({
    required this.balance,
    required this.perRm,
    required this.tiers,
    required this.nextReward,
    required this.history,
    required this.voucher,
    required this.creditBalance,
    required this.referral,
  });

  final int balance;
  final int perRm;
  final List<RewardTier> tiers;
  final NextReward? nextReward;
  final List<StampEntry> history;
  final WelcomeVoucher? voucher;
  final double creditBalance;
  final ReferralInfo referral;

  factory LoyaltySummary.fromJson(Map<String, dynamic> json) {
    final stamps =
        (json['stamps'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    final tiersRaw = stamps['tiers'];
    final historyRaw = stamps['history'];
    final nextRaw = stamps['next_reward'];
    final voucherRaw = stamps['welcome_voucher'];
    final creditRaw = json['credit'];
    final referralRaw = json['referral'];

    return LoyaltySummary(
      balance: (stamps['balance'] as num?)?.toInt() ?? 0,
      perRm: (stamps['per_rm'] as num?)?.toInt() ?? kStampStepRm,
      tiers: tiersRaw is List
          ? tiersRaw
                .whereType<Map<String, dynamic>>()
                .map(RewardTier.fromJson)
                .toList()
          : const <RewardTier>[],
      nextReward: nextRaw is Map<String, dynamic>
          ? NextReward.fromJson(nextRaw)
          : null,
      history: historyRaw is List
          ? historyRaw
                .whereType<Map<String, dynamic>>()
                .map(StampEntry.fromJson)
                .toList()
          : const <StampEntry>[],
      voucher: voucherRaw is Map<String, dynamic>
          ? WelcomeVoucher.fromJson(voucherRaw)
          : null,
      creditBalance: creditRaw is Map<String, dynamic>
          ? parseMoney(creditRaw['balance'])
          : 0,
      referral: ReferralInfo.fromJson(
        referralRaw is Map<String, dynamic>
            ? referralRaw
            : const <String, dynamic>{},
      ),
    );
  }

  double get progress =>
      math.min(1.0, balance / kRewardMilestones.last.toDouble());
}
