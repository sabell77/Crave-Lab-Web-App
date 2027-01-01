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

$userId = $_SESSION['user_id'] ?? null;
$role = strtolower((string) ($_SESSION['role'] ?? ''));
session_write_close();

if ($userId === null || !is_numeric($userId) || (int) $userId <= 0) {
    http_response_code(401);
    echo json_encode([
        'status' => 'error',
        'code' => 'not_logged_in',
        'message' => 'Session expired or not logged in. Please sign in as Admin.',
    ]);
    exit;
}

if ($role !== 'admin') {
    http_response_code(403);
    echo json_encode([
        'status' => 'error',
        'code' => 'forbidden',
        'message' => 'Administrator access required.',
    ]);
    exit;
}

$period = strtolower(trim((string) ($_GET['period'] ?? 'daily')));
if (!in_array($period, ['daily', 'weekly', 'monthly'], true)) {
    http_response_code(400);
    echo json_encode([
        'status' => 'error',
        'message' => "Invalid period '$period'. Use daily, weekly, or monthly.",
    ]);
    exit;
}

$anchorParam = trim((string) ($_GET['date'] ?? ''));
if ($anchorParam !== '') {
    $parsed = DateTimeImmutable::createFromFormat('Y-m-d', $anchorParam);
    if (!$parsed || $parsed->format('Y-m-d') !== $anchorParam) {
        http_response_code(400);
        echo json_encode([
            'status' => 'error',
            'message' => 'Invalid date format. Use YYYY-MM-DD.',
        ]);
        exit;
    }
}

$filterSource = strtolower(trim((string) ($_GET['source'] ?? 'all')));
$filterPayment = strtolower(trim((string) ($_GET['payment_status'] ?? 'all')));
if (!in_array($filterPayment, ['all', 'paid', 'unpaid', 'cancelled'], true)) {
    $filterPayment = 'all';
}

$page = max(1, (int) ($_GET['page'] ?? 1));
$pageSize = max(10, min(200, (int) ($_GET['page_size'] ?? 50)));
$offset = ($page - 1) * $pageSize;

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
    } elseif (function_exists('db')) {
        $pdo = db();
    } elseif (isset($pdo) && $pdo instanceof PDO) {
        // already provided by database.php
    } else {
        throw new RuntimeException('No PDO connection helper found in config/database.php.');
    }

    $pdo->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
    $pdo->setAttribute(PDO::ATTR_DEFAULT_FETCH_MODE, PDO::FETCH_ASSOC);

    // Anchor "today" to MySQL's clock so boundaries match orders.created_at
    if ($anchorParam === '') {
        $todayStr = (string) $pdo->query("SELECT DATE_FORMAT(CURDATE(), '%Y-%m-%d')")->fetchColumn();
        $anchor = DateTimeImmutable::createFromFormat('Y-m-d', $todayStr) ?: new DateTimeImmutable('today');
    } else {
        $anchor = DateTimeImmutable::createFromFormat('Y-m-d', $anchorParam);
    }

    if ($period === 'daily') {
        $start = $anchor;
        $endExclusive = $anchor->modify('+1 day');
        $endDisplay = $anchor;
        $rangeLabel = $anchor->format('D, d M Y');
    } elseif ($period === 'weekly') {
        // ISO week: Monday to Sunday
        $dow = (int) $anchor->format('N');
        $start = $anchor->modify('-' . ($dow - 1) . ' days');
        $endExclusive = $start->modify('+7 days');
        $endDisplay = $start->modify('+6 days');
        $rangeLabel = $start->format('d M') . ' – ' . $endDisplay->format('d M Y');
    } else {
        $start = $anchor->modify('first day of this month');
        $endExclusive = $start->modify('+1 month');
        $endDisplay = $start->modify('last day of this month');
        $rangeLabel = $start->format('F Y');
    }

    $whereParts = [
        'o.created_at >= :start_dt',
        'o.created_at < :end_dt',
    ];
    $baseParams = [
        ':start_dt' => $start->format('Y-m-d') . ' 00:00:00',
        ':end_dt' => $endExclusive->format('Y-m-d') . ' 00:00:00',
    ];

    if ($filterSource === 'online') {
        $whereParts[] = "UPPER(COALESCE(o.order_source, 'ONLINE')) = 'ONLINE'";
    } elseif (in_array($filterSource, ['walk_in', 'walk-in', 'walkin'], true)) {
        $whereParts[] = "UPPER(COALESCE(o.order_source, 'ONLINE')) <> 'ONLINE'";
    }

    $whereSql = implode(' AND ', $whereParts);
    $paidExpr = "LOWER(COALESCE(o.payment_status, '')) = 'paid' AND LOWER(COALESCE(o.order_status, '')) <> 'cancelled'";

    // 1. Summary KPIs (revenue strictly counts paid, non-cancelled orders)
    $summaryStmt = $pdo->prepare("
        SELECT
            COUNT(*) AS total_orders,
            COALESCE(SUM(CASE WHEN $paidExpr THEN 1 ELSE 0 END), 0) AS paid_orders,
            COALESCE(SUM(CASE WHEN LOWER(COALESCE(o.order_status, '')) = 'completed' THEN 1 ELSE 0 END), 0) AS completed_orders,
            COALESCE(SUM(CASE WHEN LOWER(COALESCE(o.order_status, '')) = 'cancelled' THEN 1 ELSE 0 END), 0) AS cancelled_orders,
            COALESCE(SUM(CASE WHEN LOWER(COALESCE(o.payment_status, '')) <> 'paid' AND LOWER(COALESCE(o.order_status, '')) <> 'cancelled' THEN 1 ELSE 0 END), 0) AS unpaid_orders,
            COALESCE(SUM(CASE WHEN $paidExpr THEN o.subtotal ELSE 0 END), 0) AS gross_subtotal,
            COALESCE(SUM(CASE WHEN $paidExpr THEN o.discount_amount ELSE 0 END), 0) AS total_discounts,
            COALESCE(SUM(CASE WHEN $paidExpr THEN o.delivery_fee ELSE 0 END), 0) AS total_delivery_fees,
            COALESCE(SUM(CASE WHEN $paidExpr THEN o.total_amount ELSE 0 END), 0) AS net_revenue,
            COALESCE(SUM(CASE WHEN $paidExpr AND UPPER(COALESCE(o.order_source, 'ONLINE')) = 'ONLINE' THEN 1 ELSE 0 END), 0) AS online_orders,
            COALESCE(SUM(CASE WHEN $paidExpr AND UPPER(COALESCE(o.order_source, 'ONLINE')) <> 'ONLINE' THEN 1 ELSE 0 END), 0) AS walkin_orders,
            COALESCE(SUM(CASE WHEN $paidExpr AND LOWER(COALESCE(o.fulfillment_method, 'pickup')) = 'pickup' THEN 1 ELSE 0 END), 0) AS pickup_orders,
            COALESCE(SUM(CASE WHEN $paidExpr AND LOWER(COALESCE(o.fulfillment_method, 'pickup')) = 'delivery' THEN 1 ELSE 0 END), 0) AS delivery_orders
        FROM orders o
        WHERE $whereSql
    ");
    $summaryStmt->execute($baseParams);
    $sumRow = $summaryStmt->fetch() ?: [];

    $paidOrders = (int) ($sumRow['paid_orders'] ?? 0);
    $netRevenue = (float) ($sumRow['net_revenue'] ?? 0);
    $avgOrderValue = $paidOrders > 0 ? round($netRevenue / $paidOrders, 2) : 0.0;

    $summary = [
        'total_orders' => (int) ($sumRow['total_orders'] ?? 0),
        'paid_orders' => $paidOrders,
        'completed_orders' => (int) ($sumRow['completed_orders'] ?? 0),
        'cancelled_orders' => (int) ($sumRow['cancelled_orders'] ?? 0),
        'unpaid_orders' => (int) ($sumRow['unpaid_orders'] ?? 0),
        'gross_subtotal' => round((float) ($sumRow['gross_subtotal'] ?? 0), 2),
        'total_discounts' => round((float) ($sumRow['total_discounts'] ?? 0), 2),
        'total_delivery_fees' => round((float) ($sumRow['total_delivery_fees'] ?? 0), 2),
        'net_revenue' => round($netRevenue, 2),
        'avg_order_value' => $avgOrderValue,
        'online_orders' => (int) ($sumRow['online_orders'] ?? 0),
        'walkin_orders' => (int) ($sumRow['walkin_orders'] ?? 0),
        'pickup_orders' => (int) ($sumRow['pickup_orders'] ?? 0),
        'delivery_orders' => (int) ($sumRow['delivery_orders'] ?? 0),
    ];

    // 2. Breakdown by payment method (paid, non-cancelled)
    $pmStmt = $pdo->prepare("
        SELECT
            COALESCE(NULLIF(TRIM(o.payment_method), ''), 'Unspecified') AS payment_method,
            COUNT(*) AS order_count,
            COALESCE(SUM(o.total_amount), 0) AS total_amount
        FROM orders o
        WHERE $whereSql AND $paidExpr
        GROUP BY COALESCE(NULLIF(TRIM(o.payment_method), ''), 'Unspecified')
        ORDER BY total_amount DESC
    ");
    $pmStmt->execute($baseParams);
    $byPaymentMethod = array_map(
        static fn(array $r): array => [
            'payment_method' => (string) $r['payment_method'],
            'order_count' => (int) $r['order_count'],
            'total_amount' => round((float) $r['total_amount'], 2),
        ],
        $pmStmt->fetchAll()
    );

    // 3. Breakdown by source (paid, non-cancelled)
    $srcStmt = $pdo->prepare("
        SELECT
            UPPER(COALESCE(NULLIF(TRIM(o.order_source), ''), 'ONLINE')) AS source,
            COUNT(*) AS order_count,
            COALESCE(SUM(o.total_amount), 0) AS total_amount
        FROM orders o
        WHERE $whereSql AND $paidExpr
        GROUP BY UPPER(COALESCE(NULLIF(TRIM(o.order_source), ''), 'ONLINE'))
        ORDER BY total_amount DESC
    ");
    $srcStmt->execute($baseParams);
    $bySource = array_map(
        static fn(array $r): array => [
            'source' => (string) $r['source'],
            'order_count' => (int) $r['order_count'],
            'total_amount' => round((float) $r['total_amount'], 2),
        ],
        $srcStmt->fetchAll()
    );

    // 4. Breakdown by order status (all orders in window)
    $stStmt = $pdo->prepare("
        SELECT
            COALESCE(NULLIF(TRIM(o.order_status), ''), 'Unknown') AS order_status,
            COUNT(*) AS order_count,
            COALESCE(SUM(o.total_amount), 0) AS total_amount
        FROM orders o
        WHERE $whereSql
        GROUP BY COALESCE(NULLIF(TRIM(o.order_status), ''), 'Unknown')
        ORDER BY order_count DESC
    ");
    $stStmt->execute($baseParams);
    $byStatus = array_map(
        static fn(array $r): array => [
            'status' => (string) $r['order_status'],
            'order_count' => (int) $r['order_count'],
            'total_amount' => round((float) $r['total_amount'], 2),
        ],
        $stStmt->fetchAll()
    );

    // 5. Time-bucket series (hourly for daily; daily for weekly/monthly)
    $series = [];
    if ($period === 'daily') {
        $seriesStmt = $pdo->prepare("
            SELECT
                HOUR(o.created_at) AS bucket,
                COUNT(*) AS order_count,
                COALESCE(SUM(o.total_amount), 0) AS net_revenue
            FROM orders o
            WHERE $whereSql AND $paidExpr
            GROUP BY HOUR(o.created_at)
            ORDER BY HOUR(o.created_at) ASC
        ");
        $seriesStmt->execute($baseParams);
        foreach ($seriesStmt->fetchAll() as $r) {
            $hour = (int) $r['bucket'];
            $hourLabel = sprintf('%02d:00', $hour);
            $series[] = [
                'bucket' => $hourLabel,
                'label' => $hourLabel,
                'order_count' => (int) $r['order_count'],
                'net_revenue' => round((float) $r['net_revenue'], 2),
            ];
        }
    } else {
        $seriesStmt = $pdo->prepare("
            SELECT
                DATE(o.created_at) AS bucket,
                COUNT(*) AS order_count,
                COALESCE(SUM(o.total_amount), 0) AS net_revenue
            FROM orders o
            WHERE $whereSql AND $paidExpr
            GROUP BY DATE(o.created_at)
            ORDER BY DATE(o.created_at) ASC
        ");
        $seriesStmt->execute($baseParams);
        $bucketMap = [];
        foreach ($seriesStmt->fetchAll() as $r) {
            $bucketMap[(string) $r['bucket']] = [
                'order_count' => (int) $r['order_count'],
                'net_revenue' => round((float) $r['net_revenue'], 2),
            ];
        }

        for ($cursor = $start; $cursor < $endExclusive; $cursor = $cursor->modify('+1 day')) {
            $key = $cursor->format('Y-m-d');
            $series[] = [
                'bucket' => $key,
                'label' => $period === 'weekly' ? $cursor->format('D d') : $cursor->format('d M'),
                'order_count' => $bucketMap[$key]['order_count'] ?? 0,
                'net_revenue' => $bucketMap[$key]['net_revenue'] ?? 0.0,
            ];
        }
    }

    // 6. Paginated transaction records
    $txWhereParts = $whereParts;
    if ($filterPayment === 'paid') {
        $txWhereParts[] = $paidExpr;
    } elseif ($filterPayment === 'unpaid') {
        $txWhereParts[] = "LOWER(COALESCE(o.payment_status, '')) <> 'paid' AND LOWER(COALESCE(o.order_status, '')) <> 'cancelled'";
    } elseif ($filterPayment === 'cancelled') {
        $txWhereParts[] = "LOWER(COALESCE(o.order_status, '')) = 'cancelled'";
    }
    $txWhereSql = implode(' AND ', $txWhereParts);

    $countStmt = $pdo->prepare("SELECT COUNT(*) FROM orders o WHERE $txWhereSql");
    $countStmt->execute($baseParams);
    $totalRows = (int) $countStmt->fetchColumn();

    $txStmt = $pdo->prepare("
        SELECT
            o.order_id,
            o.order_code,
            o.order_source,
            o.fulfillment_method,
            o.payment_method,
            o.payment_status,
            o.order_status,
            o.subtotal,
            o.discount_amount,
            o.delivery_fee,
            o.total_amount,
            o.created_at,
            u.full_name AS customer_full_name
        FROM orders o
        LEFT JOIN users u ON o.user_id = u.user_id
        WHERE $txWhereSql
        ORDER BY o.created_at DESC
        LIMIT $pageSize OFFSET $offset
    ");
    $txStmt->execute($baseParams);
    $txRows = $txStmt->fetchAll();

    $itemCounts = [];
    if ($txRows) {
        $ids = array_map(static fn(array $r): int => (int) $r['order_id'], $txRows);
        $placeholders = implode(',', array_fill(0, count($ids), '?'));
        $cntStmt = $pdo->prepare("
            SELECT order_id, COALESCE(SUM(quantity), 0) AS item_count
            FROM order_items
            WHERE order_id IN ($placeholders)
            GROUP BY order_id
        ");
        $cntStmt->execute($ids);
        foreach ($cntStmt->fetchAll() as $line) {
            $itemCounts[(int) $line['order_id']] = (int) $line['item_count'];
        }
    }

    $transactions = [];
    foreach ($txRows as $row) {
        $oid = (int) $row['order_id'];
        $transactions[] = [
            'order_id' => $oid,
            'order_code' => (string) ($row['order_code'] ?: $oid),
            'created_at' => (string) ($row['created_at'] ?? ''),
            'customer_name' => (string) ($row['customer_full_name'] ?? 'Walk-In / Guest'),
            'source' => strtoupper((string) ($row['order_source'] ?? 'ONLINE')),
            'fulfillment_method' => (string) ($row['fulfillment_method'] ?? 'pickup'),
            'payment_method' => (string) ($row['payment_method'] ?? 'Unspecified'),
            'payment_status' => (string) ($row['payment_status'] ?? 'Unknown'),
            'order_status' => (string) ($row['order_status'] ?? 'Unknown'),
            'item_count' => $itemCounts[$oid] ?? 0,
            'subtotal' => round((float) ($row['subtotal'] ?? 0), 2),
            'discount_amount' => round((float) ($row['discount_amount'] ?? 0), 2),
            'delivery_fee' => round((float) ($row['delivery_fee'] ?? 0), 2),
            'total_amount' => round((float) ($row['total_amount'] ?? 0), 2),
        ];
    }

    echo json_encode([
        'status' => 'ok',
        'range' => [
            'period' => $period,
            'anchor_date' => $anchor->format('Y-m-d'),
            'start_date' => $start->format('Y-m-d'),
            'end_date' => $endDisplay->format('Y-m-d'),
            'label' => $rangeLabel,
        ],
        'summary' => $summary,
        'breakdown' => [
            'by_payment_method' => $byPaymentMethod,
            'by_source' => $bySource,
            'by_status' => $byStatus,
        ],
        'series' => $series,
        'transactions' => $transactions,
        'pagination' => [
            'page' => $page,
            'page_size' => $pageSize,
            'total_rows' => $totalRows,
            'total_pages' => $totalRows > 0 ? (int) ceil($totalRows / $pageSize) : 1,
        ],
    ], JSON_UNESCAPED_UNICODE);
} catch (Throwable $e) {
    error_log('[CraveLab admin transaction_summary] ' . $e->getMessage());
    http_response_code(500);
    echo json_encode([
        'status' => 'error',
        'message' => 'Failed to load transaction summary.',
        // TEMPORARY for debugging only — uncomment if a 500 appears, then comment back out
        // 'detail' => $e->getMessage(),
    ]);
}