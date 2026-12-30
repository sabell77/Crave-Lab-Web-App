
<?php

require_once __DIR__ . '/../../config/cors.php';
require_once __DIR__ . '/../../config/database.php';

header('Content-Type: application/json; charset=utf-8');

$pdo = Database::getConnection();

function respond(int $code, array $data): void
{
    http_response_code($code);
    echo json_encode($data);
    exit;
}

// Only accept POST requests
if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    respond(405, [
        'status' => 'error',
        'message' => 'Method not allowed.'
    ]);
}

// Accept JSON requests only
if (strtolower(trim(explode(';', $_SERVER['CONTENT_TYPE'] ?? '')[0]))
    !== 'application/json') {
    respond(415, [
        'status' => 'error',
        'message' => 'Content type must be application/json.'
    ]);
}

$data = json_decode(file_get_contents('php://input'), true);

if (!is_array($data)) {
    respond(400, [
        'status' => 'error',
        'message' => 'Invalid request data.'
    ]);
}

// Retrieve registration information
$fullName = trim((string) ($data['full_name'] ?? ''));
$email = strtolower(trim((string) ($data['email'] ?? '')));
$phone = trim((string) ($data['phone_number'] ?? ''));
$password = $data['password'] ?? '';
$pdpaConsent = $data['pdpa_consent'] ?? false;
$referralCode = strtoupper(trim((string) ($data['referral_code'] ?? '')));

// Validate full name
if (mb_strlen($fullName) < 3 || mb_strlen($fullName) > 100
    || preg_match('/[<>\x00-\x1F]/u', $fullName)) {
    respond(400, [
        'status' => 'error',
        'message' => 'Please enter a valid full name.'
    ]);
}

// Validate email
if (!filter_var($email, FILTER_VALIDATE_EMAIL)
    || strlen($email) > 120) {
    respond(400, [
        'status' => 'error',
        'message' => 'Please enter a valid email address.'
    ]);
}

// Validate Malaysian mobile number
if (!preg_match('/^01[0-9]{8,9}$/', $phone)) {
    respond(400, [
        'status' => 'error',
        'message' => 'Please enter a valid mobile number.'
    ]);
}

// Validate password
if (!is_string($password)
    || strlen($password) < 8
    || strlen($password) > 72
    || !preg_match('/[A-Za-z]/', $password)
    || !preg_match('/[0-9]/', $password)) {
    respond(400, [
        'status' => 'error',
        'message' => 'Password must contain at least 8 characters, including a letter and a number.'
    ]);
}

// Validate PDPA consent
if ($pdpaConsent !== true) {
    respond(400, [
        'status' => 'error',
        'message' => 'You must accept the Terms of Use and PDPA consent.'
    ]);
}

try {

    // Check existing email and mobile number
    $stmt = $pdo->prepare(
        'SELECT user_id FROM users
         WHERE email = ? OR phone_number = ?
         LIMIT 1'
    );

    $stmt->execute([$email, $phone]);

    if ($stmt->fetch()) {
        respond(409, [
            'status' => 'error',
            'message' => 'Email or mobile number is already registered.'
        ]);
    }

    // Validate optional referral code
    $referredBy = null;

    if ($referralCode !== '') {

        $stmt = $pdo->prepare(
            "SELECT referral_code FROM users
             WHERE referral_code = ?
             AND role = 'customer'"
        );

        $stmt->execute([$referralCode]);
        $referrer = $stmt->fetch();

        if (!$referrer) {
            respond(400, [
                'status' => 'error',
                'message' => 'Invalid referral code.'
            ]);
        }

        $referredBy = $referrer['referral_code'];
    }

    // Secure password hashing with automatic salt
    $passwordHash = password_hash(
        $password,
        PASSWORD_DEFAULT
    );

    // Generate personal referral code
    $personalReferralCode =
        'CL' . strtoupper(bin2hex(random_bytes(6)));

    // Start database transaction
    $pdo->beginTransaction();

    // Create customer account
    $stmt = $pdo->prepare(
        "INSERT INTO users (
            full_name,
            email,
            phone_number,
            password_hash,
            role,
            referral_code,
            referred_by,
            pdpa_consent
        ) VALUES (?, ?, ?, ?, 'customer', ?, ?, 1)"
    );

    $stmt->execute([
        $fullName,
        $email,
        $phone,
        $passwordHash,
        $personalReferralCode,
        $referredBy
    ]);

    $userId = (int) $pdo->lastInsertId();

    // Create loyalty account with unused welcome voucher
    $stmt = $pdo->prepare(
        'INSERT INTO loyalty_accounts (
            user_id,
            stamp_balance,
            welcome_voucher_used,
            web_credit
        ) VALUES (?, 0, 0, 0.00)'
    );

    $stmt->execute([$userId]);

    $pdo->commit();

    respond(201, [
        'status' => 'ok',
        'message' => 'Registration successful.',
        'user' => [
            'user_id' => $userId,
            'full_name' => $fullName,
            'email' => $email,
            'phone_number' => $phone,
            'role' => 'customer',
            'referral_code' => $personalReferralCode,
            'default_delivery_location' => null
        ],
        'welcome_voucher' => [
            'discount_percentage' => 20,
            'available' => true
        ]
    ]);

} catch (Throwable $e) {

    if ($pdo->inTransaction()) {
        $pdo->rollBack();
    }

    error_log($e->getMessage());

    if ($e instanceof PDOException
        && ($e->errorInfo[1] ?? null) == 1062) {
        respond(409, [
            'status' => 'error',
            'message' => 'Registration conflicts with an existing account. Please try again.'
        ]);
    }

    respond(500, [
        'status' => 'error',
        'message' => 'Registration failed. Please try again.'
    ]);
}
