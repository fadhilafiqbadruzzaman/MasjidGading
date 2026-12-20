<?php
require_once __DIR__ . '/config.php';

header('Content-Type: application/json');

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    http_response_code(405);
    echo json_encode(['success' => false, 'message' => 'Method not allowed']);
    exit;
}

$input = json_decode(file_get_contents('php://input'), true);
$idToken = $input['id_token'] ?? null;

if (!$idToken) {
    http_response_code(422);
    echo json_encode(['success' => false, 'message' => 'ID token Google tidak ditemukan.']);
    exit;
}

$res = api_request('POST', '/auth/google', ['id_token' => $idToken]);

if (!empty($res['success']) && !empty($res['data']['token'])) {
    unset($_SESSION['pending_google_link']);
    $_SESSION['token'] = $res['data']['token'];
    $_SESSION['user'] = $res['data']['user'];
    $needsCompletion = !empty($res['data']['needs_profile_completion']) || user_needs_profile_completion($_SESSION['user']);
    echo json_encode([
        'success' => true,
        'message' => $res['message'] ?? 'Login dengan Google berhasil.',
        'redirect' => $needsCompletion ? '/complete_profile.php' : '/index.php',
    ]);
    exit;
}

if (($res['status'] ?? 0) === 409 && ($res['code'] ?? '') === 'ACCOUNT_LINK_REQUIRED' && !empty($res['data']['link_ticket'])) {
    $_SESSION['pending_google_link'] = [
        'link_ticket' => $res['data']['link_ticket'],
        'email' => $res['data']['email'] ?? '',
        'account_name' => $res['data']['account_name'] ?? '',
        'google_name' => $res['data']['google_name'] ?? '',
    ];
    echo json_encode([
        'success' => false,
        'code' => 'ACCOUNT_LINK_REQUIRED',
        'message' => $res['message'] ?? 'Email sudah terdaftar secara manual. Silakan konfirmasi pengaitan akun.',
        'redirect' => '/link_google.php',
    ]);
    exit;
}

http_response_code(($res['status'] ?? 0) >= 400 ? $res['status'] : 401);
echo json_encode([
    'success' => false,
    'message' => $res['message'] ?? 'Login dengan Google gagal.',
]);
