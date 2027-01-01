<?php

declare(strict_types=1);

require_once __DIR__ . '/../../lib/member_guard.php';

$method = require_method(['GET', 'POST', 'PUT', 'DELETE']);
$adminId = require_admin();
$body = $method === 'GET' ? [] : read_json_body();

function admin_members_normalize_phone(string $raw): string
{
    $compact = preg_replace('/[\s\-()]+/', '', trim($raw)) ?? '';
    if (strpos($compact, '+60') === 0) {
        $compact = '0' . substr($compact, 3);
    } elseif (strpos($compact, '601') === 0 && strlen($compact) >= 11) {
        $compact = '0' . substr($compact, 2);
    }
    return $compact;
}

function admin_members_load(PDO $pdo, int $userId): ?array
{
    $stmt = $pdo->prepare(
        "SELECT u.user_id,
                u.full_name,
                u.email,
                u.phone_number,
                u.role,
                u.default_delivery_location,
                u.referral_code,
                u.referred_by,
                u.pdpa_consent,
                u.failed_login_attempts,
                u.locked_until,
                u.created_at,
                COALESCE(la.stamp_balance, 0) AS stamp_balance,
                COALESCE(la.welcome_voucher_used, 0) AS welcome_voucher_used,
                COALESCE(la.web_credit, 0.00) AS web_credit,
                (SELECT COUNT(*) FROM orders o WHERE o.user_id = u.user_id) AS order_count
           FROM users u
           LEFT JOIN loyalty_accounts la ON la.user_id = u.user_id
          WHERE u.user_id = :uid
            AND u.role = 'customer'
          LIMIT 1"
    );
    $stmt->execute(['uid' => $userId]);
    $row = $stmt->fetch(PDO::FETCH_ASSOC);
    return $row ?: null;
}

function admin_members_valid_password(string $password): bool
{
    return strlen($password) >= 8
        && strlen($password) <= 72
        && preg_match('/[A-Za-z]/', $password) === 1
        && preg_match('/[0-9]/', $password) === 1;
}

function admin_members_phone_taken(PDO $pdo, string $normalizedPhone, ?int $excludeUserId = null): bool
{
    $phonePlus60 = '+60' . substr($normalizedPhone, 1);
    $phone60 = '60' . substr($normalizedPhone, 1);

    $sql = "SELECT user_id
              FROM users
             WHERE REPLACE(REPLACE(REPLACE(REPLACE(TRIM(phone_number), ' ', ''), '-', ''), '(', ''), ')', '')
                   IN (:p_local, :p_plus60, :p_60)";
    $params = [
        'p_local' => $normalizedPhone,
        'p_plus60' => $phonePlus60,
        'p_60' => $phone60,
    ];

    if ($excludeUserId !== null) {
        $sql .= ' AND user_id <> :exclude_id';
        $params['exclude_id'] = $excludeUserId;
    }

    $sql .= ' LIMIT 1';
    $stmt = $pdo->prepare($sql);
    $stmt->execute($params);
    return $stmt->fetchColumn() !== false;
}

$pdo = null;

try {
    $pdo = get_pdo();

    if ($method === 'GET') {
        $userIdParam = $_GET['user_id'] ?? null;
        if ($userIdParam !== null) {
            if (!is_numeric($userIdParam) || (int) $userIdParam <= 0) {
                fail(422, 'invalid_id', 'Valid user_id is required.');
            }
            $member = admin_members_load($pdo, (int) $userIdParam);
            if ($member === null) {
                fail(404, 'not_found', 'Member not found.');
            }
            ok(['member' => $member, 'admin_id' => $adminId]);
        }

        $stmt = $pdo->query(
            "SELECT u.user_id,
                    u.full_name,
                    u.email,
                    u.phone_number,
                    u.role,
                    u.default_delivery_location,
                    u.referral_code,
                    u.referred_by,
                    u.pdpa_consent,
                    u.failed_login_attempts,
                    u.locked_until,
                    u.created_at,
                    COALESCE(la.stamp_balance, 0) AS stamp_balance,
                    COALESCE(la.welcome_voucher_used, 0) AS welcome_voucher_used,
                    COALESCE(la.web_credit, 0.00) AS web_credit,
                    (SELECT COUNT(*) FROM orders o WHERE o.user_id = u.user_id) AS order_count
               FROM users u
               LEFT JOIN loyalty_accounts la ON la.user_id = u.user_id
              WHERE u.role = 'customer'
              ORDER BY u.user_id ASC"
        );
        $members = $stmt->fetchAll(PDO::FETCH_ASSOC);

        ok([
            'members' => $members,
            'count' => count($members),
            'admin_id' => $adminId,
        ]);
    }

    if ($method === 'POST') {
        $fullName = trim((string) ($body['full_name'] ?? ''));
        $email = strtolower(trim((string) ($body['email'] ?? '')));
        $phone = admin_members_normalize_phone((string) ($body['phone_number'] ?? ''));
        $password = $body['password'] ?? '';
        $locationRaw = trim((string) ($body['default_delivery_location'] ?? ''));
        $referralInput = strtoupper(trim((string) ($body['referred_by'] ?? ($body['referral_code'] ?? ''))));
        $pdpaConsent = filter_var($body['pdpa_consent'] ?? true, FILTER_VALIDATE_BOOLEAN, FILTER_NULL_ON_FAILURE);

        if (mb_strlen($fullName) < 3 || mb_strlen($fullName) > 100 || preg_match('/[<>\x00-\x1F]/u', $fullName)) {
            fail(422, 'validation_error', 'Full name must be 3 to 100 characters without angle brackets.');
        }
        if (!filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($email) > 120) {
            fail(422, 'validation_error', 'Please enter a valid email address.');
        }
        if (!preg_match('/^01[0-9]{8,9}$/', $phone)) {
            fail(422, 'validation_error', 'Please enter a valid Malaysian mobile number (e.g. 0123456789).');
        }
        if (!is_string($password) || !admin_members_valid_password($password)) {
            fail(422, 'validation_error', 'Password must be 8 to 72 characters and include a letter and a number.');
        }
        if (mb_strlen($locationRaw) > 150) {
            fail(422, 'validation_error', 'Default delivery location must be 150 characters or fewer.');
        }
        if ($pdpaConsent !== true) {
            fail(422, 'validation_error', 'PDPA consent must be accepted to create a member account.');
        }

        $emailCheck = $pdo->prepare('SELECT user_id FROM users WHERE LOWER(email) = :email LIMIT 1');
        $emailCheck->execute(['email' => $email]);
        if ($emailCheck->fetchColumn() !== false) {
            fail(409, 'email_taken', 'Email address is already registered.');
        }

        if (admin_members_phone_taken($pdo, $phone)) {
            fail(409, 'phone_taken', 'Mobile number is already registered.');
        }

        $referredBy = null;
        if ($referralInput !== '') {
            $refStmt = $pdo->prepare(
                "SELECT referral_code FROM users WHERE referral_code = :code AND role = 'customer' LIMIT 1"
            );
            $refStmt->execute(['code' => $referralInput]);
            $refRow = $refStmt->fetchColumn();
            if ($refRow === false) {
                fail(422, 'invalid_referral', 'Referral code does not match any customer account.');
            }
            $referredBy = (string) $refRow;
        }

        $passwordHash = password_hash($password, PASSWORD_DEFAULT);
        $personalReferralCode = 'CL' . strtoupper(bin2hex(random_bytes(6)));

        $pdo->beginTransaction();

        $insertUser = $pdo->prepare(
            "INSERT INTO users (
                full_name,
                email,
                phone_number,
                password_hash,
                role,
                default_delivery_location,
                referral_code,
                referred_by,
                pdpa_consent
             ) VALUES (
                :full_name,
                :email,
                :phone_number,
                :password_hash,
                'customer',
                :default_delivery_location,
                :referral_code,
                :referred_by,
                1
             )"
        );
        $insertUser->execute([
            'full_name' => $fullName,
            'email' => $email,
            'phone_number' => $phone,
            'password_hash' => $passwordHash,
            'default_delivery_location' => $locationRaw !== '' ? $locationRaw : null,
            'referral_code' => $personalReferralCode,
            'referred_by' => $referredBy,
        ]);

        $newUserId = (int) $pdo->lastInsertId();

        $insertLoyalty = $pdo->prepare(
            'INSERT INTO loyalty_accounts (user_id, stamp_balance, welcome_voucher_used, web_credit)
             VALUES (:uid, 0, 0, 0.00)'
        );
        $insertLoyalty->execute(['uid' => $newUserId]);

        $pdo->commit();

        ok([
            'user_id' => $newUserId,
            'created' => true,
            'member' => admin_members_load($pdo, $newUserId),
        ], 201);
    }

    if ($method === 'PUT') {
        $userIdRaw = $body['user_id'] ?? ($_GET['user_id'] ?? null);
        if ($userIdRaw === null || !is_numeric($userIdRaw) || (int) $userIdRaw <= 0) {
            fail(422, 'invalid_id', 'Valid user_id is required.');
        }
        $uid = (int) $userIdRaw;

        $existingStmt = $pdo->prepare('SELECT user_id, role FROM users WHERE user_id = :uid LIMIT 1');
        $existingStmt->execute(['uid' => $uid]);
        $existing = $existingStmt->fetch(PDO::FETCH_ASSOC);

        if (!$existing) {
            fail(404, 'not_found', 'Member not found.');
        }
        if (strtolower((string) $existing['role']) !== 'customer') {
            fail(403, 'forbidden', 'Only customer member profiles can be edited here.');
        }

        $fields = [];
        $params = ['uid' => $uid];

        if (array_key_exists('full_name', $body)) {
            $fullName = trim((string) $body['full_name']);
            if (mb_strlen($fullName) < 3 || mb_strlen($fullName) > 100 || preg_match('/[<>\x00-\x1F]/u', $fullName)) {
                fail(422, 'validation_error', 'Full name must be 3 to 100 characters without angle brackets.');
            }
            $fields[] = 'full_name = :full_name';
            $params['full_name'] = $fullName;
        }

        if (array_key_exists('email', $body)) {
            $email = strtolower(trim((string) $body['email']));
            if (!filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($email) > 120) {
                fail(422, 'validation_error', 'Please enter a valid email address.');
            }
            $emailCheck = $pdo->prepare('SELECT user_id FROM users WHERE LOWER(email) = :email AND user_id <> :uid LIMIT 1');
            $emailCheck->execute(['email' => $email, 'uid' => $uid]);
            if ($emailCheck->fetchColumn() !== false) {
                fail(409, 'email_taken', 'Email address is already used by another account.');
            }
            $fields[] = 'email = :email';
            $params['email'] = $email;
        }

        if (array_key_exists('phone_number', $body)) {
            $phone = admin_members_normalize_phone((string) $body['phone_number']);
            if (!preg_match('/^01[0-9]{8,9}$/', $phone)) {
                fail(422, 'validation_error', 'Please enter a valid Malaysian mobile number (e.g. 0123456789).');
            }
            if (admin_members_phone_taken($pdo, $phone, $uid)) {
                fail(409, 'phone_taken', 'Mobile number is already used by another account.');
            }
            $fields[] = 'phone_number = :phone_number';
            $params['phone_number'] = $phone;
        }

        if (array_key_exists('default_delivery_location', $body)) {
            $locRaw = $body['default_delivery_location'] !== null ? trim((string) $body['default_delivery_location']) : '';
            if (mb_strlen($locRaw) > 150) {
                fail(422, 'validation_error', 'Default delivery location must be 150 characters or fewer.');
            }
            $fields[] = 'default_delivery_location = :default_delivery_location';
            $params['default_delivery_location'] = $locRaw !== '' ? $locRaw : null;
        }

        if (array_key_exists('pdpa_consent', $body)) {
            $pdpa = filter_var($body['pdpa_consent'], FILTER_VALIDATE_BOOLEAN, FILTER_NULL_ON_FAILURE);
            if ($pdpa === null) {
                fail(422, 'validation_error', 'Invalid PDPA consent value.');
            }
            $fields[] = 'pdpa_consent = :pdpa_consent';
            $params['pdpa_consent'] = $pdpa ? 1 : 0;
        }

        if (array_key_exists('password', $body) && $body['password'] !== null && $body['password'] !== '') {
            $password = $body['password'];
            if (!is_string($password) || !admin_members_valid_password($password)) {
                fail(422, 'validation_error', 'New password must be 8 to 72 characters and include a letter and a number.');
            }
            $fields[] = 'password_hash = :password_hash';
            $params['password_hash'] = password_hash($password, PASSWORD_DEFAULT);
        }

        if (!empty($body['unlock_account']) && filter_var($body['unlock_account'], FILTER_VALIDATE_BOOLEAN)) {
            $fields[] = 'failed_login_attempts = 0';
            $fields[] = 'locked_until = NULL';
        }

        if (count($fields) === 0) {
            fail(400, 'nothing_to_update', 'No updatable fields provided.');
        }

        $sql = "UPDATE users SET " . implode(', ', $fields) . " WHERE user_id = :uid AND role = 'customer'";
        $stmt = $pdo->prepare($sql);
        $stmt->execute($params);

        ok([
            'user_id' => $uid,
            'updated' => true,
            'member' => admin_members_load($pdo, $uid),
        ]);
    }

    // DELETE
    $userIdRaw = $body['user_id'] ?? ($_GET['user_id'] ?? null);
    if ($userIdRaw === null || !is_numeric($userIdRaw) || (int) $userIdRaw <= 0) {
        fail(422, 'invalid_id', 'Valid user_id is required.');
    }
    $uid = (int) $userIdRaw;

    if ($uid === (int) $adminId) {
        fail(403, 'cannot_delete_self', 'You cannot delete your own account.');
    }

    $existingStmt = $pdo->prepare('SELECT user_id, role FROM users WHERE user_id = :uid LIMIT 1');
    $existingStmt->execute(['uid' => $uid]);
    $existing = $existingStmt->fetch(PDO::FETCH_ASSOC);

    if (!$existing) {
        fail(404, 'not_found', 'Member not found.');
    }
    if (strtolower((string) $existing['role']) !== 'customer') {
        fail(403, 'forbidden', 'Only customer member profiles can be deleted here.');
    }

    $orderStmt = $pdo->prepare('SELECT COUNT(*) FROM orders WHERE user_id = :uid1 OR runner_id = :uid2');
    $orderStmt->execute(['uid1' => $uid, 'uid2' => $uid]);
    $orderCount = (int) $orderStmt->fetchColumn();
    if ($orderCount > 0) {
        fail(
            409,
            'has_orders',
            'Cannot delete this member because they have ' . $orderCount . ' order(s) on record.'
        );
    }

    $pdo->beginTransaction();

    $delLoyalty = $pdo->prepare('DELETE FROM loyalty_accounts WHERE user_id = :uid');
    $delLoyalty->execute(['uid' => $uid]);

    $delUser = $pdo->prepare("DELETE FROM users WHERE user_id = :uid AND role = 'customer'");
    $delUser->execute(['uid' => $uid]);

    if ($delUser->rowCount() === 0) {
        $pdo->rollBack();
        fail(404, 'not_found', 'Member not found.');
    }

    $pdo->commit();

    ok(['user_id' => $uid, 'deleted' => true]);
} catch (PDOException $e) {
    if ($pdo instanceof PDO && $pdo->inTransaction()) {
        $pdo->rollBack();
    }
    $mysqlCode = (int) ($e->errorInfo[1] ?? 0);
    if ($mysqlCode === 1062) {
        fail(409, 'duplicate', 'Email, referral code, or mobile number conflicts with an existing account.');
    }
    if ($method === 'DELETE' && ((string) $e->getCode() === '23000' || $mysqlCode === 1451)) {
        fail(409, 'in_use', 'Cannot delete this member because their account is referenced by other records.');
    }
    fail_server_error($e);
} catch (Throwable $e) {
    if ($pdo instanceof PDO && $pdo->inTransaction()) {
        $pdo->rollBack();
    }
    fail_server_error($e);
}