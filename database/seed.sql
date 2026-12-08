USE cravelab_db;

-- 1. Seed Menu Items (All 6 categories + 1 Sold-Out item for UI testing)
INSERT INTO
    menu_items (
        name,
        category,
        temperature,
        price,
        description,
        is_available
    )
VALUES (
        'Iced Spanish Latte',
        'Coffee',
        'Iced',
        11.50,
        'Double shot espresso with velvety condensed milk over ice.',
        1
    ),
    (
        'Hot Americano',
        'Coffee',
        'Hot',
        8.00,
        'Rich single-origin espresso diluted with hot filtered water.',
        1
    ),
    (
        'Uji Matcha Latte',
        'Matcha',
        'Iced',
        13.00,
        'Ceremonial-grade Uji matcha whisked with fresh dairy or oat milk.',
        1
    ),
    (
        'Strawberry Matcha Cloud',
        'Matcha',
        'Iced',
        14.50,
        'House strawberry compote layered with creamy matcha foam.',
        0
    ),
    (
        'Brown Sugar Pearl Milk Tea',
        'Milk Tea',
        'Iced',
        10.90,
        'Roasted Assam black tea with caramelized brown sugar tapioca pearls.',
        1
    ),
    (
        'Burnt Basque Cheesecake',
        'Cakes',
        'N/A',
        14.00,
        'Creamy caramelized crust cheesecake baked fresh daily.',
        1
    ),
    (
        'Fudgy Sea Salt Brownie',
        'Brownies',
        'N/A',
        9.50,
        '70% dark chocolate brownie topped with Maldon sea salt flakes.',
        1
    ),
    (
        'Belgian Crispy Waffle',
        'Waffles',
        'N/A',
        12.00,
        'Golden waffle served with maple syrup and whipped butter.',
        1
    );

-- 2. Seed Paid Add-Ons
INSERT INTO
    addons (name, price, is_available)
VALUES (
        'Extra Espresso Shot',
        2.50,
        1
    ),
    (
        'Brown Sugar Boba Pearls',
        2.00,
        1
    ),
    ('Oat Milk Upgrade', 2.50, 1),
    (
        'Vanilla Bean Ice Cream Scoop',
        3.50,
        1
    );

-- 3. Seed Combo Bundles
INSERT INTO
    combos (
        name,
        description,
        combo_price,
        savings,
        is_active
    )
VALUES (
        'Study Break Combo',
        '1x Iced Spanish Latte + 1x Fudgy Sea Salt Brownie',
        18.50,
        2.50,
        1
    ),
    (
        'Matcha Lover Set',
        '1x Uji Matcha Latte + 1x Burnt Basque Cheesecake',
        24.00,
        3.00,
        1
    );

INSERT INTO
    combo_items (combo_id, item_id, quantity)
VALUES (1, 1, 1),
    (1, 7, 1),
    (2, 3, 1),
    (2, 6, 1);

-- 4. Seed Demo Accounts (Temporary hash replaced automatically when /api/health.php runs)
INSERT INTO
    users (
        full_name,
        email,
        phone_number,
        password_hash,
        role,
        default_delivery_location,
        referral_code,
        pdpa_consent
    )
VALUES (
        'CraveLab Admin',
        'admin@cravelab.my',
        '0123456789',
        'INIT_HASH',
        'admin',
        'Main Outlet Counter',
        'ADMIN01',
        1
    ),
    (
        'Outlet Crew 1',
        'crew@cravelab.my',
        '0123456780',
        'INIT_HASH',
        'crew',
        'Main Outlet Counter',
        'CREW001',
        1
    ),
    (
        'Campus Runner 1',
        'runner@cravelab.my',
        '0123456781',
        'INIT_HASH',
        'runner',
        'Student Pavilion Hub',
        'RUN0001',
        1
    ),
    (
        'Aina Sofea',
        'aina@student.unimas.my',
        '0112233445',
        'INIT_HASH',
        'customer',
        'Kolej Bunga Raya, Block B',
        'AINA2026',
        1
    );

INSERT INTO
    loyalty_accounts (
        user_id,
        stamp_balance,
        welcome_voucher_used,
        web_credit
    )
VALUES (4, 3, 0, 3.00);