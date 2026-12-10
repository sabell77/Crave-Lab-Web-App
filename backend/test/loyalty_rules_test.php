<?php

declare(strict_types=1);

require_once __DIR__ . '/../lib/loyalty_rules.php';
require_once __DIR__ . '/../lib/profile_rules.php';

$passed = 0;
$failed = 0;

function check(string $name, $expected, $actual): void
{
    global $passed, $failed;
    if ($expected === $actual) {
        $passed++;
        echo "  PASS  $name\n";
    } else {
        $failed++;
        echo "  FAIL  $name\n        expected: " . var_export($expected, true) . "\n actual:    " . var_export($actual, true) . "\n";
    }
}

echo "Stamps (1 per full RM10.00)\n";
check('RM0 gives 0 stamps', 0, stamps_for_amount_cents(0));
check('RM9.99 gives 0 stamps', 0, stamps_for_amount_cents(999));
check('RM10.00 gives 1 stamp', 1, stamps_for_amount_cents(1000));
check('RM31.00 gives 3 stamps', 3, stamps_for_amount_cents(3100));
check('RM34.00 gives 3 stamps', 3, stamps_for_amount_cents(3400));
check('RM100.00 gives 10 stamps', 10, stamps_for_amount_cents(10000));
check('negative amount gives 0 stamps', 0, stamps_for_amount_cents(-500));

echo "\nWelcome voucher (20%)\n";
check('20% of RM34.00 is RM6.80', 680, welcome_discount_cents(3400));
check('20% of RM10.50 is RM2.10', 210, welcome_discount_cents(1050));
check('20% of 1 sen rounds to 0', 0, welcome_discount_cents(1));
check('20% oof RM0 is 0', 0, welcome_discount_cents(0));

echo "\nNext reward\n";
$n0 = next_reward(0);
check('0 stamps: next is 5', 5, $n0['stamps']);
check('0 stamps: 5 more needed', 5, $n0['stamps_needed']);
check('4 stamps: 1 more needed', 1, next_reward(4)['stamps_needed']);
check('5 stamps: next is 10', 10, next_reward(5)['stamps']);
check('7 stamps: 3 more needed', 3, next_reward(7)['stamps_needed']);
check('10 stamps: next is 15', 15, next_reward(10)['stamps']);
check('14 stamps: 1 more needed', 1, next_reward(14)['stamps_needed']);
check('15 stamps: nothing left to reach', null, next_reward(15));
check('20 stamps: nothing left to reach', null, next_reward(20));

echo "\nAffordable tiers\n";
check('4 stamps: none', 0, count(affordable_tiers(4)));
check('5 stamps: one', 1, count(affordable_tiers(5)));
check('10 stamps: two', 2, count(affordable_tiers(10)));
check('15 stamps: three', 3, count(affordable_tiers(15)));

echo "\nReward eligibility\n";
check('topping RM2.00 with 5-stamp reward', true, reward_covers_item(5, 'topping', 200));
check('topping RM2.01 is too expensive', false, reward_covers_item(5, 'topping', 201));
check('a drink cannot use the 5-stamp reward', false, reward_covers_item(5, 'beverage', 200));
check('beverage RM11.00 with 10-stamp reward', true, reward_covers_item(10, 'beverage', 1100));
check('beverage RM12.00 is too expensive', false, reward_covers_item(10, 'beverage', 1200));
check('waffle RM12.00 with the 15-stamp reward', true, reward_covers_item(15, 'waffle', 1200));
check('cake RM12.00 with the 15-stamp reward', true, reward_covers_item(15, 'cake', 1200));
check('brownies is not included', false, reward_covers_item(15, 'brownie', 700));
check('waffle RM13.00 is too expensive', false, reward_covers_item(15, 'waffle', 1300));
check('unknown tier 7 is refused', false, reward_covers_item(7, 'beverage', 500));

echo "\nReversal\n";
check('cancel an order that earned 3 stamps', -3, reversal_stamps(3, 0));
check('cancel an order that earned 3 and spent 5', 2, reversal_stamps(3, 5));
check('cancel an order that only spent 10', 10, reversal_stamps(0, 10));

echo "\nMoney helpers\n";
check("'11.00' to cents", 1100, money_to_cents('11.00'));
check('11.5 to cents', 1150, money_to_cents(11.5));
check("'0.10' to cents", 10, money_to_cents('0.10'));
check('1150 cents to text', '11.50', cents_to_money(1150));
check('o cents to text', '0.00', cents_to_money(0));
check('referral credit is RM3.00', '3.00', cents_to_money(REFERRAL_CREDIT_CENTS));

echo "\nPhone numbers\n";
check('012-345 6789', '+60123456789', normalize_my_phone('012-345 6789'));
check('0123456789', '+60123456789', normalize_my_phone('0123456789'));
check('60123453789', '+60123456789', normalize_my_phone('60123456789'));
check('+60 12-345 6789', '+60123456789', normalize_my_phone('+60 12-345 6789'));
check('011-23456789 (8 digits after 011)', '+601123456789', normalize_my_phone('011-23456789'));
check('too short', null, normalize_my_phone('12345'));
check('landiline 02...', null, normalize_my_phone('0212345678'));
check('Singapore +65', null, normalize_my_phone('+6512345678'));
check('letters', null, normalize_my_phone('abc'));

echo "\nProfile validation\n";
$ok = validate_profile_input(['name' => 'Nurul Izzah', 'phone' => '012-345 6789', 'default_location' => 'Kolej Kenanga']);
check('valid input has no errors', [], $ok['errors']);
check('phone is normalised', '+60123456789', $ok['clean']['phone']);
check('location is kept', 'Kolej Kenanga', $ok['clean']['default_location']);

$spaces = validate_profile_input(['name' => '   Bruce anak Ini ', 'phone' => '0123456789']);
check('extra spaces in the name are collapsed', 'Bruce anak Ini', $spaces['clean']['name']);

$apostrophe = validate_profile_input(['name' => "Dan O'Brien", 'phone' => '0123456789']);
check("apostrophe in a name is allowed", [], $apostrophe['errors']);

$short = validate_profile_input(['name' => 'A', 'phone' => '0123456789']);
check('one-letter name is refused', true, isset($short['errors']['name']));

$digits = validate_profile_input(['name' => 'Bruce123', 'phone' => '0123456789']);
check('digits in a name are refused', true, isset($digits['errors']['name']));

$script = validate_profile_input(['name' => '<script>alert(1)</script>', 'phone' => '0123456789']);
check('HTML in a name is refused', true, isset($script['errors']['name']));

$empty = validate_profile_input(['name' => '', 'phone' => '']);
check('empty name is refused', true, isset($empty['errors']['name']));
check('empty phone is refused', true, isset($empty['errors']['phone']));

$badPhone = validate_profile_input(['name' => 'Bruce', 'phone' => '999']);
check('bad phone is refused', true, isset($badPhone['errors']['phone']));

$noLocation = validate_profile_input(['name' => 'Bruce', 'phone' => '0123456789']);
check('missing location becomes null', null, $noLocation['clean']['default_location']);

$blankLocation = validate_profile_input(['name' => 'Bruce', 'phone' => '0123456789', 'default_location' => '    ']);
check('blank location becomes null', null, $blankLocation['clean']['default_location']);

$longLocation = validate_profile_input(['name' => 'Bruce', 'phone' => '0123456789', 'default_location' => str_repeat('a', 101)]);
check('101-character location is refused', true, isset($longLocation['errors']['default_location']));

$exact = validate_profile_input(['name' => 'Bruce', 'phone' => '0123456789', 'default_location' => str_repeat('a', 100)]);
check('100-character location is allowed', [], $exact['errors']);

echo "\n$passed passed, $failed failed\n";
exit($failed > 0 ? 1 : 0);
