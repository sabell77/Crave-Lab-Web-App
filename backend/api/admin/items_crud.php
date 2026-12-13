<?php

declare(strict_types=1);

require_once __DIR__ . '/../../lib/member_guard.php';

$method = require_method(['GET', 'POST', 'PUT', 'DELETE']);
$adminId = require_admin();
$body = read_json_body();

$allowedCategories = ['Coffee', 'Matcha', 'Milk Tea', 'Cakes', 'Brownies', 'Waffles'];
$allowedTemps = ['Hot', 'Iced', 'N/A'];

try {
    $pdo = get_pdo();

    if ($method === 'GET') {
        $stmt = $pdo->query(
            'SELECT item_id, name, category, temperature, price, description, image_url, is_available, created_at
             FROM menu_items
             ORDER BY item_id ASC'
        );
        $items = $stmt->fetchAll(PDO::FETCH_ASSOC);
        ok(['items' => $items, 'admin_id' => $adminId]);
    }

    if ($method === 'POST') {
        $name = trim((string) ($body['name'] ?? ''));
        $category = (string) ($body['category'] ?? '');
        $temperature = (string) ($body['temperature'] ?? 'Iced');
        $price = $body['price'] ?? null;
        $description = isset($body['description']) ? trim((string) $body['description']) : null;
        $imageUrl = isset($body['image_url']) ? trim((string) $body['image_url']) : null;
        $isAvailable = isset($body['is_available']) ? (int) (bool) $body['is_available'] : 1;

        if ($name === '' || !in_array($category, $allowedCategories, true) || !in_array($temperature, $allowedTemps, true) || !is_numeric($price) || (float) $price < 0) {
            fail(422, 'validation_error', 'Invalid menu item fields.');
        }

        $stmt = $pdo->prepare(
            'INSERT INTO menu_items (name, category, temperature, price, description, image_url, is_available)
             VALUES (:name, :category, :temperature, :price, :description, :image_url, :is_available)'
        );
        $stmt->execute([
            'name' => $name,
            'category' => $category,
            'temperature' => $temperature,
            'price' => number_format((float) $price, 2, '.', ''),
            'description' => $description !== '' ? $description : null,
            'image_url' => $imageUrl !== '' ? $imageUrl : null,
            'is_available' => $isAvailable,
        ]);

        ok(['item_id' => (int) $pdo->lastInsertId(), 'created' => true], 201);
    }

    if ($method === 'PUT') {
        $itemId = $body['item_id'] ?? ($_GET['item_id'] ?? null);
        if ($itemId === null || !is_numeric($itemId) || (int) $itemId <= 0) {
            fail(422, 'invalid_id', 'Valid item_id is required.');
        }

        $fields = [];
        $params = ['item_id' => (int) $itemId];

        if (isset($body['name'])) {
            $name = trim((string) $body['name']);
            if ($name === '') {
                fail(422, 'validation_error', 'Item name cannot be empty.');
            }
            $fields[] = 'name = :name';
            $params['name'] = $name;
        }
        if (isset($body['category'])) {
            if (!in_array((string) $body['category'], $allowedCategories, true)) {
                fail(422, 'validation_error', 'Invalid category.');
            }
            $fields[] = 'category = :category';
            $params['category'] = (string) $body['category'];
        }
        if (isset($body['temperature'])) {
            if (!in_array((string) $body['temperature'], $allowedTemps, true)) {
                fail(422, 'validation_error', 'Invalid temperature.');
            }
            $fields[] = 'temperature = :temperature';
            $params['temperature'] = (string) $body['temperature'];
        }
        if (isset($body['price'])) {
            if (!is_numeric($body['price']) || (float) $body['price'] < 0) {
                fail(422, 'validation_error', 'Invalid price.');
            }
            $fields[] = 'price = :price';
            $params['price'] = number_format((float) $body['price'], 2, '.', '');
        }
        if (array_key_exists('description', $body)) {
            $fields[] = 'description = :description';
            $params['description'] = $body['description'] !== null ? trim((string) $body['description']) : null;
        }
        if (array_key_exists('image_url', $body)) {
            $fields[] = 'image_url = :image_url';
            $params['image_url'] = $body['image_url'] !== null ? trim((string) $body['image_url']) : null;
        }
        if (isset($body['is_available'])) {
            $fields[] = 'is_available = :is_available';
            $params['is_available'] = (int) (bool) $body['is_available'];
        }

        if (count($fields) === 0) {
            fail(400, 'nothing_to_update', 'No updatable fields provided.');
        }

        $sql = 'UPDATE menu_items SET ' . implode(', ', $fields) . ' WHERE item_id = :item_id';
        $stmt = $pdo->prepare($sql);
        $stmt->execute($params);

        ok(['item_id' => (int) $itemId, 'updated' => true]);
    }

    // DELETE
    $itemId = $body['item_id'] ?? ($_GET['item_id'] ?? null);
    if ($itemId === null || !is_numeric($itemId) || (int) $itemId <= 0) {
        fail(422, 'invalid_id', 'Valid item_id is required.');
    }

    $stmt = $pdo->prepare('DELETE FROM menu_items WHERE item_id = :item_id');
    $stmt->execute(['item_id' => (int) $itemId]);

    ok(['item_id' => (int) $itemId, 'deleted' => true]);
} catch (Throwable $e) {
    fail_server_error($e);
}