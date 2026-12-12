<?php

declare(strict_types=1);

require_once __DIR__ . '/../lib/member_guard.php';

try {
    $remote = $_SERVER['REMOTE_ADDR'] ?? '';
    if (!in_array($remote, ['127.0.0.1', '::1'], true)) {
        fail(403, 'forbidden', 'This helper only works on localhost.');
    }

    $email = (string) ($_GET['email'] ?? '106646@siswa.unimas.my');
    $st = get_pdo()->prepare('SELECT user_id FROM users WHERE email = :e LIMIT 1');
    $st->execute([':e' => $email]);
    $userId = $st->fetchColumn();
    if ($userId === false) {
        fail(404, 'user_not_found', 'No user with that email. Did you import seed.sql?');
    }

    start_session_once();
    $_SESSION['user_id'] = (int) $userId;
    $_SESSION['role'] = 'customer';

    ok(['message' => 'Logged in for testing.', 'user_id' => (int) $userId]);
} catch (Throwable $e) {
    fail_server_error($e);
}
