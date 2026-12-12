<?php

declare(strict_types=1);

function smtp_expect($socket, string $code, float $deadline): void
{
    do {
        if (microtime(true) > $deadline) {
            throw new RuntimeException('SMTP timed out.');
        }
        $line = fgets($socket, 515);
        if ($line === false) {
            throw new RuntimeException('SMTP connection lost.');
        }
    } while (isset($line[3]) && $line[3] === '-');

    if (strpos($line, $code) !== 0) {
        throw new RuntimeException('SMTP error: ' . trim($line));
    }
}

function smtp_command($socket, string $command, string $code, float $deadline): void
{
    fwrite($socket, $command . "\r\n");
    smtp_expect($socket, $code, $deadline);
}

function order_email_body(string $name, array $order): string
{
    $text = "Hi $name,\n\nWe have received your payment.\n\n"
        . "Order: {$order['order_code']}\n"
        . "Handover code: {$order['four_digit_code']}\n"
        . 'Method: ' . ($order['fulfillment_method'] === 'delivery'
            ? "Campus delivery to {$order['drop_off_location']}"
            : 'Store pickup') . "\n"
        . "Paid with: {$order['payment_method']} (simulated)\n\n";
    foreach ($order['items'] as $line) {
        $text .= "{$line['quantity']} x {$line['name']}  RM {$line['line_total']}\n";
    }
    return $text . "\nSubtotal: RM {$order['subtotal']}\n"
        . "Discount: RM {$order['discount_amount']}\n"
        . "Delivery fee: RM {$order['delivery_fee']}\n"
        . "Total paid: RM {$order['total_amount']}\n\n"
        . "Show your handover code when you collect your order.\nCraveLab\n";
}

function send_order_confirmation(string $to, string $name, array $order): bool
{
    if (!defined('SMTP_USER') || SMTP_USER === '' || SMTP_USER === 'your_email@gmail.com'
        || SMTP_PASS === 'your_app_password') {
        error_log('[CraveLab mail] SMTP is not configured; email skipped.');
        return false;
    }
    if (!filter_var($to, FILTER_VALIDATE_EMAIL)) {
        return false;
    }

    $socket = null;
    try {
        $deadline = microtime(true) + 8; 
        $socket = @stream_socket_client('tcp://' . SMTP_HOST . ':587', $errno, $error, 5);
        if (!$socket) {
            throw new RuntimeException("SMTP connect failed: $error");
        }
        stream_set_timeout($socket, 5);
        smtp_expect($socket, '220', $deadline);
        smtp_command($socket, 'EHLO localhost', '250', $deadline);
        smtp_command($socket, 'STARTTLS', '220', $deadline);
        if (!stream_socket_enable_crypto($socket, true, STREAM_CRYPTO_METHOD_TLS_CLIENT)) {
            throw new RuntimeException('TLS failed.');
        }
        smtp_command($socket, 'EHLO localhost', '250', $deadline);
        smtp_command($socket, 'AUTH LOGIN', '334', $deadline);
        smtp_command($socket, base64_encode(SMTP_USER), '334', $deadline);
        smtp_command($socket, base64_encode(str_replace(' ', '', SMTP_PASS)), '235', $deadline);
        smtp_command($socket, 'MAIL FROM:<' . SMTP_USER . '>', '250', $deadline);
        smtp_command($socket, "RCPT TO:<$to>", '250', $deadline);
        smtp_command($socket, 'DATA', '354', $deadline);

        $message = 'From: CraveLab <' . SMTP_USER . ">\r\n"
            . "To: <$to>\r\n"
            . "Subject: Your CraveLab order {$order['order_code']}\r\n"
            . 'Date: ' . date(DATE_RFC2822) . "\r\n"
            . "MIME-Version: 1.0\r\n"
            . "Content-Type: text/plain; charset=UTF-8\r\n"
            . "Content-Transfer-Encoding: base64\r\n\r\n"
            . chunk_split(base64_encode(order_email_body($name, $order)));
        smtp_command($socket, $message . '.', '250', $deadline);
        fwrite($socket, "QUIT\r\n");
        return true;
    } catch (Throwable $e) {
        error_log('[CraveLab mail] ' . $e->getMessage());
        return false;
    } finally {
        if (is_resource($socket)) {
            fclose($socket);
        }
    }
}
