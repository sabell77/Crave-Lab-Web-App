-- ===================================================
-- Demo data for testing the Member dahsboard
-- ===================================================

USE cravelab_db;

SET
    @uid = (
        SELECT user_id
        FROM users
        WHERE
            email = '106646@siswa.unimas.my'
        LIMIT 1
    );

UPDATE users
SET
    referral_code = COALESCE(referral_code, 'CRAVE-VIC106')
WHERE
    user_id = @uid;

-- Welcome voucher (one per account)
INSERT IGNORE INTO
    vouchers (
        user_id,
        voucher_type,
        discount_percent,
        status
    )
VALUES (
        @uid,
        'welcome',
        20,
        'available'
    );

-- Demo orders matching Member 1's schema.sql columns
INSERT IGNORE INTO
    orders (
        user_id,
        order_code,
        order_source,
        fulfillment_method,
        scheduled_time,
        drop_off_location,
        subtotal,
        discount_amount,
        delivery_fee,
        credit_used,
        total_amount,
        payment_method,
        payment_status,
        order_status,
        four_digit_code,
        created_at
    )
VALUES (
        @uid,
        'CL-8801',
        'online',
        'pickup',
        'ASAP',
        NULL,
        34.00,
        0.00,
        0.00,
        0.00,
        34.00,
        'TNG eWallet',
        'paid',
        'Completed',
        '4812',
        '2026-11-20 03:10:00'
    ),
    (
        @uid,
        'CL-8820',
        'online',
        'delivery',
        'ASAP',
        'Main Library Lobby (CAIS)',
        21.00,
        0.00,
        2.00,
        0.00,
        23.00,
        'DuitNow QR',
        'paid',
        'Completed',
        '9034',
        '2026-11-28 06:45:00'
    ),
    (
        @uid,
        'CL-8842',
        'online',
        'pickup',
        'ASAP',
        NULL,
        34.00,
        0.00,
        0.00,
        0.00,
        34.00,
        'FPX',
        'paid',
        'Preparing',
        '1756',
        '2026-12-06 05:06:00'
    );

SET
    @o1 = (
        SELECT order_id
        FROM orders
        WHERE
            order_code = 'CL-8801'
            AND user_id = @uid
        LIMIT 1
    );

SET
    @o2 = (
        SELECT order_id
        FROM orders
        WHERE
            order_code = 'CL-8820'
            AND user_id = @uid
        LIMIT 1
    );

SET
    @o3 = (
        SELECT order_id
        FROM orders
        WHERE
            order_code = 'CL-8842'
            AND user_id = @uid
        LIMIT 1
    );

INSERT INTO
    order_items (
        order_id,
        item_id,
        combo_id,
        item_name_snapshot,
        sweetness,
        ice_level,
        addons_json,
        quantity,
        unit_price,
        line_total
    )
VALUES (
        @o1,
        8,
        NULL,
        'Iced Matcha Latte',
        '50%',
        'Normal Ice',
        '["Pearl / Boba"]',
        1,
        12.50,
        12.50
    ),
    (
        @o1,
        1,
        NULL,
        'Americano',
        '100%',
        'N/A',
        NULL,
        1,
        7.00,
        7.00
    ),
    (
        @o1,
        13,
        NULL,
        'Brown Sugar Milk Tea',
        '50%',
        'Normal Ice',
        '["Pearl / Boba"]',
        1,
        12.50,
        12.50
    ),
    (
        @o2,
        NULL,
        3,
        'Deluxe Combo',
        '100%',
        'Normal Ice',
        NULL,
        1,
        21.00,
        21.00
    ),
    (
        @o3,
        8,
        NULL,
        'Iced Matcha Latte',
        '50%',
        'Normal Ice',
        '["Pearl / Boba"]',
        1,
        12.50,
        12.50
    ),
    (
        @o3,
        1,
        NULL,
        'Americano',
        '100%',
        'N/A',
        NULL,
        1,
        7.00,
        7.00
    ),
    (
        @o3,
        13,
        NULL,
        'Brown Sugar Milk Tea',
        '50%',
        'Normal Ice',
        '["Pearl / Boba"]',
        1,
        12.50,
        12.50
    );

-- Stamps: RM34.00 -> 3 stamps, RM21.00 -> 2 stamps (= 5 stamps)
INSERT IGNORE INTO
    stamp_ledger (
        user_id,
        order_id,
        entry_type,
        stamps,
        note,
        created_at
    )
VALUES (
        @uid,
        @o1,
        'earn',
        3,
        'Order completed',
        '2026-11-20 04:00:00'
    ),
    (
        @uid,
        @o2,
        'earn',
        2,
        'Order completed',
        '2026-11-28 07:30:00'
    );