<?php

declare(strict_types=1);

function fetch_order(PDO $pdo, int $orderId, int $userId): ?array
{
    $st = $pdo->prepare(
        'SELECT order_id, order_code, fulfillment_method, drop_off_location, subtotal,
                discount_amount, delivery_fee, credit_used, total_amount, payment_method,
                order_status, four_digit_code, created_at
         FROM orders WHERE order_id = ? AND user_id = ?'
    );
    $st->execute([$orderId, $userId]);
    $order = $st->fetch(PDO::FETCH_ASSOC);
    if (!$order) {
        return null;
    }

    $lines = $pdo->prepare(
        'SELECT item_name_snapshot AS name, sweetness, ice_level, addons_json, quantity,
                unit_price, line_total
         FROM order_items WHERE order_id = ? ORDER BY order_item_id'
    );
    $lines->execute([$orderId]);
    $order['items'] = array_map(static function (array $line): array {
        $line['addons'] = json_decode((string) $line['addons_json'], true) ?: [];
        unset($line['addons_json']);
        return $line;
    }, $lines->fetchAll(PDO::FETCH_ASSOC));

    return $order;
}
