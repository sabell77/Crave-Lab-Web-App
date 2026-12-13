<?php

declare(strict_types=1);

require_once __DIR__ . '/../../lib/member_guard.php';

$method = require_method(['GET']);
$adminId = require_admin();

try {
    $pdo = get_pdo();

    $stmt = $pdo->query(
        'SELECT * FROM users WHERE role = \'customer\' ORDER BY 1 ASC'
    );

    $members = $stmt->fetchAll(PDO::FETCH_ASSOC);

    ok([
        'members' => $members,
        'count' => count($members),
        'admin_id' => $adminId,
    ]);
} catch (Throwable $e) {
    fail(500, 'SERVER_ERROR', $e->getMessage());
}