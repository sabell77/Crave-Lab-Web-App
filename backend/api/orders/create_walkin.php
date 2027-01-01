<?php

declare(strict_types=1);

require_once __DIR__ . '/../../config/cors.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    http_response_code(405);
    echo json_encode(['status' => 'error', 'message' => 'Method not allowed. Use POST.']);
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
        'message' => 'Session expired or not logged in. Please sign in as Crew or Admin again.',
    ]);
    exit;
}

if (!in_array($role, ['crew', 'admin'], true)) {
    http_response_code(403);
    echo json_encode([
        'status' => 'error',
        'code' => 'forbidden',
        'message' => 'Signed in as "' . ($role ?: 'unknown') . '". Crew or Admin access required for Walk-In POS.',
    ]);
    exit;
}

class WalkInOrderException extends RuntimeException
{
    public int $httpStatus;

    public function __construct(string $message, int $httpStatus = 422)
    {
        parent::__construct($message);
        $this->httpStatus = $httpStatus;
    }
}

function walkin_cents($value): int
{
    return (int) round(((float) $value) * 100);
}

function walkin_cents_str(int $cents): string
{
    return number_format($cents / 100, 2, '.', '');
}

function walkin_truncate(string $value, int $max): string
{
    if (function_exists('mb_substr')) {
        return mb_substr($value, 0, $max, 'UTF-8');
    }
    return substr($value, 0, $max);
}

function walkin_option_text($value, int $max): ?string
{
    if (!is_string($value)) {
        return null;
    }
    $trimmed = trim($value);
    if ($trimmed === '' || preg_match('/^[A-Za-z0-9 %]{1,' . $max . '}$/', $trimmed) !== 1) {
        return null;
    }
    return $trimmed;
}

function walkin_fetch_addons(PDO $pdo, array $item): array
{
    $ids = [];
    if (isset($item['addon_ids']) && is_array($item['addon_ids'])) {
        foreach ($item['addon_ids'] as $rawId) {
            $id = (int) $rawId;
            if ($id > 0) {
                $ids[] = $id;
            }
        }
    } elseif (isset($item['addons']) && is_array($item['addons'])) {
        foreach ($item['addons'] as $addon) {
            if (is_array($addon) && isset($addon['addon_id'])) {
                $id = (int) $addon['addon_id'];
                if ($id > 0) {
                    $ids[] = $id;
                }
            }
        }
    }

    $ids = array_values(array_unique($ids));
    if (!$ids) {
        return [];
    }

    $stmt = $pdo->prepare('SELECT addon_id, name, price FROM addons WHERE addon_id = ? AND is_available = 1');
    $addons = [];
    foreach ($ids as $id) {
        $stmt->execute([$id]);
        $row = $stmt->fetch(PDO::FETCH_ASSOC);
        if (!$row) {
            throw new WalkInOrderException('One of the selected add-ons is no longer available.', 409);
        }
        $addons[] = [
            'addon_id' => (int) $row['addon_id'],
            'name' => (string) $row['name'],
            'price' => (float) $row['price'],
        ];
    }
    return $addons;
}

function walkin_generate_pin(PDO $pdo): string
{
    $inUse = $pdo->prepare(
        "SELECT 1 FROM orders
         WHERE four_digit_code = ? AND order_status NOT IN ('Completed', 'Cancelled')
         LIMIT 1"
    );
    for ($attempt = 0; $attempt < 100; $attempt++) {
        $pin = str_pad((string) random_int(0, 9999), 4, '0', STR_PAD_LEFT);
        $inUse->execute([$pin]);
        if ($inUse->fetchColumn() === false) {
            return $pin;
        }
    }
    throw new RuntimeException('No free 4-digit handover PIN available.');
}

function walkin_generate_order_code(PDO $pdo): string
{
    $exists = $pdo->prepare('SELECT 1 FROM orders WHERE order_code = ? LIMIT 1');
    for ($attempt = 0; $attempt < 20; $attempt++) {
        $code = 'CL-' . date('ymd') . '-' . strtoupper(bin2hex(random_bytes(3)));
        $exists->execute([$code]);
        if ($exists->fetchColumn() === false) {
            return $code;
        }
    }
    throw new RuntimeException('Unable to generate unique order code.');
}

$data = json_decode((string) file_get_contents('php://input'), true);
if (!is_array($data)) {
    http_response_code(400);
    echo json_encode(['status' => 'error', 'message' => 'Invalid JSON payload.']);
    exit;
}

$rawMethod = strtolower(trim((string) ($data['payment_method'] ?? '')));
$allowedMethods = [
    'cash' => 'Cash',
    'duitnow qr' => 'DuitNow QR',
    'duitnow' => 'DuitNow QR',
];
if (!isset($allowedMethods[$rawMethod])) {
    http_response_code(422);
    echo json_encode(['status' => 'error', 'message' => 'Choose Cash or DuitNow QR.']);
    exit;
}
$paymentMethod = $allowedMethods[$rawMethod];

$items = $data['items'] ?? null;
if (!is_array($items) || count($items) === 0 || count($items) > 50) {
    http_response_code(422);
    echo json_encode(['status' => 'error', 'message' => 'Walk-in ticket must have between 1 and 50 lines.']);
    exit;
}

$lockHeld = false;
$pdo = null;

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

    try {
        $lockStmt = $pdo->query("SELECT GET_LOCK('cravelab_pin', 5)");
        $lockHeld = $lockStmt !== false && (int) $lockStmt->fetchColumn() === 1;
    } catch (Throwable $_) {
        $lockHeld = false;
    }

    $pdo->beginTransaction();

    $menuStmt = $pdo->prepare('SELECT item_id, name, price, is_available FROM menu_items WHERE item_id = ? FOR UPDATE');
    $comboByIdStmt = $pdo->prepare('SELECT combo_id, name, combo_price, is_active FROM combos WHERE combo_id = ? FOR UPDATE');
    $comboByNameStmt = $pdo->prepare('SELECT combo_id, name, combo_price, is_active FROM combos WHERE name = ? LIMIT 1 FOR UPDATE');
    $comboPartsStmt = $pdo->prepare(
        'SELECT ci.item_id, ci.quantity, mi.name, mi.is_available
         FROM combo_items ci
         INNER JOIN menu_items mi ON mi.item_id = ci.item_id
         WHERE ci.combo_id = ?'
    );

    $lines = [];
    $subtotalCents = 0;

    foreach ($items as $item) {
        if (!is_array($item)) {
            throw new WalkInOrderException('Invalid order line item.', 422);
        }

        $qty = (int) ($item['qty'] ?? $item['quantity'] ?? 0);
        if ($qty < 1 || $qty > 50) {
            throw new WalkInOrderException('Each item quantity must be between 1 and 50.', 422);
        }

        $isCombo = !empty($item['is_combo']) || !empty($item['combo_id']);
        $addons = walkin_fetch_addons($pdo, $item);

        if ($isCombo) {
            $comboIdInput = (int) ($item['combo_id'] ?? 0);
            $comboNameInput = trim((string) ($item['name'] ?? ''));

            if ($comboIdInput > 0) {
                $comboByIdStmt->execute([$comboIdInput]);
                $comboRow = $comboByIdStmt->fetch(PDO::FETCH_ASSOC);
            } elseif ($comboNameInput !== '') {
                $comboByNameStmt->execute([$comboNameInput]);
                $comboRow = $comboByNameStmt->fetch(PDO::FETCH_ASSOC);
            } else {
                throw new WalkInOrderException('Missing combo identifier.', 422);
            }

            if (!$comboRow || !(int) $comboRow['is_active']) {
                throw new WalkInOrderException('A selected combo is no longer available.', 409);
            }

            $comboId = (int) $comboRow['combo_id'];
            $comboPartsStmt->execute([$comboId]);
            $components = $comboPartsStmt->fetchAll(PDO::FETCH_ASSOC);
            $soldOut = array_filter($components, static fn(array $c): bool => !(int) $c['is_available']);
            if (!$components || $soldOut) {
                throw new WalkInOrderException('Combo "' . $comboRow['name'] . '" contains a sold-out item.', 409);
            }

            $dbNamesById = [];
            foreach ($components as $comp) {
                $dbNamesById[(int) $comp['item_id']] = (string) $comp['name'];
            }

            // Format addons_json so list.php displays both combo components and add-ons
            $addonsPayload = [];
            $sentComboItems = is_array($item['combo_items'] ?? null) ? $item['combo_items'] : [];
            if ($sentComboItems) {
                foreach ($sentComboItems as $ci) {
                    if (!is_array($ci)) {
                        continue;
                    }
                    $ciId = (int) ($ci['item_id'] ?? 0);
                    $ciQty = max(1, (int) ($ci['qty'] ?? 1));
                    $ciName = $dbNamesById[$ciId] ?? trim((string) ($ci['name'] ?? 'Item'));
                    $ciCustom = trim((string) preg_replace('/[\r\n\t]+/', ' ', (string) ($ci['customisation'] ?? '')));
                    $label = $ciQty . 'x ' . $ciName;
                    if ($ciCustom !== '') {
                        $label .= ' (' . walkin_truncate($ciCustom, 120) . ')';
                    }
                    $addonsPayload[] = ['component' => $label];
                }
            } else {
                foreach ($components as $comp) {
                    $addonsPayload[] = [
                        'component' => (int) $comp['quantity'] . 'x ' . (string) $comp['name'],
                    ];
                }
            }
            foreach ($addons as $addon) {
                $addonsPayload[] = $addon;
            }

            $unitPriceCents = walkin_cents($comboRow['combo_price']);
            foreach ($addons as $addon) {
                $unitPriceCents += walkin_cents($addon['price']);
            }

            $lines[] = [
                'item_id' => null,
                'combo_id' => $comboId,
                'name' => walkin_truncate((string) $comboRow['name'], 120),
                'sweetness' => null,
                'ice_level' => null,
                'addons_json' => $addonsPayload ? (json_encode($addonsPayload, JSON_UNESCAPED_UNICODE) ?: '[]') : null,
                'quantity' => $qty,
                'unit_price_cents' => $unitPriceCents,
                'line_total_cents' => $unitPriceCents * $qty,
            ];
        } else {
            $itemId = (int) ($item['item_id'] ?? 0);
            if ($itemId <= 0) {
                throw new WalkInOrderException('Missing menu item ID.', 422);
            }

            $menuStmt->execute([$itemId]);
            $menuRow = $menuStmt->fetch(PDO::FETCH_ASSOC);
            if (!$menuRow || !(int) $menuRow['is_available']) {
                throw new WalkInOrderException('A selected menu item is sold out or unavailable.', 409);
            }

            $unitPriceCents = walkin_cents($menuRow['price']);
            foreach ($addons as $addon) {
                $unitPriceCents += walkin_cents($addon['price']);
            }

            $lines[] = [
                'item_id' => $itemId,
                'combo_id' => null,
                'name' => walkin_truncate((string) $menuRow['name'], 120),
                'sweetness' => walkin_option_text($item['sweetness'] ?? null, 10),
                'ice_level' => walkin_option_text($item['ice_level'] ?? null, 20),
                'addons_json' => $addons ? (json_encode($addons, JSON_UNESCAPED_UNICODE) ?: '[]') : null,
                'quantity' => $qty,
                'unit_price_cents' => $unitPriceCents,
                'line_total_cents' => $unitPriceCents * $qty,
            ];
        }

        $subtotalCents += $unitPriceCents * $qty;
    }

    $orderCode = walkin_generate_order_code($pdo);
    $pin = walkin_generate_pin($pdo);
    $amountStr = walkin_cents_str($subtotalCents);

    $orderStmt = $pdo->prepare(
        "INSERT INTO orders (
            order_code, user_id, order_source, fulfillment_method, scheduled_time,
            drop_off_location, subtotal, discount_amount, delivery_fee, credit_used,
            total_amount, payment_method, payment_status, order_status, four_digit_code
        ) VALUES (
            ?, NULL, 'walkin', 'pickup', 'ASAP',
            NULL, ?, 0.00, 0.00, 0.00,
            ?, ?, 'paid', 'Preparing', ?
        )"
    );
    $orderStmt->execute([
        $orderCode,
        $amountStr,
        $amountStr,
        $paymentMethod,
        $pin,
    ]);
    $orderId = (int) $pdo->lastInsertId();

    $lineStmt = $pdo->prepare(
        'INSERT INTO order_items (
            order_id, item_id, combo_id, item_name_snapshot, sweetness,
            ice_level, addons_json, quantity, unit_price, line_total
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)'
    );
    foreach ($lines as $line) {
        $lineStmt->execute([
            $orderId,
            $line['item_id'],
            $line['combo_id'],
            $line['name'],
            $line['sweetness'],
            $line['ice_level'],
            $line['addons_json'],
            $line['quantity'],
            walkin_cents_str($line['unit_price_cents']),
            walkin_cents_str($line['line_total_cents']),
        ]);
    }

    $pdo->commit();

    if ($lockHeld) {
        try {
            $pdo->query("SELECT RELEASE_LOCK('cravelab_pin')");
        } catch (Throwable $_) {
        }
        $lockHeld = false;
    }

    http_response_code(201);
    echo json_encode([
        'status' => 'ok',
        'success' => true,
        'order_id' => $orderId,
        'order_code' => $orderCode,
        'pin_code' => $pin,
        'handover_pin' => $pin,
        'order_source' => 'walkin',
        'order_status' => 'Preparing',
        'payment_status' => 'paid',
        'payment_method' => $paymentMethod,
        'subtotal' => round($subtotalCents / 100, 2),
        'total_amount' => round($subtotalCents / 100, 2),
    ], JSON_UNESCAPED_UNICODE);
} catch (WalkInOrderException $e) {
    if ($pdo instanceof PDO && $pdo->inTransaction()) {
        $pdo->rollBack();
    }
    if ($pdo instanceof PDO && $lockHeld) {
        try {
            $pdo->query("SELECT RELEASE_LOCK('cravelab_pin')");
        } catch (Throwable $_) {
        }
    }
    http_response_code($e->httpStatus);
    echo json_encode([
        'status' => 'error',
        'message' => $e->getMessage(),
    ]);
} catch (Throwable $e) {
    if ($pdo instanceof PDO && $pdo->inTransaction()) {
        $pdo->rollBack();
    }
    if ($pdo instanceof PDO && $lockHeld) {
        try {
            $pdo->query("SELECT RELEASE_LOCK('cravelab_pin')");
        } catch (Throwable $_) {
        }
    }
    error_log('[CraveLab create_walkin] ' . $e->getMessage());
    http_response_code(500);
    echo json_encode([
        'status' => 'error',
        'message' => 'Failed to save walk-in order.',
        // TEMPORARY for debugging only — uncomment if a 500 appears, then comment back out
        // 'detail' => $e->getMessage(),
    ]);
}