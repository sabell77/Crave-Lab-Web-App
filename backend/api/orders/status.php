<?php

declare(strict_types=1);

require_once __DIR__ . '/../../config/cors.php';
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../lib/order_session.php';
require_once __DIR__ . '/../../lib/order_reader.php';

if ($_SERVER['REQUEST_METHOD'] !== 'GET') {
    order_error(405, 'Method not allowed. Use GET.');
}

$userId = require_order_customer(false);
session_write_close();

$order = null;
try {
    $order = fetch_order($pdo, (int) ($_GET['order_id'] ?? 0), $userId);
} catch (Throwable $e) {
    error_log('[CraveLab order status] ' . $e->getMessage());
    order_error(500, 'Could not load the order.');
}
if ($order === null) {
    order_error(404, 'Order not found.');
}
order_ok(['order' => $order]);