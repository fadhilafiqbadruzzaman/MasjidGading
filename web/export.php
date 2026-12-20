<?php
require_once __DIR__ . '/config.php';

$scope = strtolower(trim($_GET['scope'] ?? 'finance'));
$format = strtolower(trim($_GET['format'] ?? 'pdf'));

if (!in_array($format, ['pdf', 'excel'], true)) {
    http_response_code(400);
    header('Content-Type: text/plain; charset=utf-8');
    echo 'Format export tidak valid. Gunakan pdf atau excel.';
    exit;
}

if ($scope === 'operational') {
    $user = current_user();
    $role = $user['role'] ?? '';
    if (!in_array($role, ['super_admin', 'marbot'], true)) {
        http_response_code(403);
        header('Content-Type: text/plain; charset=utf-8');
        echo 'Akses ditolak. Laporan operasional lengkap hanya untuk pengurus/admin.';
        exit;
    }
    $endpoint = '/reports/export/' . $format;
    $query = [];
} else {
    $endpoint = '/finance/export/' . $format;
    $query = [];
    $type = strtolower(trim($_GET['type'] ?? ''));
    if (in_array($type, ['income', 'expense'], true)) {
        $query['type'] = $type;
    }
    $dateFrom = trim($_GET['date_from'] ?? '');
    if ($dateFrom !== '') {
        $query['date_from'] = $dateFrom;
    }
    $dateTo = trim($_GET['date_to'] ?? '');
    if ($dateTo !== '') {
        $query['date_to'] = $dateTo;
    }
    $q = trim($_GET['q'] ?? '');
    if ($q !== '') {
        $query['q'] = $q;
    }
}

$url = rtrim(API_BASE_URL, '/') . $endpoint;
if (!empty($query)) {
    $url .= '?' . http_build_query($query);
}

$ch = curl_init($url);
$responseHeaders = [];
curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
curl_setopt($ch, CURLOPT_TIMEOUT, 30);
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
        ? 'Gagal mengunduh laporan dari server API: ' . $err
        : 'Gagal menghasilkan laporan (HTTP ' . ($httpCode ?: 502) . ').';
    exit;
}

$defaultMime = $format === 'excel'
    ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
    : 'application/pdf';
$defaultExt = $format === 'excel' ? 'xlsx' : 'pdf';
$defaultFilename = ($scope === 'operational' ? 'MasjidBGC_Laporan_Operasional_' : 'Laporan_Keuangan_MasjidBGC_') . date('Ymd') . '.' . $defaultExt;

header('Content-Type: ' . ($responseHeaders['content-type'] ?? $defaultMime));
header('Content-Disposition: ' . ($responseHeaders['content-disposition'] ?? 'attachment; filename="' . $defaultFilename . '"'));
header('Content-Length: ' . strlen($body));
header('Cache-Control: no-store, no-cache, must-revalidate');
echo $body;
exit;

