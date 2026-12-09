<?php
session_start();

function requireAuth(array $allowedRoles = []): array
{
    if (!isset($_SESSION['user_id'], $_SESSION['role'], $_SESSION['last_activity'])) {
        http_response_code(401);
        echo json_encode(['error' => 'Unauthenticated. Please log in.']);
        exit();
    }

    // FR-AUTH-11: 15 min timeout for Staff/Admin/Runner, 30 min for Customer
    $timeout = ($_SESSION['role'] === 'customer') ? 1800 : 900;
    if (time() - $_SESSION['last_activity'] > $timeout) {
        session_unset();
        session_destroy();
        http_response_code(401);
        echo json_encode(['error' => 'Session expired due to inactivity.']);
        exit();
    }
    $_SESSION['last_activity'] = time();

    // FR-AUTHZ-02: Server-side Role-Based Access Control
    if (!empty($allowedRoles) && !in_array($_SESSION['role'], $allowedRoles, true)) {
        http_response_code(403);
        echo json_encode(['error' => 'Forbidden: insufficient permissions.']);
        exit();
    }

    return [
        'user_id' => $_SESSION['user_id'],
        'role'    => $_SESSION['role']
    ];
}
