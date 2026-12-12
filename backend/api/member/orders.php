<?php

declare(strict_types=1);

require_once __DIR__ . '/../../lib/http_helpers.php';
require_once __DIR__ . '/../../lib/member_guard.php';

try {
    require_method(['GET']);
    $userId = require_member();
    $pdo = get_pdo();

    $page = max(1, (int) ($_GET['page'] ?? 1));
    $perPage = min(50, max(1, (int) ($_GET['per_page'] ?? 10)));
    $offset = ($page - 1) * $perPage;

    $countStmt = $pdo->prepare('SELECT COUNT(*) FROM orders WHERE user_id = :uid');
    $countStmt->execute([':uid' => $userId]);
    $total = (int) $countStmt->fetchColumn();

    $stmt = $pdo->prepare(
        'SELECT order_id, order_code, fulfillment_method, scheduled_time,
                drop_off_location, subtotal, discount_amount, delivery_fee,
                credit_used, total_amount, payment_method, payment_status,
                order_status, four_digit_code, created_at
         FROM orders
         WHERE user_id = :uid
         ORDER BY created_at DESC
         LIMIT :lim OFFSET :off'
    );
    $stmt->bindValue(':uid', $userId, PDO::PARAM_INT);
    $stmt->bindValue(':lim', $perPage, PDO::PARAM_INT);
    $stmt->bindValue(':off', $offset, PDO::PARAM_INT);
    $stmt->execute();
    $orders = $stmt->fetchAll();

    if ($orders) {
        $ids = array_map(static fn(array $r): int => (int) $r['order_id'], $orders);
        $in = implode(',', array_fill(0, count($ids), '?'));
        $itemStmt = $pdo->prepare(
            "SELECT order_id, item_name_snapshot, sweetness, ice_level, addons_json, quantity, unit_price, line_total
             FROM order_items
             WHERE order_id IN ($in)
             ORDER BY order_item_id ASC"
        );
        $itemStmt->execute($ids);
        $grouped = [];
        foreach ($itemStmt->fetchAll() as $row) {
            $oid = (int) $row['order_id'];
            $grouped[$oid][] = [
                'name' => $row['item_name_snapshot'],
                'sweetness' => $row['sweetness'],
                'ice_level' => $row['ice_level'],
                'addons' => $row['addons_json'] ? (json_decode((string) $row['addons_json'], true) ?: []) : [],
                'quantity' => (int) $row['quantity'],
                'unit_price' => (float) $row['unit_price'],
                'line_total' => (float) $row['line_total'],
            ];
        }

        foreach ($orders as &$o) {
            $oid = (int) $o['order_id'];
            $totalAmount = (float) $o['total_amount'];
            $subtotalAmount = (float) $o['subtotal'];
            $discountAmount = (float) $o['discount_amount'];
            $deliveryFee = (float) $o['delivery_fee'];
            $creditUsed = (float) $o['credit_used'];

            $o['order_id'] = $oid;
            $o['id'] = $oid;
            $o['code'] = $o['order_code'];
            $o['status'] = $o['order_status'];
            $o['fulfillment'] = $o['fulfillment_method'];
            $o['subtotal'] = $subtotalAmount;
            $o['subtotal_cents'] = (int) round($subtotalAmount * 100);
            $o['discount_amount'] = $discountAmount;
            $o['discount_cents'] = (int) round($discountAmount * 100);
            $o['delivery_fee'] = $deliveryFee;
            $o['delivery_fee_cents'] = (int) round($deliveryFee * 100);
            $o['credit_used'] = $creditUsed;
            $o['credit_used_cents'] = (int) round($creditUsed * 100);
            $o['total_amount'] = $totalAmount;
            $o['total'] = $totalAmount;
            $o['total_cents'] = (int) round($totalAmount * 100);
            $o['items'] = $grouped[$oid] ?? [];
        }
    }

    ok([
        'orders' => $orders,
        'page' => $page,
        'per_page' => $perPage,
        'total' => $total,
        'has_more' => ($offset + count($orders)) < $total,
    ]);
} catch (Throwable $e) {
    fail_server_error($e);
}
