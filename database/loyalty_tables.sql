USE cravelab_db;

-- Stamp ledger: the balance is ALWAYS SUM(stamps). Never update a balance column.
CREATE TABLE IF NOT EXISTS stamp_ledger (
  entry_id     BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id      INT NOT NULL,
  order_id     INT NULL,
  entry_type   ENUM('earn','redeem','reversal') NOT NULL,
  stamps       INT NOT NULL COMMENT 'earn > 0, redeem < 0, reversal = net undo',
  reward_tier  TINYINT UNSIGNED NULL COMMENT '5, 10 or 15 when entry_type = redeem',
  note         VARCHAR(120) NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (entry_id),
  UNIQUE KEY uq_stamp_order_type (order_id, entry_type),
  KEY idx_stamp_user (user_id, created_at),
  CONSTRAINT fk_stamp_user  FOREIGN KEY (user_id)  REFERENCES users(user_id) ON DELETE CASCADE,
  CONSTRAINT fk_stamp_order FOREIGN KEY (order_id) REFERENCES orders(order_id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Referral links: one row per referred (new) user.
CREATE TABLE IF NOT EXISTS referrals (
  referral_id  INT NOT NULL AUTO_INCREMENT,
  referrer_id  INT NOT NULL,
  referred_id  INT NOT NULL,
  status       ENUM('pending','rewarded','void') NOT NULL DEFAULT 'pending',
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  rewarded_at  DATETIME NULL,
  PRIMARY KEY (referral_id),
  UNIQUE KEY uq_referred (referred_id),
  KEY idx_referrer (referrer_id),
  CONSTRAINT fk_ref_referrer FOREIGN KEY (referrer_id) REFERENCES users(user_id) ON DELETE CASCADE,
  CONSTRAINT fk_ref_referred FOREIGN KEY (referred_id) REFERENCES users(user_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Web credit ledger (RM): balance = SUM(amount).
CREATE TABLE IF NOT EXISTS credit_ledger (
  entry_id     BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id      INT NOT NULL,
  referral_id  INT NULL,
  order_id     INT NULL,
  entry_type   ENUM('referral_earn','spend','reversal') NOT NULL,
  amount       DECIMAL(10,2) NOT NULL COMMENT 'earn > 0, spend < 0',
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (entry_id),
  UNIQUE KEY uq_credit_referral (referral_id, entry_type),
  KEY idx_credit_user (user_id, created_at),
  CONSTRAINT fk_credit_user     FOREIGN KEY (user_id)     REFERENCES users(user_id) ON DELETE CASCADE,
  CONSTRAINT fk_credit_referral FOREIGN KEY (referral_id) REFERENCES referrals(referral_id) ON DELETE SET NULL,
  CONSTRAINT fk_credit_order    FOREIGN KEY (order_id)    REFERENCES orders(order_id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 20% welcome voucher: one per account.
CREATE TABLE IF NOT EXISTS vouchers (
  voucher_id        INT NOT NULL AUTO_INCREMENT,
  user_id           INT NOT NULL,
  voucher_type      ENUM('welcome') NOT NULL DEFAULT 'welcome',
  discount_percent  TINYINT UNSIGNED NOT NULL DEFAULT 20,
  status            ENUM('available','used','expired') NOT NULL DEFAULT 'available',
  issued_at         DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  expires_at        DATETIME NULL,
  used_order_id     INT NULL,
  PRIMARY KEY (voucher_id),
  UNIQUE KEY uq_user_voucher (user_id, voucher_type),
  CONSTRAINT fk_voucher_user  FOREIGN KEY (user_id)       REFERENCES users(user_id) ON DELETE CASCADE,
  CONSTRAINT fk_voucher_order FOREIGN KEY (used_order_id) REFERENCES orders(order_id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
