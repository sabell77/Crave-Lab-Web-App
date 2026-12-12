
<?php

require_once __DIR__ . '/../../config/cors.php';
require_once __DIR__ . '/../../config/database.php';

header('Content-Type: application/json; charset=utf-8');

if ($_SERVER['REQUEST_METHOD'] !== 'GET') {
    http_response_code(405);

    echo json_encode([
        'status' => 'error',
        'message' => 'Method not allowed. Use GET.'
    ]);

    exit;
}

try {
    $comboSql = "
        SELECT
            combo_id,
            name,
            description,
            combo_price,
            savings,
            image_url,
            is_active
        FROM combos
        ORDER BY combo_id ASC
    ";

    $comboStmt = $pdo->prepare($comboSql);
    $comboStmt->execute();

    $combos = $comboStmt->fetchAll();

    $itemSql = "
        SELECT
            mi.item_id,
            mi.name,
            mi.category,
            mi.temperature,
            mi.price,
            mi.description,
            mi.image_url,
            mi.is_available,
            ci.quantity
        FROM combo_items ci
        INNER JOIN menu_items mi
            ON ci.item_id = mi.item_id
        WHERE ci.combo_id = :combo_id
        ORDER BY mi.item_id ASC
    ";

    $itemStmt = $pdo->prepare($itemSql);

    foreach ($combos as &$combo) {
        $comboId = (int) $combo['combo_id'];

        $itemStmt->execute([
            ':combo_id' => $comboId
        ]);

        $items = $itemStmt->fetchAll();

        $allItemsAvailable = count($items) > 0;

        foreach ($items as &$item) {
            $item['item_id'] = (int) $item['item_id'];
            $item['price'] = (float) $item['price'];
            $item['quantity'] = (int) $item['quantity'];
            $item['is_available'] = (bool) $item['is_available'];

            if (!$item['is_available']) {
                $allItemsAvailable = false;
            }
        }

        unset($item);

        $combo['combo_id'] = $comboId;
        $combo['combo_price'] = (float) $combo['combo_price'];
        $combo['savings'] = (float) $combo['savings'];
        $combo['is_active'] = (bool) $combo['is_active'];
        $combo['is_available'] =
            $combo['is_active'] && $allItemsAvailable;

        $combo['items'] = $items;
    }

    unset($combo);

    echo json_encode([
        'status' => 'success',
        'message' => 'Combos retrieved successfully.',
        'total' => count($combos),
        'data' => $combos
    ], JSON_PRETTY_PRINT);

} catch (PDOException $e) {
    http_response_code(500);

    echo json_encode([
        'status' => 'error',
        'message' => 'Failed to retrieve combos.'
    ]);
}
