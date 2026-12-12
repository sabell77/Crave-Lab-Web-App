<?php

declare(strict_types=1);

function normalize_my_phone(string $input): ?string
{
    $digits = preg_replace('/[\s\-()]/', '', trim($input));
    if ($digits === null || $digits === '') {
        return null;
    }
    if (!preg_match('/^(?:\+?60|0)1[0-9]{8,9}$/', $digits)) {
        return null;
    }
    if (strpos($digits, '+60') === 0) {
        return $digits;
    }
    if (strpos($digits, '60') === 0) {
        return '+' . $digits;
    }
    return '+60' . substr($digits, 1);
}

function validate_profile_input(array $input): array
{
    $errors = [];
    $clean = [];

    $name = trim((string) ($input['name'] ?? ''));
    $name = preg_replace('/\s+/', ' ', $name) ?? '';
    $length = function_exists('mb_strlen') ? mb_strlen($name) : strlen($name);
    if ($name === '') {
        $errors['name'] = 'Please enter your name.';
    } elseif ($length < 2 || $length > 80) {
        $error['name'] = 'Name must be 2 to 80 characters.';
    } elseif (!preg_match("/^[\\p{L}][\\p{L}\\p{M}\\s.'\\x{2019}-]*$/u", $name)) {
        $errors['name'] = 'Name can only contains letters, spaces and . \' -';
    } else {
        $clean['name'] = $name;
    }

    $phoneRaw = (string) ($input['phone'] ?? '');
    $phone = normalize_my_phone($phoneRaw);
    if (trim($phoneRaw) === '') {
        $errors['phone'] = 'Please enter your mobile number.';
    } elseif ($phone === null) {
        $errors['phone'] = 'Enter a valid Malaysian mobile number, e.g. 012-3456789.';
    } else {
        $clean['phone'] = $phone;
    }

    $location = $input['default_location'] ?? null;
    if ($location === null || trim((string) $location) === '') {
        $clean['default_location'] = null;
    } else {
        $location = trim(preg_replace('/[\x00-\x1F\x7F]/u', '', (string) $location) ?? '');
        $locLength = function_exists('mb_strlen') ? mb_strlen($location) : strlen($location);
        if ($locLength > 100) {
            $errors['default_location'] = 'Location must be 100 characters or fewer.';
        } else {
            $clean['default_location'] = $location;
        }
    }

    return ['clean' => $clean, 'errors' => $errors];
}
