<?php

declare(strict_types=1);

use PHPMailer\PHPMailer\Exception as PHPMailerException;
use PHPMailer\PHPMailer\PHPMailer;
use PHPMailer\PHPMailer\SMTP;

$phpmailerDir = __DIR__ . '/PHPMailer';
foreach (['Exception.php', 'PHPMailer.php', 'SMTP.php'] as $filename) {
    $file = $phpmailerDir . '/' . $filename;
    if (is_file($file)) {
        require_once $file;
    }
}

function cravelab_load_mail_config(): ?array
{
    $path = __DIR__ . '/../config/mail.php';
    if (!is_file($path)) {
        error_log('[CraveLab receipt] backend/config/mail.php not found.');
        return null;
    }

    $cfg = require $path;
    if (!is_array($cfg)) {
        error_log('[CraveLab receipt] mail.php must return an array.');
        return null;
    }

    foreach (['smtp_host', 'smtp_port', 'smtp_user', 'smtp_pass', 'from_email'] as $key) {
        if (
            !isset($cfg[$key])
            || $cfg[$key] === ''
            || (is_string($cfg[$key]) && strpos($cfg[$key], 'REPLACE_WITH_') === 0)
        ) {
            error_log("[CraveLab receipt] Missing or placeholder mail config key: {$key}");
            return null;
        }
    }

    return $cfg;
}

function cravelab_clean_header_text(string $value): string
{
    return trim(str_replace(["\r", "\n"], ' ', $value));
}

function cravelab_send_email_via_smtp(
    array $config,
    string $toEmail,
    string $toName,
    string $subject,
    string $htmlBody,
    string $textBody,
    bool $debugToLog = false
): array {
    if (!class_exists(PHPMailer::class)) {
        error_log('[CraveLab receipt] PHPMailer files missing in backend/lib/PHPMailer/.');
        return ['sent' => false, 'reason' => 'phpmailer_missing'];
    }

    $mail = new PHPMailer(true);

    try {
        $port = (int) $config['smtp_port'];
        $enc = strtolower(trim((string) ($config['smtp_enc'] ?? ($port === 465 ? 'ssl' : 'tls'))));
        $smtpUser = trim((string) $config['smtp_user']);
        $smtpPass = str_replace(' ', '', trim((string) $config['smtp_pass']));
        $fromEmail = cravelab_clean_header_text((string) ($config['from_email'] ?: $smtpUser));
        $fromName = cravelab_clean_header_text((string) ($config['from_name'] ?? 'CraveLab'));
        $cleanToName = cravelab_clean_header_text($toName) ?: 'Customer';
        $cleanSubject = cravelab_clean_header_text($subject);

        $mail->isSMTP();
        $mail->Host = trim((string) $config['smtp_host']);
        $mail->SMTPAuth = true;
        $mail->Username = $smtpUser;
        $mail->Password = $smtpPass;
        $mail->Port = $port;
        $mail->SMTPSecure = ($enc === 'ssl' || $enc === 'smtps' || $port === 465)
            ? PHPMailer::ENCRYPTION_SMTPS
            : PHPMailer::ENCRYPTION_STARTTLS;
        $mail->Timeout = 10;
        $mail->CharSet = PHPMailer::CHARSET_UTF8;

        if ($debugToLog) {
            $mail->SMTPDebug = SMTP::DEBUG_SERVER;
            $mail->Debugoutput = static function (string $str, int $level): void {
                error_log("[CraveLab PHPMailer:{$level}] " . trim($str));
            };
        } else {
            $mail->SMTPDebug = SMTP::DEBUG_OFF;
        }

        $mail->setFrom($fromEmail, $fromName);
        $mail->addAddress($toEmail, $cleanToName);
        $mail->isHTML(true);
        $mail->Subject = $cleanSubject;
        $mail->Body = $htmlBody;
        $mail->AltBody = $textBody;

        $mail->send();
        return ['sent' => true, 'reason' => 'ok'];
    } catch (PHPMailerException $e) {
        error_log('[CraveLab receipt] SMTP error: ' . $mail->ErrorInfo . ' | ' . $e->getMessage());
        return ['sent' => false, 'reason' => 'smtp_error', 'error' => $mail->ErrorInfo];
    } catch (Throwable $e) {
        error_log('[CraveLab receipt] Unexpected mail error: ' . $e->getMessage());
        return ['sent' => false, 'reason' => 'unexpected_error'];
    }
}

function cravelab_send_order_receipt(PDO $pdo, int $orderId): array
{
    $config = cravelab_load_mail_config();
    if ($config === null) {
        return ['sent' => false, 'reason' => 'not_configured'];
    }

    $orderStmt = $pdo->prepare("
        SELECT o.order_id,
               o.order_code,
               o.order_status,
               o.fulfillment_method,
               o.payment_method,
               o.payment_status,
               o.subtotal,
               o.discount_amount,
               o.delivery_fee,
               o.credit_used,
               o.total_amount,
               o.created_at,
               o.receipt_sent_at,
               u.full_name AS customer_name,
               u.email     AS customer_email
          FROM orders o
          LEFT JOIN users u ON u.user_id = o.user_id
         WHERE o.order_id = :order_id
         LIMIT 1
    ");
    $orderStmt->execute([':order_id' => $orderId]);
    $order = $orderStmt->fetch(PDO::FETCH_ASSOC);

    if (!$order) {
        return ['sent' => false, 'reason' => 'order_not_found'];
    }
    if (!empty($order['receipt_sent_at'])) {
        return ['sent' => false, 'reason' => 'already_sent'];
    }

    $toEmail = trim((string) ($order['customer_email'] ?? ''));
    if ($toEmail === '' || !filter_var($toEmail, FILTER_VALIDATE_EMAIL)) {
        return ['sent' => false, 'reason' => 'no_valid_email'];
    }

    $itemsStmt = $pdo->prepare("
            SELECT item_name_snapshot AS item_name,
                   quantity,
                   unit_price,
                   line_total
              FROM order_items
             WHERE order_id = :order_id
             ORDER BY order_item_id ASC
        ");
        $itemsStmt->execute([':order_id' => $orderId]);
        $items = $itemsStmt->fetchAll(PDO::FETCH_ASSOC);

    $orderCode = (string) ($order['order_code'] ?? $orderId);
    $customerName = (string) ($order['customer_name'] ?? 'Customer');
    $createdAt = (string) ($order['created_at'] ?? '');
    $fulfillment = (string) ($order['fulfillment_method'] ?? '—');
    $payMethod = (string) ($order['payment_method'] ?? '—');
    $payStatus = (string) ($order['payment_status'] ?? '—');
    $subtotal = (float) ($order['subtotal'] ?? 0);
    $discount = (float) ($order['discount_amount'] ?? 0);
    $deliveryFee = (float) ($order['delivery_fee'] ?? 0);
    $creditUsed = (float) ($order['credit_used'] ?? 0);
    $total = (float) ($order['total_amount'] ?? 0);

    $rowsHtml = '';
    $rowsText = '';
    foreach ($items as $item) {
            $name = (string) ($item['item_name'] ?? 'Item');
            $qty = (int) ($item['quantity'] ?? 1);
            $unitPrice = (float) ($item['unit_price'] ?? 0);
            $lineTotal = isset($item['line_total']) && $item['line_total'] !== null
                ? (float) $item['line_total']
                : ($qty * $unitPrice);

        $escName = htmlspecialchars($name, ENT_QUOTES, 'UTF-8');
        $rowsHtml .= '<tr>'
            . '<td style="padding:8px 0;border-bottom:1px solid #eee;">' . $escName . ' &times; ' . $qty . '</td>'
            . '<td style="padding:8px 0;border-bottom:1px solid #eee;text-align:right;white-space:nowrap;">RM '
            . number_format($lineTotal, 2) . '</td>'
            . '</tr>';

        $rowsText .= "- {$name} x{$qty}: RM " . number_format($lineTotal, 2) . "\n";
    }

    if ($rowsHtml === '') {
        $rowsHtml = '<tr><td colspan="2" style="padding:8px 0;color:#6e6259;">Order items recorded in CraveLab.</td></tr>';
        $rowsText = "- (See order details in CraveLab)\n";
    }

    $escCode = htmlspecialchars($orderCode, ENT_QUOTES, 'UTF-8');
    $escCustomer = htmlspecialchars($customerName, ENT_QUOTES, 'UTF-8');
    $escDate = htmlspecialchars($createdAt, ENT_QUOTES, 'UTF-8');
    $escFulfill = htmlspecialchars($fulfillment, ENT_QUOTES, 'UTF-8');
    $escPay = htmlspecialchars("{$payMethod} ({$payStatus})", ENT_QUOTES, 'UTF-8');

    $htmlBody = '<!DOCTYPE html><html><body style="font-family:Arial,sans-serif;background:#fbf7f2;padding:24px;color:#1a120b;">'
        . '<div style="max-width:520px;margin:0 auto;background:#ffffff;border:1px solid #e7dfd5;border-radius:12px;padding:24px;">'
        . '<h2 style="margin:0 0 6px;color:#1a120b;">Crave<span style="color:#e05a1e;">Lab</span> Receipt</h2>'
        . '<p style="margin:0 0 16px;color:#6e6259;font-size:14px;">Hi ' . $escCustomer . ', thank you for your order.</p>'
        . '<p style="margin:0 0 12px;font-size:13px;">'
        . '<strong>Order:</strong> #' . $escCode . '<br>'
        . '<strong>Date:</strong> ' . $escDate . '<br>'
        . '<strong>Fulfillment:</strong> ' . $escFulfill . '<br>'
        . '<strong>Payment:</strong> ' . $escPay
        . '</p>'
        . '<table style="width:100%;border-collapse:collapse;font-size:14px;margin:16px 0;">' . $rowsHtml . '</table>'
        . '<div style="font-size:14px;text-align:right;line-height:1.6;">'
        . 'Subtotal: RM ' . number_format($subtotal, 2) . '<br>'
        . ($discount > 0 ? 'Discount: -RM ' . number_format($discount, 2) . '<br>' : '')
        . ($creditUsed > 0 ? 'Credit Used: -RM ' . number_format($creditUsed, 2) . '<br>' : '')
        . ($deliveryFee > 0 ? 'Delivery Fee: RM ' . number_format($deliveryFee, 2) . '<br>' : '')
        . '<strong style="font-size:16px;color:#e05a1e;">Total: RM ' . number_format($total, 2) . '</strong>'
        . '</div>'
        . '</div></body></html>';

    $textBody = "CraveLab Receipt - Order #{$orderCode}\n"
        . "Hi {$customerName}, thank you for your order.\n\n"
        . "Date: {$createdAt}\n"
        . "Fulfillment: {$fulfillment}\n"
        . "Payment: {$payMethod} ({$payStatus})\n\n"
        . $rowsText . "\n"
        . 'Subtotal: RM ' . number_format($subtotal, 2) . "\n"
        . ($discount > 0 ? 'Discount: -RM ' . number_format($discount, 2) . "\n" : '')
        . ($creditUsed > 0 ? 'Credit Used: -RM ' . number_format($creditUsed, 2) . "\n" : '')
        . ($deliveryFee > 0 ? 'Delivery Fee: RM ' . number_format($deliveryFee, 2) . "\n" : '')
        . 'Total: RM ' . number_format($total, 2) . "\n";

    $subject = "CraveLab Receipt — Order #{$orderCode}";
    $result = cravelab_send_email_via_smtp($config, $toEmail, $customerName, $subject, $htmlBody, $textBody);

    if (!empty($result['sent'])) {
        $mark = $pdo->prepare("
            UPDATE orders
               SET receipt_sent_at = NOW()
             WHERE order_id = :order_id
               AND receipt_sent_at IS NULL
        ");
        $mark->execute([':order_id' => $orderId]);
    }

    return $result;
}