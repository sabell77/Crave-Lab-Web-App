USE cravelab_db;

SET FOREIGN_KEY_CHECKS = 0;
TRUNCATE TABLE order_items;
TRUNCATE TABLE orders;
TRUNCATE TABLE combo_items;
TRUNCATE TABLE combos;
TRUNCATE TABLE addons;
TRUNCATE TABLE menu_items;
TRUNCATE TABLE loyalty_accounts;
TRUNCATE TABLE users;
SET FOREIGN_KEY_CHECKS = 1;

-- 1. Seed Exact 26 Menu Items from Hi-Fi Prototype
INSERT INTO menu_items (item_id, name, category, temperature, price, description, is_available) VALUES
(1,  'Americano', 'Coffee', 'Hot', 7.00, 'Bold double-shot Arabica espresso diluted with hot filtered water.', 1),
(2,  'Café Latte', 'Coffee', 'Hot', 9.00, 'Velvety steamed fresh milk poured over rich signature espresso.', 1),
(3,  'Caramel Macchiato', 'Coffee', 'Hot', 11.00, 'Steamed milk marked with espresso and buttery caramel drizzle.', 1),
(4,  'Iced Americano', 'Coffee', 'Iced', 8.00, 'Crisp chilled espresso over crystal ice for instant study focus.', 1),
(5,  'Iced Latte', 'Coffee', 'Iced', 10.00, 'Smooth chilled fresh milk layered with freshly pulled espresso.', 1),
(6,  'Iced Caramel Macchiato', 'Coffee', 'Iced', 12.00, 'Iced vanilla milk topped with espresso shots and golden caramel.', 1),
(7,  'Hot Matcha Latte', 'Matcha', 'Hot', 10.00, 'Stone-ground ceremonial Uji matcha whisked with warm creamy milk.', 1),
(8,  'Iced Matcha Latte', 'Matcha', 'Iced', 11.00, 'Vibrant Uji matcha layered over cold fresh milk and ice.', 1),
(9,  'Strawberry Matcha', 'Matcha', 'Iced', 13.00, 'House-made strawberry compote, fresh milk, and rich Uji matcha.', 1),
(10, 'Brown Sugar Matcha', 'Matcha', 'Iced', 13.00, 'Caramelised Okinawan brown sugar swirls with earthy iced matcha.', 1),
(11, 'Classic Milk Tea', 'Milk Tea', 'Hot', 8.00, 'Aromatic roasted Assam black tea steeped with creamy milk.', 1),
(12, 'Iced Classic Milk Tea', 'Milk Tea', 'Iced', 9.00, 'Refreshing chilled Assam milk tea brewed daily on campus.', 1),
(13, 'Brown Sugar Milk Tea', 'Milk Tea', 'Iced', 11.00, 'Tiger-striped brown sugar syrup with rich Ceylon milk tea.', 1),
(14, 'Taro Milk Tea', 'Milk Tea', 'Iced', 11.00, 'Creamy, nutty purple taro blended with smooth chilled milk tea.', 1),
(15, 'Chocolate Cake', 'Cakes', 'N/A', 10.00, 'Moist dark cocoa sponge layered with silky chocolate ganache.', 1),
(16, 'Red Velvet Cake', 'Cakes', 'N/A', 11.00, 'Classic crimson velvet crumb topped with tangy cream cheese frosting.', 1),
(17, 'Burnt Cheesecake', 'Cakes', 'N/A', 12.00, 'Caramelised Basque-style cheesecake with a creamy molten centre.', 1),
(18, 'Strawberry Shortcake', 'Cakes', 'N/A', 12.00, 'Light vanilla chiffon with fresh whipped cream and sweet berries.', 1),
(19, 'Classic Chocolate Brownie', 'Brownies', 'N/A', 7.00, 'Fudgy dark chocolate square with a crackly top, served warm.', 1),
(20, 'Walnut Brownie', 'Brownies', 'N/A', 8.00, 'Rich chocolate brownie loaded with toasted California walnuts.', 0),
(21, 'Double Chocolate Brownie', 'Brownies', 'N/A', 9.00, 'Extra-decadent fudge brownie studded with melted chocolate chunks.', 1),
(22, 'Original Butter Waffle', 'Waffles', 'N/A', 8.00, 'Crisp golden Belgian waffle brushed with salted creamery butter.', 1),
(23, 'Chocolate Waffle', 'Waffles', 'N/A', 10.00, 'Freshly pressed waffle drizzled generously with warm Belgian chocolate.', 1),
(24, 'Strawberry Waffle', 'Waffles', 'N/A', 10.00, 'Warm crispy waffle topped with strawberry glaze and fresh slices.', 1),
(25, 'Matcha Waffle', 'Waffles', 'N/A', 11.00, 'Infused Uji matcha batter waffle dusted with sweet snow sugar.', 1),
(26, 'Chocolate Banana Waffle', 'Waffles', 'N/A', 12.00, 'Caramelised banana slices and dark chocolate sauce on crisp waffle.', 1);

-- 2. Seed Exact 6 Paid Add-Ons
INSERT INTO addons (addon_id, name, price, is_available) VALUES
(1, 'Pearl / Boba', 1.50, 1),
(2, 'Whipped Cream', 1.50, 1),
(3, 'Extra Chocolate Sauce', 1.50, 1),
(4, 'Extra Espresso Shot', 2.00, 1),
(5, 'Extra Waffle Topping', 2.00, 1),
(6, 'Ice Cream Scoop', 3.00, 1);

-- 3. Seed Exact 4 Combo Bundles
INSERT INTO combos (combo_id, name, description, combo_price, savings, is_active) VALUES
(1, 'Study Break Pack', '1x Classic Milk Tea (Customisable) + 1x Classic Chocolate Brownie', 13.50, 1.50, 1),
(2, 'Matcha Lover Pack', '1x Iced Matcha Latte (Customisable) + 1x Matcha Waffle', 19.50, 2.50, 1),
(3, 'Deluxe Combo', '1x Iced Caramel Macchiato (Customisable) + 1x Burnt Cheesecake', 21.00, 3.00, 1),
(4, 'Walnut Choco Study Pack', '1x Iced Latte (Customisable) + 1x Walnut Brownie', 16.00, 2.00, 1);

INSERT INTO combo_items (combo_id, item_id, quantity) VALUES
(1, 11, 1), (1, 19, 1),
(2, 8, 1),  (2, 25, 1),
(3, 6, 1),  (3, 17, 1),
(4, 5, 1),  (4, 20, 1);

-- 4. Seed 4 SRS Role Accounts
INSERT INTO users (user_id, full_name, email, phone_number, password_hash, role, default_delivery_location, referral_code, pdpa_consent) VALUES
(1, 'Store Manager (Admin)', 'admin@cravelab.my', '+60 12-345 6789', 'INIT_HASH', 'admin', 'Main Outlet Counter', 'ADMIN01', 1),
(2, 'Outlet Crew #01', 'crew@cravelab.my', '+60 12-345 6780', 'INIT_HASH', 'crew', 'Main Outlet Counter', 'CREW001', 1),
(3, 'Bricolen (Runner)', 'runner@cravelab.my', '+60 12-345 6781', 'INIT_HASH', 'runner', 'Student Centre & Food Court', 'RUN0001', 1),
(4, 'Victoria Natasha', '106646@siswa.unimas.my', '+60 11-2345 6789', 'INIT_HASH', 'customer', 'Main Library Lobby (CAIS)', 'CRAVE-VIC106', 1);

INSERT INTO loyalty_accounts (user_id, stamp_balance, welcome_voucher_used, web_credit) VALUES
(4, 12, 0, 3.00);
