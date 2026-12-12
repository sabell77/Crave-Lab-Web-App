<?php
require_once __DIR__ . '/config.php';

$origin = $_SERVER['HTTP_ORIGIN'] ?? '';

header('Vary: Origin');
header('Content-Type: application/json; charset=UTF-8');

if ($origin !== '') {
    $isLocalhost = preg_match('/^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/', $origin) === 1;

    if ($origin !== ALLOWED_ORIGIN && !$isLocalhost) {
        http_response_code(403);

        echo json_encode([
            'status' => 'error',
            'message' => 'Origin not allowed.'
        ]);

        exit;
    }

    header("Access-Control-Allow-Origin: $origin");
    header('Access-Control-Allow-Credentials: true');
}

header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization, X-Requested-With, Accept');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}
