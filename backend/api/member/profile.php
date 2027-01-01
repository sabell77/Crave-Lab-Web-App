<?php

declare(strict_types=1);

require_once __DIR__ . '/../../lib/http_helpers.php';
require_once __DIR__ . '/../../lib/member_guard.php';
require_once __DIR__ . '/../../lib/profile_rules.php';

function load_profile(PDO $pdo, int $userId): ?array
{
    $st = $pdo->prepare(
        'SELECT user_id, full_name, email, phone_number, default_delivery_location, referral_code, created_at
           FROM users WHERE user_id = :uid LIMIT 1'
    );
    $st->execute([':uid' => $userId]);
    $row = $st->fetch();
    if (!$row) {
        return null;
    }
    return [
        'user_id'          => (int) $row['user_id'],
        'name'             => (string) $row['full_name'],
        'email'            => (string) $row['email'],
        'phone'            => $row['phone_number'] !== null ? (string) $row['phone_number'] : null,
        'default_location' => $row['default_delivery_location'] !== null ? (string) $row['default_delivery_location'] : null,
        'referral_code'    => $row['referral_code'] !== null ? (string) $row['referral_code'] : null,
        'member_since'     => utc_iso($row['created_at']),
    ];
}

try {
    $method = require_method(['GET', 'PUT', 'POST']);
    $userId = require_member();
    $pdo = get_pdo();

    if ($method === 'GET') {
        $profile = load_profile($pdo, $userId);
        if ($profile === null) {
            fail(404, 'user_not_found', 'Your account could not be found.');
        }
        ok(['profile' => $profile]);
    }

    $result = validate_profile_input(read_json_body());
    if (count($result['errors']) > 0) {
        fail(422, 'validation_failed', 'Please fix the highlighted fields.', $result['errors']);
    }
    $clean = $result['clean'];

    $dup = $pdo->prepare('SELECT user_id FROM users WHERE phone_number = :p AND user_id <> :uid LIMIT 1');
    $dup->execute([':p' => $clean['phone'], ':uid' => $userId]);
    if ($dup->fetchColumn() !== false) {
        fail(409, 'phone_taken', 'That mobile number is already used by another account.', ['phone' => 'That mobile number is already used by another account.']);
    }

    $upd = $pdo->prepare('UPDATE users SET full_name = :n, phone_number = :p, default_delivery_location = :default_location WHERE user_id = :uid');
    $upd->execute([
        ':n'   => $clean['name'],
        ':p'   => $clean['phone'],
        ':1'   => $clean['default_location'],
        ':uid' => $userId,
    ]);

    $profile = load_profile($pdo, $userId);
    if ($profile === null) {
        fail(404, 'user_not_found', 'Your account could not be found.');
    }
    ok(['profile' => $profile]);
} catch (Throwable $e) {
    fail_server_error($e);
}
