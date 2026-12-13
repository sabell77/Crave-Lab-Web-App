<?php

declare(strict_types=1);

require_once __DIR__ . '/../config/config.php';

function emit_cors_headers(): void
{
    $requestOrigin = $_SERVER['HTTP_ORIGIN'] ?? '';
    if (preg_match('/^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/', $requestOrigin)) {
        $origin = $requestOrigin;
    } elseif (defined('ALLOWED_ORIGIN') && ALLOWED_ORIGIN !== '') {
        $origin = ALLOWED_ORIGIN;
    } else {
        $origin = 'http://localhost:8000';
    }

    header('Access-Control-Allow-Origin: ' . $origin);
    header('Access-Control-Allow-Credentials: true');
    header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
    header('Access-Control-Allow-Headers: Content-Type, Accept, Authorization, X-Requested-With');
}

function send_json(int $status, array $body): void
{
    emit_cors_headers();
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    header('Cache-Control: no-store');
    echo json_encode($body, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

function ok(array $data, int $status = 200): void
{
    send_json($status, ['success' => true, 'data' => $data]);
}

function fail(int $status, string $code, string $message, array $fields = []): void
{
    $error = ['code' => $code, 'message' => $message];
    if (count($fields) > 0) {
        $error['fileds'] = $fields;
    }
    send_json($status, ['success' => false, 'error' => $error]);
}

function require_method(array $allowed): string
{
    emit_cors_headers();
    $method = strtoupper($_SERVER['REQUEST_METHOD'] ?? 'GET');
    if ($method === 'OPTIONS') {
        http_response_code(204);
        exit;
    }
    if (!in_array($method, $allowed, true)) {
        header('Allow: ' . implode(', ', $allowed));
        fail(405, 'method_not_allowed', 'This method is not allowed here.');
    }
    return $method;
}

function read_json_body(): array
{
    $raw = file_get_contents('php://input');
    if ($raw === false || trim($raw) === '') {
        return [];
    }
    $data = json_decode($raw, true);
    if (!is_array($data)) {
        fail(400, 'invalid json', 'Request body must be valid JSON.');
    }
    return $data;
}

function utc_iso(?string $mysqlDatetime): ?string
{
    if ($mysqlDatetime === null || $mysqlDatetime === '') {
        return null;
    }
    $dt = new DateTimeImmutable($mysqlDatetime, new DateTimeZone('UTC'));
    return $dt->format('Y-m-d\TH:i:s\Z');
}

function fail_server_error(Throwable $e): void
{
    error_log('[CraveLab member API] ' . get_class($e) . ': ' . $e->getMessage());
    fail(500, 'server_error', 'Something went wrong. Please try again.');
}