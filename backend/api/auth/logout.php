
<?php

require_once __DIR__ . '/../../config/cors.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

// Only accept POST requests
if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    http_response_code(405);

    echo json_encode([
        'status' => 'error',
        'message' => 'Method not allowed.'
    ]);

    exit;
}

// Require JSON requests
if (strtolower(trim(explode(
    ';', $_SERVER['CONTENT_TYPE'] ?? ''
)[0])) !== 'application/json') {
    http_response_code(415);

    echo json_encode([
        'status' => 'error',
        'message' => 'Content type must be application/json.'
    ]);

    exit;
}

// Start existing session
ini_set('session.use_strict_mode', '1');
ini_set('session.use_only_cookies', '1');

session_set_cookie_params([
    'lifetime' => 0,
    'path' => '/',
    'secure' => !empty($_SERVER['HTTPS'])
        && $_SERVER['HTTPS'] !== 'off',
    'httponly' => true,
    'samesite' => 'Lax'
]);

session_start();

// Clear session variables
$_SESSION = [];

// Remove session cookie
if (ini_get('session.use_cookies')) {
    $params = session_get_cookie_params();

    setcookie(session_name(), '', [
        'expires' => time() - 42000,
        'path' => $params['path'],
        'domain' => $params['domain'],
        'secure' => $params['secure'],
        'httponly' => $params['httponly'],
        'samesite' => 'Lax'
    ]);
}

// Destroy session
session_destroy();

http_response_code(200);

echo json_encode([
    'status' => 'ok',
    'message' => 'Logout successful.'
]);
