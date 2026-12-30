
<?php

require_once __DIR__ . '/../../config/cors.php';
require_once __DIR__ . '/../../config/database.php';

$pdo = Database::getConnection();

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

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

function respond(int $code, array $data): void
{
    http_response_code($code);
    echo json_encode($data);
    exit;
}

// Accept POST requests only
if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    respond(405, [
        'status' => 'error',
        'message' => 'Method not allowed.'
    ]);
}

// Accept JSON requests only
if (strtolower(trim(explode(
    ';',
    $_SERVER['CONTENT_TYPE'] ?? ''
)[0])) !== 'application/json') {
    respond(415, [
        'status' => 'error',
        'message' => 'Content type must be application/json.'
    ]);
}

$data = json_decode(
    file_get_contents('php://input'),
    true
);

if (!is_array($data)) {
    respond(400, [
        'status' => 'error',
        'message' => 'Invalid request data.'
    ]);
}

$email = $data['email'] ?? '';
$password = $data['password'] ?? '';

if (!is_string($email) || !is_string($password)) {
    respond(400, [
        'status' => 'error',
        'message' => 'Invalid login details.'
    ]);
}

$email = strtolower(trim($email));

// Validate email and password
if (
    !filter_var($email, FILTER_VALIDATE_EMAIL)
    || strlen($email) > 120
    || $password === ''
    || strlen($password) > 72
) {

    respond(400, [
        'status' => 'error',
        'message' => 'Please enter a valid email and password.'
    ]);
}

try {

    $pdo->beginTransaction();

    // Find user and lock row during login processing
    $stmt = $pdo->prepare(
        'SELECT *,
            (locked_until > NOW()) AS is_locked
         FROM users
         WHERE email = ?
         LIMIT 1
         FOR UPDATE'
    );

    $stmt->execute([$email]);

    $user = $stmt->fetch(PDO::FETCH_ASSOC);

    if (!$user) {
        $pdo->rollBack();

        respond(401, [
            'status' => 'error',
            'message' => 'Invalid email or password.'
        ]);
    }

    // Check account lockout
    if ((int) $user['is_locked'] === 1) {

        $pdo->rollBack();

        respond(423, [
            'status' => 'error',
            'message' => 'Account temporarily locked. Please try again later.'
        ]);
    }

    $attempts = (int) $user['failed_login_attempts'];

    // Reset expired lockout
    if ($user['locked_until'] !== null) {
        $attempts = 0;
    }

    // Verify password
    if (!password_verify(
        $password,
        $user['password_hash']
    )) {

        $attempts++;

        // Lock account after five failed attempts
        if ($attempts >= 5) {

            $stmt = $pdo->prepare(
                'UPDATE users
                 SET failed_login_attempts = ?,
                     locked_until = DATE_ADD(
                         NOW(), INTERVAL 15 MINUTE
                     )
                 WHERE user_id = ?'
            );

            $stmt->execute([
                $attempts,
                $user['user_id']
            ]);

            $pdo->commit();

            respond(423, [
                'status' => 'error',
                'message' => 'Too many failed attempts. Account locked for 15 minutes.'
            ]);
        }

        $stmt = $pdo->prepare(
            'UPDATE users
             SET failed_login_attempts = ?,
                 locked_until = NULL
             WHERE user_id = ?'
        );

        $stmt->execute([
            $attempts,
            $user['user_id']
        ]);

        $pdo->commit();

        respond(401, [
            'status' => 'error',
            'message' => 'Invalid email or password.'
        ]);
    }

    // Reset failed attempts after successful login
    $stmt = $pdo->prepare(
        'UPDATE users
         SET failed_login_attempts = 0,
             locked_until = NULL
         WHERE user_id = ?'
    );

    $stmt->execute([$user['user_id']]);

    // Upgrade password hash if necessary
    if (password_needs_rehash(
        $user['password_hash'],
        PASSWORD_DEFAULT
    )) {
        $stmt = $pdo->prepare(
            'UPDATE users
             SET password_hash = ?
             WHERE user_id = ?'
        );

        $stmt->execute([
            password_hash($password, PASSWORD_DEFAULT),
            $user['user_id']
        ]);
    }

    $pdo->commit();

    // Prevent session fixation
    session_regenerate_id(true);

    // Create authenticated session
    $_SESSION['user_id'] = (int) $user['user_id'];
    $_SESSION['role'] = $user['role'];
    $_SESSION['last_activity'] = time();

    respond(200, [
        'status' => 'ok',
        'message' => 'Login successful.',
        'user' => [
            'user_id' => (int) $user['user_id'],
            'full_name' => $user['full_name'],
            'email' => $user['email'],
            'phone_number' => $user['phone_number'],
            'role' => $user['role'],
            'referral_code' => $user['referral_code'],
            'default_delivery_location' =>
            $user['default_delivery_location']
        ]
    ]);
} catch (Throwable $e) {

    if ($pdo->inTransaction()) {
        $pdo->rollBack();
    }

    error_log($e->getMessage());

    respond(500, [
        'status' => 'error',
        'message' => 'Login failed. Please try again.'
    ]);
}
