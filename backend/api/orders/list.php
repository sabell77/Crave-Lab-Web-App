<?php

declare(strict_types=1);

require_once __DIR__ . '/../../config/cors.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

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

$userId = $_SESSION['user_id'] ?? null;
$role = strtolower((string) ($_SESSION['role'] ?? ''));
session_write_close();

if ($userId === null || !is_numeric($userId) || (int) $userId <= 0) {
    http_response_code(401);
    echo json_encode([
        'status' => 'error',
        'code' => 'not_logged_in',
        'message' => 'Session expired or not logged in. Please sign in as Crew again.',
    ]);
    exit;
}

if (!in_array($role, ['crew', 'admin', 'runner'], true)) {
    http_response_code(403);
    echo json_encode([
        'status' => 'error',
        'code' => 'forbidden',
        'message' => 'Signed in as "' . ($role ?: 'unknown') . '", not Crew. Keep Crew and Customer in separate browser windows.',
    ]);
    exit;
}

try {
    $dbFile = __DIR__ . '/../../config/database.php';
    if (!is_file($dbFile)) {
        throw new RuntimeException('config/database.php not found.');
    }

    $dbReturn = require_once $dbFile;

    if (class_exists('Database') && method_exists('Database', 'getConnection')) {
        $pdo = Database::getConnection();
    } elseif ($dbReturn instanceof PDO) {
        $pdo = $dbReturn;
    } elseif (function_exists('get_pdo')) {
        $pdo = get_pdo();
    } elseif (function_exists('db')) {
        $pdo = db();
    } elseif (isset($pdo) && $pdo instanceof PDO) {
        // already set by database.php
    } elseif (isset($conn) && $conn instanceof PDO) {
        $pdo = $conn;
    } elseif (isset($GLOBALS['pdo']) && $GLOBALS['pdo'] instanceof PDO) {
        $pdo = $GLOBALS['pdo'];
    } else {
        throw new RuntimeException('No PDO connection helper found in config/database.php.');
    }

    $pdo->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
    $pdo->setAttribute(PDO::ATTR_DEFAULT_FETCH_MODE, PDO::FETCH_ASSOC);

    $stmt = $pdo->query("
        SELECT o.*, u.full_name AS customer_full_name, u.phone_number AS customer_phone, r.full_name AS runner_full_name
        FROM orders o
        LEFT JOIN users u ON o.user_id = u.user_id
        LEFT JOIN users r ON o.runner_id = r.user_id
        WHERE LOWER(o.payment_status) = 'paid'
          AND (
              LOWER(o.order_status) NOT IN ('completed', 'cancelled')
              OR (LOWER(o.order_status) = 'completed' AND DATE(o.created_at) = CURDATE())
          )
        ORDER BY o.created_at ASC
    ");
    $rows = $stmt->fetchAll(PDO::FETCH_ASSOC);

    $groupedItems = [];
    if ($rows) {
        $ids = array_map(static fn(array $r): int => (int) $r['order_id'], $rows);
        $placeholders = implode(',', array_fill(0, count($ids), '?'));
        $itemStmt = $pdo->prepare("
            SELECT order_id, item_name_snapshot, sweetness, ice_level, addons_json, quantity, line_total
            FROM order_items
            WHERE order_id IN ($placeholders)
            ORDER BY order_item_id ASC
        ");
        $itemStmt->execute($ids);

        foreach ($itemStmt->fetchAll(PDO::FETCH_ASSOC) as $line) {
            $oid = (int) $line['order_id'];
            $details = [];

            if (!empty($line['sweetness'])) {
                $details[] = 'Sweetness ' . $line['sweetness'];
            }
            if (!empty($line['ice_level'])) {
                $details[] = (string) $line['ice_level'];
            }
            if (!empty($line['addons_json'])) {
                $addons = json_decode((string) $line['addons_json'], true);
                if (is_array($addons)) {
                    foreach ($addons as $addon) {
                        if (!is_array($addon)) {
                            continue;
                        }
                        if (!empty($addon['component'])) {
                            $sub = array_filter([
                                $addon['sweetness'] ?? null,
                                $addon['ice_level'] ?? null,
                            ]);
                            $details[] = $sub
                                ? $addon['component'] . ' (' . implode(', ', $sub) . ')'
                                : (string) $addon['component'];
                        } elseif (!empty($addon['name'])) {
                            $details[] = '+' . $addon['name'];
                        }
                    }
                }
            }

            $groupedItems[$oid][] = [
                'name' => (string) $line['item_name_snapshot'],
                'details' => $details ? implode(' • ', $details) : 'Standard',
                'qty' => (int) $line['quantity'],
                'total' => (float) $line['line_total'],
            ];
        }
    }

    $orders = [];
    foreach ($rows as $row) {
        $oid = (int) $row['order_id'];
        $fulfillment = (string) ($row['fulfillment_method'] ?? 'pickup');
        $detail = $fulfillment === 'delivery'
            ? ((string) ($row['drop_off_location'] ?? '') ?: 'Campus Delivery')
            : 'Store Pickup (' . ((string) ($row['scheduled_time'] ?? '') ?: 'ASAP') . ')';

        $createdRaw = (string) ($row['created_at'] ?? '');
        $formattedTime = $createdRaw !== '' ? date('h:i A', strtotime($createdRaw)) : 'Just now';

        $orders[] = [
            'order_id' => (string) ($row['order_code'] ?: $oid),
            'source' => strtoupper((string) ($row['order_source'] ?? 'ONLINE')),
            'customer_name' => (string) ($row['customer_full_name'] ?? 'Customer'),
            'customer_phone' => trim((string) ($row['customer_phone'] ?? '')),
            'items' => $groupedItems[$oid] ?? [],
            'fulfilment_method' => $fulfillment,
            'fulfilment_detail' => $detail,
            'subtotal' => (float) ($row['subtotal'] ?? 0),
            'discount_total' => (float) ($row['discount_amount'] ?? 0),
            'delivery_fee' => (float) ($row['delivery_fee'] ?? 0),
            'total_payable' => (float) ($row['total_amount'] ?? 0),
            'payment_method' => (string) ($row['payment_method'] ?? 'Online'),
            'status' => (string) ($row['order_status'] ?? 'Preparing'),
            'runner_name' => $row['runner_full_name'],
            'verification_code' => (string) ($row['four_digit_code'] ?? ''),
            'verify_attempts' => 0,
            'locked' => false,
            'created_at' => $formattedTime,
        ];
    }

    echo json_encode(['status' => 'ok', 'orders' => $orders], JSON_UNESCAPED_UNICODE);
} catch (Throwable $e) {
    error_log('[CraveLab crew list] ' . $e->getMessage());
    http_response_code(500);
    echo json_encode([
        'status' => 'error',
        'message' => 'Failed to load kitchen queue.',
        // TEMPORARY for debugging only — uncomment if 500 returns, then comment back out
        // 'detail' => $e->getMessage(),
    ]);
}