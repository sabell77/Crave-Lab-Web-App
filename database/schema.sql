-- ==========================================================
-- CraveLab Database Schema (Group LG01_G03)
-- ==========================================================

CREATE DATABASE IF NOT EXISTS cravelab_db CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

USE cravelab_db;

SET FOREIGN_KEY_CHECKS = 0;

DROP TABLE IF EXISTS order_items;

DROP TABLE IF EXISTS orders;

DROP TABLE IF EXISTS combo_items;

DROP TABLE IF EXISTS combos;

DROP TABLE IF EXISTS addons;

DROP TABLE IF EXISTS menu_items;

DROP TABLE IF EXISTS loyalty_accounts;

DROP TABLE IF EXISTS users;

SET FOREIGN_KEY_CHECKS = 1;

-- 1. Users (RBAC: Customer, Outlet Crew, Campus Runner, Admin + Login Lockout)
CREATE TABLE users (
    user_id INT AUTO_INCREMENT PRIMARY KEY,
    full_name VARCHAR(100) NOT NULL,
    email VARCHAR(120) NOT NULL UNIQUE,
    phone_number VARCHAR(20) NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    role ENUM(
        'customer',
        'crew',
        'runner',
        'admin'
    ) NOT NULL DEFAULT 'customer',
    default_delivery_location VARCHAR(150) DEFAULT NULL,
    referral_code VARCHAR(20) UNIQUE,
    referred_by VARCHAR(20) DEFAULT NULL,
    pdpa_consent TINYINT(1) NOT NULL DEFAULT 1,
    failed_login_attempts INT NOT NULL DEFAULT 0,
    locked_until DATETIME DEFAULT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) ENGINE = InnoDB;

-- 2. Loyalty Wallets (Stamps, 20% Welcome Voucher, RM3 Referral Web Credit)
CREATE TABLE loyalty_accounts (
    loyalty_id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL UNIQUE,
    stamp_balance INT NOT NULL DEFAULT 0,
    welcome_voucher_used TINYINT(1) NOT NULL DEFAULT 0,
    web_credit DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT fk_loyalty_user FOREIGN KEY (user_id) REFERENCES users (user_id) ON DELETE CASCADE
) ENGINE = InnoDB;

-- 3. Menu Items (Coffee, Matcha, Milk Tea, Cakes, Brownies, Waffles)
CREATE TABLE menu_items (
    item_id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    category ENUM(
        'Coffee',
        'Matcha',
        'Milk Tea',
        'Cakes',
        'Brownies',
        'Waffles'
    ) NOT NULL,
    temperature ENUM('Hot', 'Iced', 'N/A') NOT NULL DEFAULT 'Iced',
    price DECIMAL(10, 2) NOT NULL,
    description TEXT,
    image_url VARCHAR(255) DEFAULT NULL,
    is_available TINYINT(1) NOT NULL DEFAULT 1,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_menu_category (category),
    INDEX idx_menu_available (is_available)
) ENGINE = InnoDB;

-- 4. Paid Add-Ons (Extra Espresso, Boba Pearls, Oat Milk, Ice Cream)
CREATE TABLE addons (
    addon_id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(80) NOT NULL,
    price DECIMAL(10, 2) NOT NULL,
    is_available TINYINT(1) NOT NULL DEFAULT 1
) ENGINE = InnoDB;

-- 5. Combo Bundles
CREATE TABLE combos (
    combo_id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    description TEXT,
    combo_price DECIMAL(10, 2) NOT NULL,
    savings DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
    image_url VARCHAR(255) DEFAULT NULL,
    is_active TINYINT(1) NOT NULL DEFAULT 1
) ENGINE = InnoDB;

CREATE TABLE combo_items (
    combo_item_id INT AUTO_INCREMENT PRIMARY KEY,
    combo_id INT NOT NULL,
    item_id INT NOT NULL,
    quantity INT NOT NULL DEFAULT 1,
    CONSTRAINT fk_combo_items_combo FOREIGN KEY (combo_id) REFERENCES combos (combo_id) ON DELETE CASCADE,
    CONSTRAINT fk_combo_items_menu FOREIGN KEY (item_id) REFERENCES menu_items (item_id) ON DELETE CASCADE
) ENGINE = InnoDB;

-- 6. Orders (Online & Walk-In POS, 4-Digit Handover PIN, Pickup vs Campus Delivery)
CREATE TABLE orders (
    order_id INT AUTO_INCREMENT PRIMARY KEY,
    order_code VARCHAR(20) NOT NULL UNIQUE,
    user_id INT DEFAULT NULL,
    order_source ENUM('online', 'walkin') NOT NULL DEFAULT 'online',
    fulfillment_method ENUM('pickup', 'delivery') NOT NULL DEFAULT 'pickup',
    scheduled_time VARCHAR(50) DEFAULT 'ASAP',
    drop_off_location VARCHAR(150) DEFAULT NULL,
    subtotal DECIMAL(10, 2) NOT NULL,
    discount_amount DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
    delivery_fee DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
    credit_used DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
    total_amount DECIMAL(10, 2) NOT NULL,
    payment_method VARCHAR(50) NOT NULL,
    payment_status ENUM('pending', 'paid', 'failed') NOT NULL DEFAULT 'paid',
    order_status ENUM(
        'Pending Payment',
        'Preparing',
        'Ready for Pickup',
        'Ready for Delivery',
        'Out for Delivery',
        'Completed',
        'Cancelled'
    ) NOT NULL DEFAULT 'Preparing',
    four_digit_code CHAR(4) NOT NULL,
    runner_id INT DEFAULT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_orders_status (order_status),
    INDEX idx_orders_created (created_at),
    CONSTRAINT fk_orders_user FOREIGN KEY (user_id) REFERENCES users (user_id) ON DELETE SET NULL,
    CONSTRAINT fk_orders_runner FOREIGN KEY (runner_id) REFERENCES users (user_id) ON DELETE SET NULL
) ENGINE = InnoDB;

-- 7. Order Line Items (Preserves Sweetness, Ice Level, Add-Ons & Price Snapshot)
CREATE TABLE order_items (
    order_item_id INT AUTO_INCREMENT PRIMARY KEY,
    order_id INT NOT NULL,
    item_id INT DEFAULT NULL,
    combo_id INT DEFAULT NULL,
    item_name_snapshot VARCHAR(120) NOT NULL,
    sweetness VARCHAR(10) DEFAULT '100%',
    ice_level VARCHAR(20) DEFAULT 'Normal Ice',
    addons_json TEXT DEFAULT NULL,
    quantity INT NOT NULL DEFAULT 1,
    unit_price DECIMAL(10, 2) NOT NULL,
    line_total DECIMAL(10, 2) NOT NULL,
    CONSTRAINT fk_order_items_order FOREIGN KEY (order_id) REFERENCES orders (order_id) ON DELETE CASCADE,
    CONSTRAINT fk_order_items_menu FOREIGN KEY (item_id) REFERENCES menu_items (item_id) ON DELETE SET NULL,
    CONSTRAINT fk_order_items_combo FOREIGN KEY (combo_id) REFERENCES combos (combo_id) ON DELETE SET NULL
) ENGINE = InnoDB;