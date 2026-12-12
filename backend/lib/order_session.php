<?php

declare(strict_types=1);

function order_reply(int $code, array $body): void
{
    http_response_code($code);
    header('Cache-Control: no-store');
    echo json_encode($body, JSON_UNESCAPED_UNICODE);
    exit;
}

function order_ok(array $data, int $code = 200): void
{
    order_reply($code, ['status' => 'ok'] + $data);
}

function order_error(int $code, string $message): void
{
    order_reply($code, ['status' => 'error', 'message' => $message]);
}

function require_order_customer(bool $countsAsActivity): int
{
    ini_set('session.use_strict_mode', '1');
    session_set_cookie_params([
        'lifetime' => 0,
        'path' => '/',
        'secure' => !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off',
        'httponly' => true,
        'samesite' => 'Lax',
    ]);
    session_start();

    if (empty($_SESSION['user_id'])) {
        order_error(401, 'Please log in to continue.');
    }
    if (($_SESSION['role'] ?? '') !== 'customer') {
        order_error(403, 'Only registered customers can place orders.');
    }
    // FR-AUTH-11: 30 minutes of inactivity for customers.
    if (time() - (int) ($_SESSION['last_activity'] ?? 0) > 1800) {
        session_unset();
        session_destroy();
        order_error(401, 'Your session expired. Please log in again.');
    }
    if ($countsAsActivity) {
        $_SESSION['last_activity'] = time();
    }
    return (int) $_SESSION['user_id'];
}
