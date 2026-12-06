<?php
define('DB_HOST', '127.0.0.1');
define('DB_NAME', 'cravelab_db');
define('DB_USER', 'root');
define('DB_PASS', '');

// App Settings
define('APP_TIMEZONE', 'Asia/Kuala_Lumpur'); // UTC+8 (FR-DATA-10)
define('FRONTEND_URL', 'http://localhost:5000');

// Payment Gateway & SMTP Placeholders (Section 5.3)
define('PAYMENT_WEBHOOK_SECRET', 'your_sandbox_secret');
define('SMTP_HOST', 'smtp.gmail.com');
define('SMTP_USER', 'your_email@gmail.com');
define('SMTP_PASS', 'your_app_password');