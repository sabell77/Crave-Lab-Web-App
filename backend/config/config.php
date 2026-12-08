<?php
// ==========================================================
// CraveLab Private Configuration (Local Development)
// ==========================================================

// 1. Environment & Allowed Frontend Origin (Update on InfinityFree)
define('APP_ENV', 'local');
define('ALLOWED_ORIGIN', 'http://localhost:8080');

// 2. MySQL Database Credentials (XAMPP / Laragon Defaults)
define('DB_HOST', '127.0.0.1');
define('DB_NAME', 'cravelab_db');
define('DB_USER', 'root');
define('DB_PASS', '');
define('DB_CHARSET', 'utf8mb4');

// 3. Security & RBAC Rules (SRS NFR-07 & FR-VER-03)
define('STAFF_SESSION_TIMEOUT', 900); // 15 minutes in seconds
define('MAX_VERIFY_ATTEMPTS', 5);     // Lockout after 5 failed login/PIN tries

// 4. CraveLab Pricing & Loyalty Constants (MYR)
define('DELIVERY_FEE', 2.00);
define('WELCOME_DISCOUNT_RATE', 0.20); // 20% OFF first order
define('REFERRAL_CREDIT_AMOUNT', 3.00);
define('RM_PER_STAMP', 10.00);
