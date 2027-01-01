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
        $availRaw = $body['is_available'] ?? true;
        $isAvailable = filter_var($availRaw, FILTER_VALIDATE_BOOLEAN, FILTER_NULL_ON_FAILURE);

        if (
            $name === ''
            || !in_array($category, $allowedCategories, true)
            || !in_array($temperature, $allowedTemps, true)
            || !is_numeric($price)
            || (float) $price < 0
            || $isAvailable === null
        ) {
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
            'is_available' => $isAvailable ? 1 : 0,
        ]);

        ok(['item_id' => (int) $pdo->lastInsertId(), 'created' => true], 201);
    }

    if ($method === 'PUT') {
        $itemId = $body['item_id'] ?? ($_GET['item_id'] ?? null);
        if ($itemId === null || !is_numeric($itemId) || (int) $itemId <= 0) {
            fail(422, 'invalid_id', 'Valid item_id is required.');
        }
        $id = (int) $itemId;

        $existsStmt = $pdo->prepare('SELECT item_id FROM menu_items WHERE item_id = :item_id');
        $existsStmt->execute(['item_id' => $id]);
        if (!$existsStmt->fetchColumn()) {
            fail(404, 'not_found', 'Menu item not found.');
        }

        $fields = [];
        $params = ['item_id' => $id];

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
            $description = $body['description'] !== null ? trim((string) $body['description']) : null;
            $fields[] = 'description = :description';
            $params['description'] = $description !== '' ? $description : null;
        }
        if (array_key_exists('image_url', $body)) {
            $imageUrl = $body['image_url'] !== null ? trim((string) $body['image_url']) : null;
            $fields[] = 'image_url = :image_url';
            $params['image_url'] = $imageUrl !== '' ? $imageUrl : null;
        }
        if (isset($body['is_available'])) {
            $isAvailable = filter_var($body['is_available'], FILTER_VALIDATE_BOOLEAN, FILTER_NULL_ON_FAILURE);
            if ($isAvailable === null) {
                fail(422, 'validation_error', 'Invalid availability value.');
            }
            $fields[] = 'is_available = :is_available';
            $params['is_available'] = $isAvailable ? 1 : 0;
        }

        if (count($fields) === 0) {
            fail(400, 'nothing_to_update', 'No updatable fields provided.');
        }

        $sql = 'UPDATE menu_items SET ' . implode(', ', $fields) . ' WHERE item_id = :item_id';
        $stmt = $pdo->prepare($sql);
        $stmt->execute($params);

        ok(['item_id' => $id, 'updated' => true]);
    }

    // DELETE
    $itemId = $body['item_id'] ?? ($_GET['item_id'] ?? null);
    if ($itemId === null || !is_numeric($itemId) || (int) $itemId <= 0) {
        fail(422, 'invalid_id', 'Valid item_id is required.');
    }
    $id = (int) $itemId;

    $existsStmt = $pdo->prepare('SELECT item_id FROM menu_items WHERE item_id = :item_id');
    $existsStmt->execute(['item_id' => $id]);
    if (!$existsStmt->fetchColumn()) {
        fail(404, 'not_found', 'Menu item not found.');
    }

    // Prevent ON DELETE CASCADE from silently removing items out of combos
    $comboStmt = $pdo->prepare('SELECT COUNT(DISTINCT combo_id) FROM combo_items WHERE item_id = :item_id');
    $comboStmt->execute(['item_id' => $id]);
    $comboCount = (int) $comboStmt->fetchColumn();
    if ($comboCount > 0) {
        fail(
            409,
            'in_combo',
            'This item is part of ' . $comboCount . ' combo deal(s). Remove it from those combos first or mark it SOLD OUT instead.'
        );
    }

    $stmt = $pdo->prepare('DELETE FROM menu_items WHERE item_id = :item_id');
    $stmt->execute(['item_id' => $id]);

    if ($stmt->rowCount() === 0) {
        fail(404, 'not_found', 'Menu item not found.');
    }

    ok(['item_id' => $id, 'deleted' => true]);
} catch (PDOException $e) {
    if ($method === 'DELETE' && $e->getCode() === '23000') {
        fail(409, 'in_use', 'Cannot delete this item because it is referenced by other records. Mark it SOLD OUT instead.');
    }
    fail_server_error($e);
} catch (Throwable $e) {
    fail_server_error($e);
}