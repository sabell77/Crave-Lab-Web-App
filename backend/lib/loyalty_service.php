<?php

declare(strict_types=1);

require_once __DIR__ . '/loyalty_rules.php';

class LoyaltyException extends RuntimeException
{
    public $errorCode;

    public function __construct(string $errorCode, string $message)
    {
        parent::__construct($message);
        $this->errorCode = $errorCode;
    }
}

function stamp_balance(PDO $pdo, int $userId): int
{
    $st = $pdo->prepare('SELECT COALESCE(SUM(stamps), 0) AS balance FROM stamp_ledger WHERE user_id = :u');
    $st->execute([':u' => $userId]);
    return (int) $st->fetchColumn();
}

function credit_balance_cents(PDO $pdo, int $userId): int
{
    $st = $pdo->prepare('SELECT COALESCE(SUM(amount), 0) FROM credit_ledger WHERE user_id = :u');
    $st->execute([':u' => $userId]);
    return money_to_cents($st->fetchColumn());
}

function sync_loyalty_account(PDO $pdo, int $userId): void
{
    $stamps = stamp_balance($pdo, $userId);
    $credit = cents_to_money(credit_balance_cents($pdo, $userId));
    $sync = $pdo->prepare(
        'INSERT INTO loyalty_accounts (user_id, stamps_balance, web_credit)
         VALUES (:u, :s, :c)
         ON DUPLICATE KEY UPDATE
           stamps_balance = VALUES(stamps_balance),
           web_credit = VALUES(web_credit)'
    );
    $sync->execute([':u' => $userId, ':s' => $stamps, ':c' => $credit]);
}

function is_duplicate_key(PDOException $e): bool
{
    return (string) $e->getCode() === '23000'
        && (($e->errorInfo[1] ?? null) === 1062 || strpos($e->getMessage(), '1062') !== false);
}

function award_loyalty(PDO $pdo, int $orderId): array
{
    $ownsTransaction = !$pdo->inTransaction();
    if ($ownsTransaction) {
        $pdo->beginTransaction();
    }

    try {
        $st = $pdo->prepare(
            'SELECT order_id, user_id, order_status, subtotal, discount_amount
             FROM orders
             WHERE order_id = :id
             FOR UPDATE'
        );
        $st->execute([':id' => $orderId]);
        $order = $st->fetch();
        if (!$order) {
            throw new LoyaltyException('order_not_found', 'Order not found.');
        }
        if (strtolower((string) $order['order_status']) !== 'completed') {
            throw new LoyaltyException('order_not_completed', 'Stamps are only added when an order is Completed.');
        }

        $result = ['stamps_awarded' => 0, 'referral_credit_cents' => 0, 'already_awarded' => false];

        // Walk-in orders have user_id = NULL and do not earn loyalty stamps.
        if ($order['user_id'] === null || (int) $order['user_id'] <= 0) {
            if ($ownsTransaction) {
                $pdo->commit();
            }
            return $result;
        }

        $userId = (int) $order['user_id'];

        $already = $pdo->prepare("SELECT 1 FROM stamp_ledger WHERE order_id = :o AND entry_type = 'earn' LIMIT 1");
        $already->execute([':o' => $orderId]);
        if ($already->fetchColumn() !== false) {
            $result['already_awarded'] = true;
            if ($ownsTransaction) {
                $pdo->commit();
            }
            return $result;
        }

        $paidCents = money_to_cents($order['subtotal']) - money_to_cents($order['discount_amount']);
        $stamps = stamps_for_amount_cents($paidCents);
        if ($stamps > 0) {
            $ins = $pdo->prepare(
                "INSERT INTO stamp_ledger (user_id, order_id, entry_type, stamps, note)
                 VALUES (:u, :o, 'earn', :s, 'Order Completed')"
            );
            $ins->execute([':u' => $userId, ':o' => $orderId, ':s' => $stamps]);
            $result['stamps_awarded'] = $stamps;
            sync_loyalty_account($pdo, $userId);
        }

        $others = $pdo->prepare(
            "SELECT COUNT(*) FROM orders
             WHERE user_id = :u AND LOWER(order_status) = 'completed' AND order_id <> :o"
        );
        $others->execute([':u' => $userId, ':o' => $orderId]);
        if ((int) $others->fetchColumn() === 0) {
            $ref = $pdo->prepare(
                "SELECT referral_id, referrer_id FROM referrals
                 WHERE referred_id = :u AND status = 'pending'
                 FOR UPDATE"
            );
            $ref->execute([':u' => $userId]);
            $referral = $ref->fetch();
            if ($referral && (int) $referral['referrer_id'] !== $userId) {
                $referrerId = (int) $referral['referrer_id'];
                $credit = $pdo->prepare(
                    "INSERT INTO credit_ledger (user_id, referral_id, order_id, entry_type, amount)
                     VALUES (:r, :ref, :o, 'referral_earn', :a)"
                );
                $credit->execute([
                    ':r'   => $referrerId,
                    ':ref' => (int) $referral['referral_id'],
                    ':o'   => $orderId,
                    ':a'   => cents_to_money(REFERRAL_CREDIT_CENTS),
                ]);
                $upd = $pdo->prepare(
                    "UPDATE referrals SET status = 'rewarded', rewarded_at = UTC_TIMESTAMP()
                     WHERE referral_id = :id"
                );
                $upd->execute([':id' => (int) $referral['referral_id']]);
                sync_loyalty_account($pdo, $referrerId);
                $result['referral_credit_cents'] = REFERRAL_CREDIT_CENTS;
            }
        }

        if ($ownsTransaction) {
            $pdo->commit();
        }
        return $result;
    } catch (PDOException $e) {
        if ($ownsTransaction && $pdo->inTransaction()) {
            $pdo->rollBack();
        }
        if (is_duplicate_key($e)) {
            return ['stamps_awarded' => 0, 'referral_credit_cents' => 0, 'already_awarded' => true];
        }
        throw $e;
    } catch (Throwable $e) {
        if ($ownsTransaction && $pdo->inTransaction()) {
            $pdo->rollBack();
        }
        throw $e;
    }
}

function reverse_loyalty(PDO $pdo, int $orderId): int
{
    $ownsTransaction = !$pdo->inTransaction();
    if ($ownsTransaction) {
        $pdo->beginTransaction();
    }

    try {
        $st = $pdo->prepare('SELECT user_id FROM orders WHERE order_id = :id FOR UPDATE');
        $st->execute([':id' => $orderId]);
        $userId = $st->fetchColumn();
        if ($userId === false) {
            throw new LoyaltyException('order_not_found', 'Order not found.');
        }

        if ($userId === null || (int) $userId <= 0) {
            if ($ownsTransaction) {
                $pdo->commit();
            }
            return 0;
        }

        $rows = $pdo->prepare('SELECT entry_type, stamps FROM stamp_ledger WHERE order_id = :o');
        $rows->execute([':o' => $orderId]);
        $earned = 0;
        $redeemed = 0;
        $alreadyReversed = false;
        foreach ($rows->fetchAll() as $row) {
            if ($row['entry_type'] === 'earn') {
                $earned += (int) $row['stamps'];
            } elseif ($row['entry_type'] === 'redeem') {
                $redeemed += abs((int) $row['stamps']);
            } elseif ($row['entry_type'] === 'reversal') {
                $alreadyReversed = true;
            }
        }

        $net = reversal_stamps($earned, $redeemed);
        if ($alreadyReversed || $net === 0) {
            if ($ownsTransaction) {
                $pdo->commit();
            }
            return 0;
        }

        $ins = $pdo->prepare(
            "INSERT INTO stamp_ledger (user_id, order_id, entry_type, stamps, note)
             VALUES (:u, :o, 'reversal', :s, 'Order cancelled or refunded')"
        );
        $ins->execute([':u' => (int) $userId, ':o' => $orderId, ':s' => $net]);
        sync_loyalty_account($pdo, (int) $userId);

        if ($ownsTransaction) {
            $pdo->commit();
        }
        return $net;
    } catch (Throwable $e) {
        if ($ownsTransaction && $pdo->inTransaction()) {
            $pdo->rollBack();
        }
        throw $e;
    }
}

function redeem_reward(PDO $pdo, int $userId, int $orderId, int $tier): array
{
    $tiers = reward_tiers();
    if (!isset($tiers[$tier])) {
        throw new LoyaltyException('invalid_tier', 'Choose a reward of 5, 10 or 15 stamps.');
    }

    $ownsTransaction = !$pdo->inTransaction();
    if ($ownsTransaction) {
        $pdo->beginTransaction();
    }

    try {
        $lock = $pdo->prepare('SELECT user_id FROM users WHERE user_id = :u FOR UPDATE');
        $lock->execute([':u' => $userId]);
        if ($lock->fetchColumn() === false) {
            throw new LoyaltyException('user_not_found', 'Member not found.');
        }

        $own = $pdo->prepare('SELECT 1 FROM orders WHERE order_id = :o AND user_id = :u');
        $own->execute([':o' => $orderId, ':u' => $userId]);
        if ($own->fetchColumn() === false) {
            throw new LoyaltyException('order_not_found', 'Order not found.');
        }

        $balance = stamp_balance($pdo, $userId);
        if ($balance < $tier) {
            throw new LoyaltyException('insufficient_stamps', 'Not enough stamps for this reward.');
        }

        $ins = $pdo->prepare(
            "INSERT INTO stamp_ledger (user_id, order_id, entry_type, stamps, reward_tier, note)
             VALUES (:u, :o, 'redeem', :s, :t, :n)"
        );
        $ins->execute([
            ':u' => $userId,
            ':o' => $orderId,
            ':s' => -$tier,
            ':t' => $tier,
            ':n' => $tiers[$tier]['label'],
        ]);
        sync_loyalty_account($pdo, $userId);

        if ($ownsTransaction) {
            $pdo->commit();
        }
        return ['balance_after' => $balance - $tier, 'tier' => $tier, 'label' => $tiers[$tier]['label']];
    } catch (PDOException $e) {
        if ($ownsTransaction && $pdo->inTransaction()) {
            $pdo->rollBack();
        }
        if (is_duplicate_key($e)) {
            throw new LoyaltyException('already_redeemed', 'A reward was already used on this order.');
        }
        throw $e;
    } catch (Throwable $e) {
        if ($ownsTransaction && $pdo->inTransaction()) {
            $pdo->rollBack();
        }
        throw $e;
    }
}