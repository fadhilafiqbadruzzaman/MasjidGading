<?php
if (session_status() === PHP_SESSION_NONE) {
    session_set_cookie_params([
        'lifetime' => 0,
        'path' => '/',
        'httponly' => true,
        'samesite' => 'Lax',
    ]);
    session_start();
}

define('API_BASE_URL', getenv('API_INTERNAL_URL') ?: 'http://api:8000/api');
define('PUBLIC_API_URL', getenv('PUBLIC_API_URL') ?: 'http://localhost:8000/api');
define('PUBLIC_STORAGE_URL', getenv('PUBLIC_STORAGE_URL') ?: 'http://localhost:8000');
define(
    'GOOGLE_CLIENT_ID',
    getenv('GOOGLE_CLIENT_ID') ?: '66065694409-fr67h2ks34maamjvdcbs9tqhf1iabr5f.apps.googleusercontent.com'
);

function current_user(): ?array
{
    return $_SESSION['user'] ?? null;
}

function current_token(): ?string
{
    return $_SESSION['token'] ?? null;
}

function is_valid_phone_08(string $phone): bool
{
    return (bool) preg_match('/^08[0-9]{8,13}$/', trim($phone));
}

function user_needs_profile_completion(?array $user): bool
{
    if (!$user) {
        return false;
    }
    $phone = trim((string) ($user['phone'] ?? ''));
    $address = trim((string) ($user['address'] ?? ''));
    return !is_valid_phone_08($phone) || $address === '';
}

function api_request(string $method, string $path, ?array $body = null, ?string $token = null): array
{
    $url = rtrim(API_BASE_URL, '/') . '/' . ltrim($path, '/');
    $ch = curl_init($url);

    $headers = [
        'Accept: application/json',
        'Content-Type: application/json',
    ];
    if ($token) {
        $headers[] = 'Authorization: Bearer ' . $token;
    }

    curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
    curl_setopt($ch, CURLOPT_TIMEOUT, 15);
    curl_setopt($ch, CURLOPT_CUSTOMREQUEST, strtoupper($method));
    curl_setopt($ch, CURLOPT_HTTPHEADER, $headers);

    if ($body !== null) {
        curl_setopt($ch, CURLOPT_POSTFIELDS, json_encode($body));
    }

    $raw = curl_exec($ch);
    $httpCode = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
    $err = curl_error($ch);
    curl_close($ch);

    if ($raw === false || trim((string) $raw) === '') {
        return [
            'status' => $httpCode ?: 502,
            'success' => false,
            'message' => $err !== ''
                ? 'Gagal terhubung ke API: ' . $err
                : 'API tidak mengembalikan respons (HTTP ' . ($httpCode ?: 0) . ').',
            'data' => null,
        ];
    }

    $decoded = json_decode((string) $raw, true);
    if (!is_array($decoded)) {
        $preview = substr(trim((string) $raw), 0, 180);
        return [
            'status' => $httpCode ?: 500,
            'success' => false,
            'message' => 'Respons API tidak valid (HTTP ' . ($httpCode ?: 0) . ')' . ($preview !== '' ? ': ' . $preview : '.'),
            'data' => null,
        ];
    }

    $decoded['status'] = $httpCode;
    return $decoded;
}

function api_upload_file(string $path, string $fieldName, array $file, ?string $token = null): array
{
    $url = rtrim(API_BASE_URL, '/') . '/' . ltrim($path, '/');
    $ch = curl_init($url);

    $headers = ['Accept: application/json'];
    if ($token) {
        $headers[] = 'Authorization: Bearer ' . $token;
    }

    $cfile = new CURLFile($file['tmp_name'], $file['type'] ?: 'image/jpeg', $file['name'] ?: 'avatar.jpg');
    curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
    curl_setopt($ch, CURLOPT_TIMEOUT, 20);
    curl_setopt($ch, CURLOPT_POST, true);
    curl_setopt($ch, CURLOPT_HTTPHEADER, $headers);
    curl_setopt($ch, CURLOPT_POSTFIELDS, [$fieldName => $cfile]);

    $raw = curl_exec($ch);
    $httpCode = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);

    $decoded = json_decode((string) $raw, true);
    if (!is_array($decoded)) {
        return ['status' => $httpCode ?: 500, 'success' => false, 'message' => 'Gagal mengunggah file.'];
    }
    $decoded['status'] = $httpCode;
    return $decoded;
}

function api_upload_multipart(string $path, array $fields, array $files = [], ?string $token = null): array
{
    $url = rtrim(API_BASE_URL, '/') . '/' . ltrim($path, '/');
    $ch = curl_init($url);

    $headers = ['Accept: application/json'];
    if ($token) {
        $headers[] = 'Authorization: Bearer ' . $token;
    }

    $postFields = $fields;
    foreach ($files as $fieldName => $file) {
        if (!empty($file['tmp_name']) && is_uploaded_file($file['tmp_name'])) {
            $postFields[$fieldName] = new CURLFile(
                $file['tmp_name'],
                $file['type'] ?: 'image/jpeg',
                $file['name'] ?: 'upload.jpg'
            );
        }
    }

    curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
    curl_setopt($ch, CURLOPT_TIMEOUT, 25);
    curl_setopt($ch, CURLOPT_POST, true);
    curl_setopt($ch, CURLOPT_HTTPHEADER, $headers);
    curl_setopt($ch, CURLOPT_POSTFIELDS, $postFields);

    $raw = curl_exec($ch);
    $httpCode = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);

    $decoded = json_decode((string) $raw, true);
    if (!is_array($decoded)) {
        return ['status' => $httpCode ?: 500, 'success' => false, 'message' => 'Gagal mengirim data multipart.'];
    }
    $decoded['status'] = $httpCode;
    return $decoded;
}

function format_rupiah($amount): string
{
    return 'Rp ' . number_format((float) $amount, 0, ',', '.');
}

function storage_url(?string $path): string
{
    $p = trim((string) ($path ?? ''));
    if ($p === '') {
        return '';
    }
    if (preg_match('#^(https?://|data:)#i', $p)) {
        return $p;
    }
    if (strpos($p, '/storage/') === 0) {
        return $p;
    }
    return '/' . ltrim($p, '/');
}

function php_upload_error_message(?array $file, string $label = 'Foto'): ?string
{
    if (!$file || !isset($file['error'])) {
        return null;
    }
    $err = (int) $file['error'];
    if ($err === UPLOAD_ERR_OK || $err === UPLOAD_ERR_NO_FILE) {
        return null;
    }
    if ($err === UPLOAD_ERR_INI_SIZE || $err === UPLOAD_ERR_FORM_SIZE) {
        return "{$label} gagal diunggah: ukuran file terlalu besar (maksimal 15 MB).";
    }
    return "{$label} gagal diunggah (kode error {$err}). Silakan pilih gambar lain.";
}

function e_html($value): string
{
    return htmlspecialchars((string) ($value ?? ''), ENT_QUOTES, 'UTF-8');
}

