<?php
require_once __DIR__ . '/middleware/cors.php';
require_once __DIR__ . '/config/database.php';

try {
    $db = Database::getConnection();
    echo json_encode([
        'status'    => 'ok',
        'service'   => 'CraveLab PHP REST API',
        'timezone'  => date_default_timezone_get(),
        'timestamp' => date('Y-m-d H:i:s')
    ]);
} catch (Throwable $e) {
    http_response_code(500);
    echo json_encode([
        'status' => 'error',
        'message' => 'Database connection failed: ' . $e->getMessage()
    ]);
}
