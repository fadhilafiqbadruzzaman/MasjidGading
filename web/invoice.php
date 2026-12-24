<?php
require_once __DIR__ . '/config.php';

$orderId = trim($_GET['order_id'] ?? '');
$type = strtolower(trim($_GET['type'] ?? 'auto'));

if ($orderId === '') {
    http_response_code(400);
    header('Content-Type: text/plain; charset=utf-8');
    echo 'Parameter order_id wajib diisi.';
    exit;
}

$upperOid = strtoupper($orderId);
if ($type === 'zakat' || ($type === 'auto' && strpos($upperOid, 'ZKT-') === 0)) {
    $endpoint = '/zakat/' . rawurlencode($orderId) . '/invoice';
} elseif ($type === 'qurban' || ($type === 'auto' && strpos($upperOid, 'QRB-') === 0)) {
    $endpoint = '/qurban/' . rawurlencode($orderId) . '/invoice';
} else {
    $endpoint = '/donations/' . rawurlencode($orderId) . '/invoice';
}

$url = rtrim(API_BASE_URL, '/') . $endpoint;
$ch = curl_init($url);
$responseHeaders = [];
curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
curl_setopt($ch, CURLOPT_TIMEOUT, 20);
curl_setopt($ch, CURLOPT_FOLLOWLOCATION, true);
curl_setopt($ch, CURLOPT_HEADERFUNCTION, function ($curl, $headerLine) use (&$responseHeaders) {
    $len = strlen($headerLine);
    $parts = explode(':', $headerLine, 2);
    if (count($parts) === 2) {
        $responseHeaders[strtolower(trim($parts[0]))] = trim($parts[1]);
    }
    return $len;
});

$token = current_token();
if ($token) {
    curl_setopt($ch, CURLOPT_HTTPHEADER, ['Authorization: Bearer ' . $token]);
}

$body = curl_exec($ch);
$httpCode = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
$err = curl_error($ch);
curl_close($ch);

if ($body === false || $httpCode < 200 || $httpCode >= 300) {
    http_response_code($httpCode ?: 502);
    header('Content-Type: text/plain; charset=utf-8');
    echo $err !== ''
        ? 'Gagal memuat invoice dari server API: ' . $err
        : 'Invoice tidak ditemukan atau gagal dibuat (HTTP ' . ($httpCode ?: 502) . ').';
    exit;
}

$safeFile = preg_replace('/[^A-Za-z0-9._-]/', '_', $orderId);
header('Content-Type: application/pdf');
header('Content-Disposition: inline; filename="Invoice_' . $safeFile . '.pdf"');
header('Content-Length: ' . strlen($body));
header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');
header('Pragma: no-cache');
echo $body;
exit;

