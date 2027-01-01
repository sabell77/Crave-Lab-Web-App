<?php

declare(strict_types=1);

require_once __DIR__ . '/../../config/cors.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');

if ($_SERVER['REQUEST_METHOD'] !== 'GET') {
    http_response_code(405);
    echo json_encode(['status' => 'error', 'message' => 'Method not allowed.']);
    exit;
}

if (session_status() === PHP_SESSION_NONE) {
    session_set_cookie_params([
        'lifetime' => 0,
        'path' => '/',
        'secure' => !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off',
        'httponly' => true,
        'samesite' => 'Lax',
    ]);
    session_start();
}

$sessionUserId = $_SESSION['user_id'] ?? null;
$role = strtolower(trim((string) ($_SESSION['role'] ?? '')));
session_write_close();

if ($sessionUserId === null || !is_numeric($sessionUserId) || (int) $sessionUserId <= 0) {
    http_response_code(401);
    echo json_encode([
        'status' => 'error',
        'code' => 'not_logged_in',
        'message' => 'Please sign in to view this receipt.',
    ]);
    exit;
}

$userId = (int) $sessionUserId;
$orderRef = ltrim(trim((string) ($_GET['order_code'] ?? $_GET['order_id'] ?? '')), '#');

if ($orderRef === '') {
    http_response_code(400);
    echo json_encode([
        'status' => 'error',
        'message' => 'Missing order_code or order_id.',
    ]);
    exit;
}

try {
    $dbFile = __DIR__ . '/../../config/database.php';
    if (!is_file($dbFile)) {
        throw new RuntimeException('config/database.php not found.');
    }

    $dbReturn = require_once $dbFile;

    if (function_exists('get_pdo')) {
        $pdo = get_pdo();
    } elseif (class_exists('Database') && method_exists('Database', 'getConnection')) {
        $pdo = Database::getConnection();
    } elseif ($dbReturn instanceof PDO) {
        $pdo = $dbReturn;
    } elseif (function_exists('db')) {
        $pdo = db();
    } elseif (isset($pdo) && $pdo instanceof PDO) {
        // provided by database.php
    } else {
        throw new RuntimeException('No PDO connection helper found in config/database.php.');
    }

    $pdo->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
    $pdo->setAttribute(PDO::ATTR_DEFAULT_FETCH_MODE, PDO::FETCH_ASSOC);

    // ADJUST: Verify column names against SHOW COLUMNS FROM orders;
    $orderStmt = $pdo->prepare("
        SELECT o.order_id,
               o.order_code,
               o.user_id,
               o.runner_id,
               o.order_status,
               o.fulfillment_method,
               o.payment_method,
               o.payment_status,
               o.subtotal_amount,
               o.discount_amount,
               o.delivery_fee,
               o.total_amount,
               o.created_at,
               u.full_name    AS customer_name,
               u.email        AS customer_email,
               u.phone_number AS customer_phone
          FROM orders o
          LEFT JOIN users u ON u.user_id = o.user_id
         WHERE o.order_code = :ref OR CAST(o.order_id AS CHAR) = :id
         LIMIT 1
    ");
    $orderStmt->execute([':ref' => $orderRef, ':id' => $orderRef]);
    $order = $orderStmt->fetch(PDO::FETCH_ASSOC);

    if (!$order) {
        http_response_code(404);
        echo json_encode(['status' => 'error', 'message' => "Order #$orderRef not found."]);
        exit;
    }

    $orderOwnerId = $order['user_id'] !== null ? (int) $order['user_id'] : null;
    $orderRunnerId = $order['runner_id'] !== null ? (int) $order['runner_id'] : null;

    $isStaff = in_array($role, ['admin', 'crew'], true);
    $isOwner = $orderOwnerId !== null && $orderOwnerId === $userId;
    $isAssignedRunner = $role === 'runner' && $orderRunnerId !== null && $orderRunnerId === $userId;

    if (!$isStaff && !$isOwner && !$isAssignedRunner) {
        http_response_code(403);
        echo json_encode(['status' => 'error', 'message' => 'You are not allowed to view this receipt.']);
        exit;
    }

    $orderId = (int) $order['order_id'];

    // ADJUST: Verify table & column names against SHOW COLUMNS FROM order_items;
    $itemsStmt = $pdo->prepare("
        SELECT order_item_id,
               item_name,
               quantity,
               unit_price
          FROM order_items
         WHERE order_id = :order_id
         ORDER BY order_item_id ASC
    ");
    $itemsStmt->execute([':order_id' => $orderId]);
    $rawItems = $itemsStmt->fetchAll(PDO::FETCH_ASSOC);

    $items = [];
    foreach ($rawItems as $row) {
        $qty = (int) ($row['quantity'] ?? 1);
        $unitPrice = (float) ($row['unit_price'] ?? 0);
        $items[] = [
            'item_name' => (string) ($row['item_name'] ?? 'Item'),
            'quantity' => $qty,
            'unit_price' => $unitPrice,
            'line_total' => round($qty * $unitPrice, 2),
        ];
    }

    echo json_encode([
        'status' => 'ok',
        'receipt' => [
            'order_id' => $orderId,
            'order_code' => (string) ($order['order_code'] ?? $orderId),
            'order_status' => (string) ($order['order_status'] ?? 'Unknown'),
            'fulfillment_method' => (string) ($order['fulfillment_method'] ?? '—'),
            'payment_method' => (string) ($order['payment_method'] ?? 'Unspecified'),
            'payment_status' => (string) ($order['payment_status'] ?? 'Unknown'),
            'subtotal_amount' => (float) ($order['subtotal_amount'] ?? 0),
            'discount_amount' => (float) ($order['discount_amount'] ?? 0),
            'delivery_fee' => (float) ($order['delivery_fee'] ?? 0),
            'total_amount' => (float) ($order['total_amount'] ?? 0),
            'created_at' => (string) ($order['created_at'] ?? ''),
            'customer_name' => (string) ($order['customer_name'] ?? 'Walk-In / Guest'),
            'customer_email' => (string) ($order['customer_email'] ?? ''),
            'customer_phone' => (string) ($order['customer_phone'] ?? ''),
            'items' => $items,
        ],
    ], JSON_UNESCAPED_UNICODE);
} catch (Throwable $e) {
    error_log('[CraveLab receipt] ' . $e->getMessage());
    http_response_code(500);
    echo json_encode([
        'status' => 'error',
        'message' => 'Failed to load receipt.',
    ]);
}