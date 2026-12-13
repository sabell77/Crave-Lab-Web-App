<?php

declare(strict_types=1);

require_once __DIR__ . '/http_helpers.php';

function start_session_once(): void
{
    if (session_status() === PHP_SESSION_NONE) {
        session_start();
    }
}

function require_member(): int
{
    start_session_once();

    $userId = $_SESSION['user_id'] ?? null;
    if ($userId === null || !is_numeric($userId) || (int) $userId <= 0) {
        fail(401, 'not_logged_in', 'Please log in to continue.');
    }

    $role = strtolower((string) ($_SESSION['role'] ?? ''));
    if ($role !== 'customer') {
        fail(403, 'forbidden', 'This page is for registered customers only.');
    }

    return (int) $userId;
}

function require_admin(): int
{
    start_session_once();

    $userId = $_SESSION['user_id'] ?? null;
    if ($userId === null || !is_numeric($userId) || (int) $userId <= 0) {
        fail(401, 'not_logged_in', 'Please log in to continue.');
    }

    $role = strtolower((string) ($_SESSION['role'] ?? ''));
    if ($role !== 'admin') {
        fail(403, 'forbidden', 'Admin access is required.');
    }

    return (int) $userId;
}

function get_pdo(): PDO
{
    static $cached = null;
    if ($cached instanceof PDO) {
        return $cached;
    }

    $file = __DIR__ . '/../config/database.php';
    if (!is_file($file)) {
        error_log('[CraveLab member API] config/database.php not found');
        fail(500, 'server_error', 'The server is not set up yet.');
    }

    $returned = require $file;
    if ($returned instanceof PDO) {
        $cached = $returned;
    } elseif (function_exists('db')) {
        $cached = db();
    } elseif (isset($pdo) && $pdo instanceof PDO) {
        $cached = $pdo;
    }

    if (!($cached instanceof PDO)) {
        error_log('[CraveLab member API] could not get a PDO from config/database.php');
        fail(500, 'server_error', 'The server is not set up yet.');
    }

    $cached->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
    $cached->setAttribute(PDO::ATTR_DEFAULT_FETCH_MODE, PDO::FETCH_ASSOC);
    try {
        $cached->exec("SET time_zone = '+00:00'");
    } catch (Throwable $e) {
        // ignore if host restricts session time_zone
    }
    return $cached;
}
