<?php
require_once __DIR__ . '/../config/cors.php';
require_once __DIR__ . '/../config/database.php';

try {
    $checkStmt = $pdo->prepare("SELECT user_id FROM users WHERE password_hash = 'INIT_HASH' LIMIT 1");
    $checkStmt->execute();
    if ($checkStmt->fetch()) {
        $staffHash  = password_hash('Admin@12', PASSWORD_DEFAULT);
        $memberHash = password_hash('Member@1', PASSWORD_DEFAULT);

        $pdo->prepare("UPDATE users SET password_hash = ? WHERE role IN ('admin', 'crew', 'runner') AND password_hash = 'INIT_HASH'")
            ->execute([$staffHash]);
        $pdo->prepare("UPDATE users SET password_hash = ? WHERE role = 'customer' AND password_hash = 'INIT_HASH'")
            ->execute([$memberHash]);
    }

    $countStmt = $pdo->query("SELECT COUNT(*) AS total_items FROM menu_items");
    $row = $countStmt->fetch();

    echo json_encode([
        'status'       => 'ok',
        'service'      => 'CraveLab API',
        'db_connected' => true,
        'menu_count'   => (int)$row['total_items'],
        'timestamp'    => date('Y-m-d H:i:s')
    ]);
} catch (Throwable $e) {
    http_response_code(500);
    echo json_encode([
        'status'  => 'error',
        'message' => 'Health check failed: ' . $e->getMessage()
    ]);
}
