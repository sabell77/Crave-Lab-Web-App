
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
    $sql = "
        SELECT
            addon_id,
            name,
            price,
            is_available
        FROM addons
        ORDER BY addon_id ASC
    ";

    $stmt = $pdo->prepare($sql);
    $stmt->execute();

    $addons = $stmt->fetchAll();

    foreach ($addons as &$addon) {
        $addon['addon_id'] = (int) $addon['addon_id'];
        $addon['price'] = (float) $addon['price'];
        $addon['is_available'] = (bool) $addon['is_available'];
    }

    unset($addon);

    echo json_encode([
        'status' => 'success',
        'message' => 'Add-ons retrieved successfully.',
        'total' => count($addons),
        'data' => $addons
    ], JSON_PRETTY_PRINT);

} catch (PDOException $e) {
    http_response_code(500);

    echo json_encode([
        'status' => 'error',
        'message' => 'Failed to retrieve add-ons.'
    ]);
}
