<?php

declare(strict_types=1);

require_once __DIR__ . '/../../lib/member_guard.php';

$method = require_method(['GET']);
$adminId = require_admin();

try {
    $pdo = get_pdo();

    $summaryStmt = $pdo->query(
        'SELECT
            COUNT(*) AS total_orders,
            COALESCE(SUM(CASE WHEN payment_status = \'paid\' AND order_status <> \'Cancelled\' THEN total_amount ELSE 0 END), 0.00) AS total_revenue,
            COALESCE(AVG(CASE WHEN payment_status = \'paid\' AND order_status <> \'Cancelled\' THEN total_amount ELSE NULL END), 0.00) AS avg_order_value,
            SUM(CASE WHEN order_status = \'Completed\' THEN 1 ELSE 0 END) AS completed_orders,
            SUM(CASE WHEN order_status = \'Cancelled\' THEN 1 ELSE 0 END) AS cancelled_orders
         FROM orders'
    );
    $summary = $summaryStmt->fetch(PDO::FETCH_ASSOC) ?: [];

    $bySourceStmt = $pdo->query(
        'SELECT order_source, COUNT(*) AS order_count,
                COALESCE(SUM(CASE WHEN payment_status = \'paid\' AND order_status <> \'Cancelled\' THEN total_amount ELSE 0 END), 0.00) AS revenue
         FROM orders
         GROUP BY order_source'
    );
    $bySource = $bySourceStmt->fetchAll(PDO::FETCH_ASSOC);

    $topItemsStmt = $pdo->query(
        'SELECT oi.item_name_snapshot,
                COALESCE(SUM(oi.quantity), 0) AS units_sold,
                COALESCE(SUM(oi.line_total), 0.00) AS gross_sales
         FROM order_items oi
         INNER JOIN orders o ON o.order_id = oi.order_id
         WHERE o.payment_status = \'paid\' AND o.order_status <> \'Cancelled\'
         GROUP BY oi.item_name_snapshot
         ORDER BY units_sold DESC
         LIMIT 10'
    );
    $topItems = $topItemsStmt->fetchAll(PDO::FETCH_ASSOC);

    ok([
        'summary' => $summary,
        'by_source' => $bySource,
        'top_items' => $topItems,
        'admin_id' => $adminId,
    ]);
} catch (Throwable $e) {
    fail_server_error($e);
}