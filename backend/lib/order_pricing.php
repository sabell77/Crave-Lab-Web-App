<?php

declare(strict_types=1);

class CheckoutException extends RuntimeException
{
}

const DELIVERY_FEE_CENTS = 200;

function price_cents($value): int
{
    return (int) round(((float) $value) * 100);
}

function cents_string(int $cents): string
{
    return number_format($cents / 100, 2, '.', '');
}

function priced_addons(PDO $pdo, $ids): array
{
    $st = $pdo->prepare('SELECT addon_id, name, price FROM addons WHERE addon_id = ? AND is_available = 1');
    $addons = [];
    foreach (array_unique(array_map('intval', is_array($ids) ? $ids : [])) as $id) {
        $st->execute([$id]);
        $row = $st->fetch(PDO::FETCH_ASSOC);
        if (!$row) {
            throw new CheckoutException('An add-on in your cart is no longer available.');
        }
        $addons[] = ['addon_id' => (int) $row['addon_id'], 'name' => $row['name'], 'price' => (float) $row['price']];
    }
    return $addons;
}

function option_text($value): ?string
{
    return is_string($value) && preg_match('/^[A-Za-z0-9 %]{1,20}$/', $value) ? substr($value, 0, 20) : null;
}

function calculate_order_totals(PDO $pdo, int $userId, array $items, string $fulfillment): array
{
    $menu = $pdo->prepare('SELECT name, price, is_available FROM menu_items WHERE item_id = ? FOR UPDATE');
    $combo = $pdo->prepare('SELECT name, combo_price, is_active FROM combos WHERE combo_id = ? FOR UPDATE');
    $parts = $pdo->prepare(
        'SELECT ci.item_id, ci.quantity, mi.name, mi.is_available
         FROM combo_items ci JOIN menu_items mi ON mi.item_id = ci.item_id
         WHERE ci.combo_id = ?'
    );

    $lines = [];
    $subtotal = 0;
    foreach ($items as $item) {
        $quantity = is_array($item) ? (int) ($item['quantity'] ?? 0) : 0;
        if ($quantity < 1 || $quantity > 20) {
            throw new CheckoutException('Each quantity must be between 1 and 20.');
        }
        $line = ['item_id' => null, 'combo_id' => null, 'sweetness' => null, 'ice_level' => null, 'addons' => []];

        if (!empty($item['combo_id'])) {
            $comboId = (int) $item['combo_id'];
            $combo->execute([$comboId]);
            $row = $combo->fetch(PDO::FETCH_ASSOC);
            $parts->execute([$comboId]);
            $components = $parts->fetchAll(PDO::FETCH_ASSOC);
            $soldOut = array_filter($components, static fn(array $c): bool => !$c['is_available']);
            if (!$row || !$row['is_active'] || !$components || $soldOut) {
                throw new CheckoutException('A combo in your cart is sold out.');
            }
            $line['combo_id'] = $comboId;
            $line['name'] = $row['name'];
            $unit = price_cents($row['combo_price']);

            $chosen = is_array($item['components'] ?? null) ? array_values($item['components']) : [];
            foreach (array_values($components) as $index => $component) {
                $choice = [];
                foreach ($chosen as $candidate) {
                    if ((int) ($candidate['item_id'] ?? 0) === (int) $component['item_id']) {
                        $choice = $candidate;
                        break;
                    }
                }
                $addons = priced_addons($pdo, $choice['addon_ids'] ?? []);
                foreach ($addons as $addon) {
                    $unit += price_cents($addon['price']) * (int) $component['quantity'];
                }
                $line['addons'][] = [
                    'component' => $component['name'],
                    'sweetness' => option_text($choice['sweetness'] ?? null),
                    'ice_level' => option_text($choice['ice_level'] ?? null),
                    'addons' => $addons,
                ];
            }
        } else {
            $itemId = (int) ($item['item_id'] ?? 0);
            $menu->execute([$itemId]);
            $row = $menu->fetch(PDO::FETCH_ASSOC);
            if (!$row || !$row['is_available']) {
                throw new CheckoutException('An item in your cart is sold out.');
            }
            $line['item_id'] = $itemId;
            $line['name'] = $row['name'];
            $line['sweetness'] = option_text($item['sweetness'] ?? null);
            $line['ice_level'] = option_text($item['ice_level'] ?? null);
            $line['addons'] = priced_addons($pdo, $item['addon_ids'] ?? []);
            $unit = price_cents($row['price']);
            foreach ($line['addons'] as $addon) {
                $unit += price_cents($addon['price']);
            }
        }

        $line['quantity'] = $quantity;
        $line['unit_price_cents'] = $unit;
        $line['line_total_cents'] = $unit * $quantity;
        $subtotal += $line['line_total_cents'];
        $lines[] = $line;
    }

    $discount = 0; 
    $deliveryFee = $fulfillment === 'delivery' ? DELIVERY_FEE_CENTS : 0;

    return [
        'lines' => $lines,
        'subtotal_cents' => $subtotal,
        'discount_cents' => $discount,
        'delivery_fee_cents' => $deliveryFee,
        'total_cents' => $subtotal - $discount + $deliveryFee,
    ];
}
