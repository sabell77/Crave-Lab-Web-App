<?php

declare(strict_types=1);

const STAMP_STEP_CENTS = 1000;
const WELCOME_VOUCHER_PERCENT = 20;
const REFERRAL_CREDIT_CENTS = 300;

function money_to_cents($value): int
{
    return (int) round(((float) $value) * 100);
}

function cents_to_money(int $cents): string
{
    return number_format($cents / 100, 2, '.', '');
}

function reward_tiers(): array
{
    return [
        5 => ['stamps' => 5, 'type' => 'topping', 'label' => 'Free topping add-on', 'max_value_cents' => 200],
        10 => ['stamps' => 10, 'type' => 'beverage', 'label' => 'Free beverage', 'max_value_cents' => 1100],
        15 => ['stamps' => 15, 'type' => 'dessert', 'label' => 'Free waffle or cake', 'max_value_cents' => 1200],
    ];
}

function stamps_for_amount_cents(int $amountCents): int
{
    if ($amountCents <= 0) {
        return 0;
    }
    return intdiv($amountCents, STAMP_STEP_CENTS);
}

function welcome_discount_cents(int $subtotalCents): int
{
    if ($subtotalCents <= 0) {
        return 0;
    }
    return (int) round($subtotalCents * WELCOME_VOUCHER_PERCENT / 100);
}

function affordable_tiers(int $balance): array
{
    $result = [];
    foreach (reward_tiers() as $tier) {
        if ($balance >= $tier['stamps']) {
            $result[] = $tier;
        }
    }
    return $result;
}

function next_reward(int $balance): ?array
{
    foreach (reward_tiers() as $tier) {
        if ($balance < $tier['stamps']) {
            return [
                'stamps'        => $tier['stamps'],
                'stamps_needed' => $tier['stamps'] - $balance,
                'label'         => $tier['label'],
            ];
        }
    }
    return null;
}

function reward_covers_item(int $tier, string $itemType, int $priceCents): bool
{
    $tiers = reward_tiers();
    if (!isset($tiers[$tier]) || $priceCents < 0) {
        return false;
    }
    if ($priceCents > $tiers[$tier]['max_value_cents']) {
        return false;
    }
    switch ($tiers[$tier]['type']) {
        case 'topping':
            return $itemType === 'topping';
        case 'beverage':
            return $itemType === 'beverage';
        case 'dessert':
            return $itemType === 'waffle' || $itemType === 'cake'; //not include brownies
        default:
            return false;
    }
}

function reversal_stamps(int $earned, int $redeemed): int
{
    return -$earned + $redeemed;
}
