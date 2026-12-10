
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
    $category = isset($_GET['category'])
        ? trim($_GET['category'])
        : '';

    $search = isset($_GET['search'])
        ? trim($_GET['search'])
        : '';

    $sql = "
        SELECT
            item_id,
            name,
            category,
            temperature,
            price,
            description,
            image_url,
            is_available,
            created_at
        FROM menu_items
        WHERE 1 = 1
    ";

    $params = [];

    if ($category !== '' && strtolower($category) !== 'all') {
        $sql .= " AND category = :category";
        $params[':category'] = $category;
    }

    if ($search !== '') {
        $sql .= " AND (
            name LIKE :search_name
            OR description LIKE :search_description
        )";

        $searchTerm = '%' . $search . '%';

        $params[':search_name'] = $searchTerm;
        $params[':search_description'] = $searchTerm;
    }

    $sql .= " ORDER BY category ASC, name ASC";

    $stmt = $pdo->prepare($sql);
    $stmt->execute($params);

    $menuItems = $stmt->fetchAll();

    foreach ($menuItems as &$item) {
        $item['item_id'] = (int) $item['item_id'];
        $item['price'] = (float) $item['price'];
        $item['is_available'] = (bool) $item['is_available'];
    }

    unset($item);

    echo json_encode([
        'status' => 'success',
        'message' => 'Menu items retrieved successfully.',
        'total' => count($menuItems),
        'data' => $menuItems
    ], JSON_PRETTY_PRINT);

} catch (PDOException $e) {
    http_response_code(500);

    echo json_encode([
        'status' => 'error',
        'message' => 'Failed to retrieve menu items.'
    ]);
}
