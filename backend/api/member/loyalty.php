<?php

declare(strict_types=1);

require_once __DIR__ . '/../../lib/http_helpers.php';
require_once __DIR__ . '/../../lib/member_guard.php';
require_once __DIR__ . '/../../lib/loyalty_rules.php';
require_once __DIR__ . '/../../lib/loyalty_service.php';

try {
    require_method(['GET']);
    $userId = require_member();
    $pdo = get_pdo();

    $balance = stamp_balance($pdo, $userId);
    $tiers = [];
    foreach (reward_tiers() as $tier) {
        $tiers[] = [
            'stamps'    => $tier['stamps'],
            'label'     => $tier['label'],
            'max_value' => cents_to_money($tier['max_value_cents']),
            'reached'   => $balance >= $tier['stamps'],
        ];
    }

    $historySt = $pdo->prepare(
        "SELECT s.entry_type, s.stamps, s.created_at, o.order_code
          FROM stamp_ledger s
          LEFT JOIN orders o ON o.order_id = s.order_id
        WHERE s.user_id = :uid
        ORDER BY s.created_at DESC, s.entry_id DESC
        LIMIT 20"
    );
    $historySt->execute([':uid' => $userId]);
    $history = [];
    foreach ($historySt->fetchAll() as $row) {
        $history[] = [
            'entry_type' => (string) $row['entry_type'],
            'stamps'     => (int) $row['stamps'],
            'order_code' => $row['order_code'] !== null ? (string) $row['order_code'] : null,
            'created_at' => utc_iso($row['created_at']),
        ];
    }

    $vSt = $pdo->prepare(
        "SELECT status, discount_percent, expires_at FROM vouchers
          WHERE user_id = :uid AND voucher_type = 'welcome' LIMIT 1"
    );
    $vSt->execute([':uid' => $userId]);
    $v = $vSt->fetch();
    $voucher = null;
    if ($v) {
        $status = (string) $v['status'];
        if ($status === 'available' && $v['expires_at'] !== null && strtotime($v['expires_at'] . ' UTC') < time()) {
            $status = 'expired';
        }
        $voucher = [
            'status'     => $status,
            'percent'    => (int) $v['discount_percent'],
            'expires_at' => utc_iso($v['expires_at']),
        ];
    }

    $codeSt = $pdo->prepare('SELECT referral_code FROM users WHERE user_id = :uid LIMIT 1');
    $codeSt->execute([':uid' => $userId]);
    $code = $codeSt->fetchColumn();

    $statSt = $pdo->prepare(
        "SELECT COUNT(*) AS invited,
                COALESCE(SUM(status = 'rewarded'), 0) AS rewarded
          FROM referrals WHERE referrer_id = :uid"
    );
    $statSt->execute([':uid' => $userId]);
    $stats = $statSt->fetch();

    $earnSt = $pdo->prepare(
        "SELECT COALESCE(SUM(amount), 0) FROM credit_ledger
          WHERE user_id = :uid AND entry_type = 'referral_earn'"
    );
    $earnSt->execute([':uid' => $userId]);
    $earned = money_to_cents($earnSt->fetchColumn());

    ok([
        'stamps' => [
            'balance'     => $balance,
            'per_rm'      => STAMP_STEP_CENTS / 100,
            'tiers'       => $tiers,
            'next_reward' => next_reward($balance),
            'history'     => $history,
        ],
        'welcome_voucher' => $voucher,
        'credit'          => ['balance' => cents_to_money(credit_balance_cents($pdo, $userId))],
        'referral'        => [
            'code'                => $code !== false && $code !== null ? (string) $code : null,
            'invited'             => (int) ($stats['invited'] ?? 0),
            'rewarded'            => (int) ($stats['rewarded'] ?? 0),
            'credit_earned'       => cents_to_money($earned),
            'credit_per_referral' => cents_to_money(REFERRAL_CREDIT_CENTS),
        ],
    ]);
} catch (Throwable $e) {
    fail_server_error($e);
}
