<?php
require_once __DIR__ . '/config.php';

$user = current_user();
$token = current_token();

if (!$user || !$token) {
    header('Location: /login.php');
    exit;
}

$role = $user['role'] ?? 'jamaah';
$isAdmin = ($role === 'super_admin');
$isMarbot = ($role === 'marbot');

if (!$isAdmin && !$isMarbot) {
    $_SESSION['flash_error'] = 'Halaman Panel Kelola hanya untuk Super Admin atau Marbot.';
    header('Location: /index.php');
    exit;
}

if (($_GET['ajax'] ?? '') === 'logs' && $isAdmin) {
    header('Content-Type: application/json');
    $logsRes = api_request('GET', '/admin/activity-logs', null, $token);
    echo json_encode(['data' => $logsRes['data'] ?? []]);
    exit;
}

if (($_GET['ajax'] ?? '') === 'overview' && $isAdmin) {
    header('Content-Type: application/json');
    $ov = api_request('GET', '/admin/overview', null, $token)['data'] ?? [];
    $fin = api_request('GET', '/finance/live', null, $token)['data'] ?? [];
    $bansosCnt = count(api_request('GET', '/social-programs', null, $token)['data'] ?? []);
    $socialCnt = count(api_request('GET', '/admin/social-applications', null, $token)['data'] ?? []);
    $qurbanCnt = count(api_request('GET', '/qurban/registrations', null, $token)['data'] ?? []);
    $zakatCnt = count(api_request('GET', '/admin/zakat-transactions', null, $token)['data'] ?? []);
    $logsList = api_request('GET', '/admin/activity-logs', null, $token)['data'] ?? [];
    $logsCnt = count($logsList);
    echo json_encode([
        'overview' => $ov,
        'finance' => $fin,
        'extra' => [
            'bansos' => $bansosCnt,
            'social' => $socialCnt,
            'qurban' => $qurbanCnt,
            'zakat' => $zakatCnt,
            'logs' => $logsCnt,
        ],
        'recent_logs' => array_slice($logsList, 0, 5),
    ]);
    exit;
}

$tab = $_GET['tab'] ?? ($isAdmin ? 'overview' : 'tasks');
$flashSuccess = $_SESSION['panel_success'] ?? null;
$flashError = $_SESSION['panel_error'] ?? null;
unset($_SESSION['panel_success'], $_SESSION['panel_error']);

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    if (empty($_POST) && empty($_FILES) && (int) ($_SERVER['CONTENT_LENGTH'] ?? 0) > 0) {
        $_SESSION['panel_error'] = 'Ukuran file unggahan melebihi batas maksimal server (20 MB). Silakan pilih foto yang lebih kecil.';
        header('Location: ' . ($_SERVER['REQUEST_URI'] ?: '/panel.php'));
        exit;
    }
    $action = $_POST['action'] ?? '';

    if ($action === 'update_task_status') {
        $taskId = (int) ($_POST['task_id'] ?? 0);
        $status = $_POST['status'] ?? 'pending';
        $res = api_request('PUT', "/marbot/tasks/{$taskId}/status", ['status' => $status], $token);
        $_SESSION[$res['success'] ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Status tugas diperbarui.';
        header('Location: /panel.php?tab=tasks');
        exit;
    }

    if ($action === 'update_report_status') {
        $reportId = (int) ($_POST['report_id'] ?? 0);
        $status = $_POST['status'] ?? 'open';
        $notes = trim($_POST['notes'] ?? '');
        $afterErr = php_upload_error_message($_FILES['after_photo'] ?? null, 'Foto After');
        if ($afterErr !== null) {
            $_SESSION['panel_error'] = $afterErr;
            header('Location: /panel.php?tab=reports');
            exit;
        }
        $res = api_request('PUT', "/admin/facility-reports/{$reportId}/status", [
            'status' => $status,
            'notes' => $notes !== '' ? $notes : null,
        ], $token);
        if (!empty($res['success']) && !empty($_FILES['after_photo']['tmp_name'])) {
            $upRes = api_upload_multipart("/facility-reports/{$reportId}/photo", ['kind' => 'after'], ['file' => $_FILES['after_photo']], $token);
            if (empty($upRes['success'])) {
                $_SESSION['panel_error'] = 'Status diperbarui, namun Foto After gagal diunggah: ' . ($upRes['message'] ?? 'Format/ukuran tidak didukung.');
                header('Location: /panel.php?tab=reports');
                exit;
            }
        }
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Status laporan diperbarui.';
        header('Location: /panel.php?tab=reports');
        exit;
    }

    if ($action === 'create_task' && $isAdmin) {
        $res = api_request('POST', '/admin/tasks', [
            'title' => trim($_POST['title'] ?? ''),
            'description' => trim($_POST['description'] ?? ''),
            'location' => trim($_POST['location'] ?? ''),
            'priority' => $_POST['priority'] ?? 'medium',
            'assigned_to' => (int) ($_POST['assigned_to'] ?? 0),
            'due_date' => ($_POST['due_date'] ?? '') ?: null,
        ], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Gagal membuat tugas.';
        header('Location: /panel.php?tab=tasks');
        exit;
    }

    if ($action === 'update_task' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('PUT', "/admin/tasks/{$id}", [
            'title' => trim($_POST['title'] ?? ''),
            'description' => trim($_POST['description'] ?? ''),
            'location' => trim($_POST['location'] ?? ''),
            'priority' => $_POST['priority'] ?? 'medium',
            'assigned_to' => (int) ($_POST['assigned_to'] ?? 0),
            'due_date' => ($_POST['due_date'] ?? '') ?: null,
        ], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Tugas diperbarui.';
        header('Location: /panel.php?tab=tasks');
        exit;
    }

    if ($action === 'create_announcement' && $isAdmin) {
        $res = api_request('POST', '/admin/announcements', [
            'title' => trim($_POST['title'] ?? ''),
            'content' => trim($_POST['content'] ?? ''),
            'status' => $_POST['status'] ?? 'published',
            'is_pinned' => !empty($_POST['is_pinned']),
            'expires_at' => trim($_POST['expires_at'] ?? '') ?: null,
        ], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Gagal menyimpan warta.';
        header('Location: /panel.php?tab=announcements');
        exit;
    }

    if ($action === 'update_announcement' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('PUT', "/admin/announcements/{$id}", [
            'title' => trim($_POST['title'] ?? ''),
            'content' => trim($_POST['content'] ?? ''),
            'status' => $_POST['status'] ?? 'published',
            'is_pinned' => !empty($_POST['is_pinned']),
            'expires_at' => trim($_POST['expires_at'] ?? '') ?: null,
        ], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Warta diperbarui.';
        header('Location: /panel.php?tab=announcements');
        exit;
    }

    if ($action === 'delete_announcement' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('DELETE', "/admin/announcements/{$id}", null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Warta dihapus.';
        header('Location: /panel.php?tab=announcements');
        exit;
    }

    if ($action === 'create_event' && $isAdmin) {
        $res = api_request('POST', '/admin/events', [
            'title' => trim($_POST['title'] ?? ''),
            'description' => trim($_POST['description'] ?? ''),
            'location' => trim($_POST['location'] ?? 'Masjid BGC'),
            'event_date' => $_POST['event_date'] ?? date('Y-m-d'),
            'event_time' => ($_POST['event_time'] ?? '08:00') . ':00',
            'organizer' => trim($_POST['organizer'] ?? 'DKM Masjid BGC'),
            'capacity' => ($_POST['capacity'] ?? '') !== '' ? (int) $_POST['capacity'] : null,
            'status' => $_POST['status'] ?? 'planned',
            'is_registration_open' => !empty($_POST['is_registration_open']),
        ], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Kegiatan ditambahkan.';
        header('Location: /panel.php?tab=events');
        exit;
    }

    if ($action === 'update_event' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('PUT', "/admin/events/{$id}", [
            'title' => trim($_POST['title'] ?? ''),
            'description' => trim($_POST['description'] ?? ''),
            'location' => trim($_POST['location'] ?? 'Masjid BGC'),
            'event_date' => $_POST['event_date'] ?? date('Y-m-d'),
            'event_time' => substr((string) ($_POST['event_time'] ?? '08:00'), 0, 5) . ':00',
            'organizer' => trim($_POST['organizer'] ?? 'DKM Masjid BGC'),
            'capacity' => ($_POST['capacity'] ?? '') !== '' ? (int) $_POST['capacity'] : null,
            'status' => $_POST['status'] ?? 'planned',
            'is_registration_open' => !empty($_POST['is_registration_open']),
        ], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Kegiatan diperbarui.';
        header('Location: /panel.php?tab=events');
        exit;
    }

    if ($action === 'update_event_registration_status' && $isAdmin) {
        $regId = (int) ($_POST['reg_id'] ?? 0);
        $evId = (int) ($_POST['event_id'] ?? 0);
        $st = $_POST['status'] ?? 'attended';
        $res = api_request('PUT', "/admin/event-registrations/{$regId}/status", ['status' => $st], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Status pendaftar diperbarui.';
        header('Location: /panel.php?tab=events&participants=' . $evId . '#daftar-pendaftar');
        exit;
    }

    if ($action === 'delete_event_registration' && $isAdmin) {
        $regId = (int) ($_POST['reg_id'] ?? 0);
        $evId = (int) ($_POST['event_id'] ?? 0);
        $res = api_request('DELETE', "/admin/event-registrations/{$regId}", null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Pendaftar dihapus.';
        header('Location: /panel.php?tab=events&participants=' . $evId . '#daftar-pendaftar');
        exit;
    }

    if ($action === 'delete_event' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('DELETE', "/admin/events/{$id}", null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Kegiatan dihapus.';
        header('Location: /panel.php?tab=events');
        exit;
    }

    if ($action === 'update_campaign' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('PUT', "/admin/donation-campaigns/{$id}", [
            'title' => trim($_POST['title'] ?? ''),
            'description' => trim($_POST['description'] ?? ''),
            'target_amount' => (float) ($_POST['target_amount'] ?? 0),
            'start_date' => $_POST['start_date'] ?? date('Y-m-d'),
            'end_date' => ($_POST['end_date'] ?? '') ?: null,
            'status' => $_POST['status'] ?? 'active',
        ], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Kampanye diperbarui.';
        header('Location: /panel.php?tab=campaigns');
        exit;
    }

    if ($action === 'create_campaign' && $isAdmin) {
        $res = api_request('POST', '/admin/donation-campaigns', [
            'title' => trim($_POST['title'] ?? ''),
            'description' => trim($_POST['description'] ?? ''),
            'target_amount' => (float) ($_POST['target_amount'] ?? 0),
            'start_date' => $_POST['start_date'] ?? date('Y-m-d'),
            'end_date' => ($_POST['end_date'] ?? '') ?: null,
            'status' => $_POST['status'] ?? 'active',
        ], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Kampanye dibuat.';
        header('Location: /panel.php?tab=campaigns');
        exit;
    }

    if ($action === 'create_campaign_distribution' && $isAdmin) {
        $res = api_request('POST', '/admin/campaign-distributions', [
            'campaign_id' => (int) ($_POST['campaign_id'] ?? 0),
            'amount_used' => (float) ($_POST['amount_used'] ?? 0),
            'realization_date' => trim($_POST['realization_date'] ?? date('Y-m-d')),
            'description' => trim($_POST['description'] ?? ''),
            'notes' => trim($_POST['notes'] ?? ''),
        ], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Penyaluran kampanye dicatat.';
        header('Location: /panel.php?tab=campaigns');
        exit;
    }

    if ($action === 'delete_campaign_distribution' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('DELETE', "/admin/campaign-distributions/{$id}", null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Penyaluran kampanye dihapus.';
        header('Location: /panel.php?tab=campaigns');
        exit;
    }

    if ($action === 'delete_donation' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('DELETE', "/admin/donations/{$id}", null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Transaksi donasi dihapus.';
        header('Location: /panel.php?tab=campaigns');
        exit;
    }

    if ($action === 'review_social' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('POST', "/admin/social-applications/{$id}/review", [
            'status' => $_POST['status'] ?? 'approved',
            'notes' => trim($_POST['notes'] ?? ''),
        ], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Status diperbarui.';
        header('Location: /panel.php?tab=social');
        exit;
    }

    if ($action === 'create_transaction' && $isAdmin) {
        $res = api_request('POST', '/admin/transactions', [
            'type' => $_POST['type'] ?? 'income',
            'category_id' => (int) ($_POST['category_id'] ?? 1),
            'description' => trim($_POST['description'] ?? ''),
            'amount' => (float) ($_POST['amount'] ?? 0),
            'transaction_date' => $_POST['transaction_date'] ?? date('Y-m-d'),
            'notes' => trim($_POST['notes'] ?? ''),
        ], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Transaksi dicatat.';
        header('Location: /panel.php?tab=transactions');
        exit;
    }

    if ($action === 'update_transaction' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('PUT', "/admin/transactions/{$id}", [
            'type' => $_POST['type'] ?? 'income',
            'category_id' => (int) ($_POST['category_id'] ?? 1),
            'description' => trim($_POST['description'] ?? ''),
            'amount' => (float) ($_POST['amount'] ?? 0),
            'transaction_date' => $_POST['transaction_date'] ?? date('Y-m-d'),
            'notes' => trim($_POST['notes'] ?? ''),
        ], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Transaksi diperbarui.';
        header('Location: /panel.php?tab=transactions');
        exit;
    }

    if ($action === 'create_tx_category' && $isAdmin) {
        $res = api_request('POST', '/admin/transaction-categories', [
            'name' => trim($_POST['name'] ?? ''),
            'type' => $_POST['type'] ?? 'income',
        ], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Kategori ditambahkan.';
        header('Location: /panel.php?tab=transactions');
        exit;
    }

    if ($action === 'ban_user' && $isAdmin) {
        $uid = (int) ($_POST['user_id'] ?? 0);
        $days = (int) ($_POST['days'] ?? 0);
        $res = api_request('POST', "/admin/users/{$uid}/ban", ['days' => $days], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Status pengguna diperbarui.';
        header('Location: /panel.php?tab=users');
        exit;
    }

    if ($action === 'clear_logs' && $isAdmin) {
        $res = api_request('DELETE', '/admin/activity-logs', null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Activity log dibersihkan.';
        header('Location: /panel.php?tab=logs');
        exit;
    }

    if ($action === 'create_user' && $isAdmin) {
        $res = api_request('POST', '/admin/users', [
            'name' => trim($_POST['name'] ?? ''),
            'email' => trim($_POST['email'] ?? ''),
            'password' => (string) ($_POST['password'] ?? ''),
            'role' => $_POST['role'] ?? 'jamaah',
        ], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Pengguna ditambahkan.';
        header('Location: /panel.php?tab=users');
        exit;
    }

    if ($action === 'delete_user' && $isAdmin) {
        $uid = (int) ($_POST['user_id'] ?? 0);
        $res = api_request('DELETE', "/admin/users/{$uid}", null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Akun dihapus.';
        header('Location: /panel.php?tab=users');
        exit;
    }

    if ($action === 'update_role' && $isAdmin) {
        $uid = (int) ($_POST['user_id'] ?? 0);
        $newRole = $_POST['role'] ?? 'jamaah';
        $res = api_request('PUT', "/admin/users/{$uid}/role", ['role' => $newRole], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Role diperbarui.';
        header('Location: /panel.php?tab=users');
        exit;
    }

    if ($action === 'delete_campaign' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('DELETE', "/admin/donation-campaigns/{$id}", null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Kampanye dihapus.';
        header('Location: /panel.php?tab=campaigns');
        exit;
    }

    if ($action === 'delete_social' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('DELETE', "/admin/social-applications/{$id}", null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Pengajuan dihapus.';
        header('Location: /panel.php?tab=social');
        exit;
    }

    if ($action === 'delete_transaction' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('DELETE', "/admin/transactions/{$id}", null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Transaksi dihapus.';
        header('Location: /panel.php?tab=transactions');
        exit;
    }

    if ($action === 'delete_task' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('DELETE', "/admin/tasks/{$id}", null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Tugas dihapus.';
        header('Location: /panel.php?tab=tasks');
        exit;
    }

    if ($action === 'delete_report' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('DELETE', "/admin/facility-reports/{$id}", null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Laporan dihapus.';
        header('Location: /panel.php?tab=reports');
        exit;
    }

    if ($action === 'save_social_program' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $payload = [
            'title' => trim($_POST['title'] ?? ''),
            'description' => trim($_POST['description'] ?? ''),
            'budget' => (float) ($_POST['budget'] ?? 0),
            'status' => $_POST['status'] ?? 'active',
            'end_date' => trim($_POST['end_date'] ?? '') ?: null,
        ];
        $res = $id > 0
            ? api_request('PUT', "/admin/social-programs/{$id}", $payload, $token)
            : api_request('POST', '/admin/social-programs', $payload, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Program bansos disimpan.';
        header('Location: /panel.php?tab=bansos');
        exit;
    }

    if ($action === 'delete_social_program' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('DELETE', "/admin/social-programs/{$id}", null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Program bansos dihapus.';
        header('Location: /panel.php?tab=bansos');
        exit;
    }

    if ($action === 'save_qurban_package' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $payload = [
            'name' => trim($_POST['name'] ?? ''),
            'animal_type' => $_POST['animal_type'] ?? 'kambing',
            'price' => (float) ($_POST['price'] ?? 0),
            'quota' => (int) ($_POST['quota'] ?? 10),
            'max_shares' => (int) ($_POST['max_shares'] ?? 1),
            'description' => trim($_POST['description'] ?? ''),
        ];
        $res = $id > 0
            ? api_request('PUT', "/admin/qurban-packages/{$id}", $payload, $token)
            : api_request('POST', '/admin/qurban-packages', $payload, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Paket qurban disimpan.';
        header('Location: /panel.php?tab=qurban');
        exit;
    }

    if ($action === 'delete_qurban_package' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('DELETE', "/admin/qurban-packages/{$id}", null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Paket qurban dihapus.';
        header('Location: /panel.php?tab=qurban');
        exit;
    }

    if ($action === 'create_zakat_period' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $payload = [
            'name' => trim($_POST['name'] ?? ''),
            'year' => (int) ($_POST['year'] ?? 2026),
            'fitrah_amount' => (float) ($_POST['fitrah_amount_cash'] ?? 45000),
            'rice_kg' => (float) ($_POST['fitrah_amount_rice_kg'] ?? 2.5),
            'description' => trim($_POST['description'] ?? ''),
        ];
        $res = $id > 0
            ? api_request('PUT', "/admin/zakat-periods/{$id}", $payload, $token)
            : api_request('POST', '/admin/zakat-periods', $payload, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Periode zakat disimpan.';
        header('Location: /panel.php?tab=zakat');
        exit;
    }

    if ($action === 'delete_zakat_period' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('DELETE', "/admin/zakat-periods/{$id}", null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Periode zakat dihapus.';
        header('Location: /panel.php?tab=zakat');
        exit;
    }

    if ($action === 'save_qurban_animal' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $payload = [
            'package_id' => !empty($_POST['package_id']) ? (int) $_POST['package_id'] : null,
            'animal_type' => $_POST['animal_type'] ?? 'sapi',
            'tag_number' => trim($_POST['tag_number'] ?? ''),
            'weight_kg' => (float) ($_POST['weight_kg'] ?? 0),
            'health_status' => trim($_POST['health_status'] ?? 'sehat'),
            'status' => $_POST['status'] ?? 'tersedia',
            'notes' => trim($_POST['notes'] ?? ''),
        ];
        $res = $id > 0
            ? api_request('PUT', "/admin/qurban-animals/{$id}", $payload, $token)
            : api_request('POST', '/admin/qurban-animals', $payload, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Hewan qurban disimpan.';
        header('Location: /panel.php?tab=qurban&sub=animals');
        exit;
    }

    if ($action === 'delete_qurban_animal' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('DELETE', "/admin/qurban-animals/{$id}", null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Hewan qurban dihapus.';
        header('Location: /panel.php?tab=qurban&sub=animals');
        exit;
    }

    if ($action === 'assign_qurban_animal' && $isAdmin) {
        $pid = (int) ($_POST['participant_id'] ?? 0);
        $aid = !empty($_POST['animal_id']) ? (int) $_POST['animal_id'] : null;
        $res = api_request('PUT', "/admin/qurban-participants/{$pid}/assign-animal", ['animal_id' => $aid], $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Fisik hewan ditautkan.';
        header('Location: /panel.php?tab=qurban&sub=participants');
        exit;
    }

    if ($action === 'save_qurban_distribution' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $payload = [
            'animal_id' => !empty($_POST['animal_id']) ? (int) $_POST['animal_id'] : null,
            'recipient_name' => trim($_POST['recipient_name'] ?? ''),
            'recipient_address' => trim($_POST['recipient_address'] ?? ''),
            'weight_kg' => (float) ($_POST['weight_kg'] ?? 1.5),
            'package_count' => max(1, (int) ($_POST['package_count'] ?? 1)),
            'distributed_at' => $_POST['distributed_at'] ?? date('Y-m-d'),
            'officer_name' => trim($_POST['officer_name'] ?? 'Panitia Qurban Masjid BGC'),
            'notes' => trim($_POST['notes'] ?? ''),
        ];
        $res = $id > 0
            ? api_request('PUT', "/admin/qurban-distributions/{$id}", $payload, $token)
            : api_request('POST', '/admin/qurban-distributions', $payload, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Distribusi daging disimpan.';
        header('Location: /panel.php?tab=qurban&sub=distributions');
        exit;
    }

    if ($action === 'delete_qurban_distribution' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('DELETE', "/admin/qurban-distributions/{$id}", null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Distribusi daging dihapus.';
        header('Location: /panel.php?tab=qurban&sub=distributions');
        exit;
    }

    if ($action === 'create_zakat_distribution' && $isAdmin) {
        $proofErr = php_upload_error_message($_FILES['proof_image'] ?? null, 'Foto bukti penyaluran zakat');
        if ($proofErr !== null) {
            $_SESSION['panel_error'] = $proofErr;
            header('Location: /panel.php?tab=zakat');
            exit;
        }
        $fields = [
            'mustahik_name' => trim($_POST['mustahik_name'] ?? ''),
            'asnaf_category' => $_POST['asnaf_category'] ?? 'fakir',
            'amount' => (float) ($_POST['amount'] ?? 0),
            'rice_kg' => (float) ($_POST['rice_kg'] ?? 0),
            'distributed_at' => $_POST['distributed_at'] ?? date('Y-m-d'),
            'officer_name' => trim($_POST['officer_name'] ?? ($user['name'] ?? 'Amil Masjid BGC')),
            'notes' => trim($_POST['notes'] ?? ''),
        ];
        $files = [];
        if (!empty($_FILES['proof_image']['tmp_name'])) {
            $files['proof_image'] = $_FILES['proof_image'];
        }
        $res = api_upload_multipart('/admin/zakat-distributions', $fields, $files, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Bukti penyaluran zakat disimpan.';
        header('Location: /panel.php?tab=zakat');
        exit;
    }

    if ($action === 'upload_zakat_dist_photo' && $isAdmin) {
        $distId = (int) ($_POST['dist_id'] ?? 0);
        $proofErr = php_upload_error_message($_FILES['proof_image'] ?? null, 'Foto bukti penyaluran zakat');
        if ($proofErr !== null) {
            $_SESSION['panel_error'] = $proofErr;
            header('Location: /panel.php?tab=zakat');
            exit;
        }
        if ($distId > 0 && !empty($_FILES['proof_image']['tmp_name'])) {
            $res = api_upload_multipart("/admin/zakat-distributions/{$distId}/photo", [], ['proof_image' => $_FILES['proof_image']], $token);
            $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Foto bukti penyaluran zakat diperbarui.';
        } else {
            $_SESSION['panel_error'] = 'Silakan pilih file foto bukti penyaluran terlebih dahulu.';
        }
        header('Location: /panel.php?tab=zakat');
        exit;
    }

    if ($action === 'delete_zakat_distribution' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $res = api_request('DELETE', "/admin/zakat-distributions/{$id}", null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Data penyaluran zakat dihapus.';
        header('Location: /panel.php?tab=zakat');
        exit;
    }

    if ($action === 'update_zakat_tx_status' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $st = $_POST['status'] ?? 'paid';
        $res = api_request('PUT', "/admin/zakat-transactions/{$id}/status?status=" . urlencode($st), null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Status zakat diperbarui.';
        header('Location: /panel.php?tab=zakat');
        exit;
    }

    if ($action === 'update_donation_status' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $payload = [];
        if (isset($_POST['status']) && trim((string) $_POST['status']) !== '') {
            $payload['status'] = trim((string) $_POST['status']);
        }
        if (isset($_POST['amount']) && trim((string) $_POST['amount']) !== '') {
            $payload['amount'] = max(0, (float) $_POST['amount']);
        }
        $res = api_request('PUT', "/admin/donations/{$id}", $payload, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Transaksi donasi diperbarui.';
        header('Location: /panel.php?tab=campaigns');
        exit;
    }

    if ($action === 'update_qurban_status' && $isAdmin) {
        $id = (int) ($_POST['id'] ?? 0);
        $st = $_POST['status'] ?? 'cancelled';
        $res = api_request('PUT', "/admin/qurban-participants/{$id}/status?status=" . urlencode($st), null, $token);
        $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Status qurban diperbarui.';
        header('Location: /panel.php?tab=qurban&sub=participants');
        exit;
    }

    if ($action === 'upload_before_after' && $isAdmin) {
        $entity = $_POST['entity'] ?? 'report';
        $entityId = (int) ($_POST['entity_id'] ?? 0);
        $kind = $_POST['kind'] ?? 'after';
        $redirectTab = $_POST['redirect_tab'] ?? 'overview';
        if ($entityId > 0 && !empty($_FILES['photo']['tmp_name'])) {
            $res = api_upload_multipart('/admin/upload-before-after', [
                'entity' => $entity,
                'entity_id' => $entityId,
                'kind' => $kind,
            ], ['file' => $_FILES['photo']], $token);
            $_SESSION[!empty($res['success']) ? 'panel_success' : 'panel_error'] = $res['message'] ?? 'Foto diunggah.';
        }
        header('Location: /panel.php?tab=' . urlencode($redirectTab));
        exit;
    }
}

$overview = api_request('GET', '/admin/overview', null, $token)['data'] ?? [];
$tasks = api_request('GET', '/admin/tasks', null, $token)['data'] ?? [];
$reports = api_request('GET', '/admin/facility-reports', null, $token)['data'] ?? [];
$announcements = $isAdmin ? (api_request('GET', '/admin/announcements', null, $token)['data'] ?? []) : (api_request('GET', '/announcements?per_page=30')['data']['data'] ?? []);
$events = api_request('GET', '/events?per_page=50&include_past=true')['data']['data'] ?? [];
$campaigns = api_request('GET', '/donation-campaigns?per_page=50&include_completed=true')['data']['data'] ?? [];
$campaignDistributions = $isAdmin ? (api_request('GET', '/campaign-distributions')['data'] ?? []) : [];
$donationsList = $isAdmin ? (api_request('GET', '/admin/donations', null, $token)['data'] ?? []) : [];

$socialApps = $isAdmin ? (api_request('GET', '/admin/social-applications', null, $token)['data'] ?? []) : [];
$transactions = $isAdmin ? (api_request('GET', '/admin/transactions', null, $token)['data'] ?? []) : [];
$txCategories = $isAdmin ? (api_request('GET', '/admin/transaction-categories', null, $token)['data'] ?? []) : [];
$users = $isAdmin ? (api_request('GET', '/admin/users', null, $token)['data'] ?? []) : [];
$activityLogs = $isAdmin ? (api_request('GET', '/admin/activity-logs', null, $token)['data'] ?? []) : [];
$socialPrograms = $isAdmin ? (api_request('GET', '/social-programs?include_completed=true')['data'] ?? []) : [];
$qurbanPackages = $isAdmin ? (api_request('GET', '/qurban/packages?include_completed=true')['data'] ?? []) : [];
$qurbanAnimals = $isAdmin ? (api_request('GET', '/qurban/animals')['data'] ?? []) : [];
$qurbanDistributions = $isAdmin ? (api_request('GET', '/qurban/distributions')['data'] ?? []) : [];
$qurbanParticipants = $isAdmin ? (api_request('GET', '/admin/qurban-participants', null, $token)['data'] ?? []) : [];
$zakatPeriods = $isAdmin ? (api_request('GET', '/zakat/periods')['data'] ?? []) : [];
$zakatTransactions = $isAdmin ? (api_request('GET', '/admin/zakat-transactions', null, $token)['data'] ?? []) : [];
$zakatDistributions = $isAdmin ? (api_request('GET', '/zakat/distributions')['data'] ?? []) : [];
$panelTxFilterRaw = $_GET['st'] ?? 'all';
$panelTxFilter = in_array($panelTxFilterRaw, ['all', 'income', 'expense'], true) ? $panelTxFilterRaw : 'all';
$panelTxDateFrom = trim($_GET['date_from'] ?? '');
$panelTxDateTo = trim($_GET['date_to'] ?? '');
$panelTxSearch = trim($_GET['q'] ?? '');
$panelFinParams = [];
if ($tab === 'transactions') {
    if ($panelTxFilter !== 'all') $panelFinParams['type'] = $panelTxFilter;
    if ($panelTxDateFrom !== '') $panelFinParams['date_from'] = $panelTxDateFrom;
    if ($panelTxDateTo !== '') $panelFinParams['date_to'] = $panelTxDateTo;
    if ($panelTxSearch !== '') $panelFinParams['q'] = $panelTxSearch;
}
$panelFinEndpoint = '/finance/live' . (!empty($panelFinParams) ? ('?' . http_build_query($panelFinParams)) : '');
$financeLive = api_request('GET', $panelFinEndpoint)['data'] ?? [];

function svg_icon(string $name): string
{
    $paths = [
        'home' => '<path stroke-linecap="round" stroke-linejoin="round" d="M2.25 12l8.954-8.955a1.126 1.126 0 011.591 0L21.75 12M4.5 9.75v10.125c0 .621.504 1.125 1.125 1.125H9.75v-4.875c0-.621.504-1.125 1.125-1.125h2.25c.621 0 1.125.504 1.125 1.125V21h4.125c.621 0 1.125-.504 1.125-1.125V9.75"/>',
        'megaphone' => '<path stroke-linecap="round" stroke-linejoin="round" d="M10.34 15.84c-.688-.06-1.386-.09-2.09-.09H7.5a4.5 4.5 0 110-9h.75c.704 0 1.402-.03 2.09-.09m0 9.18c.253.962.584 1.892.985 2.783.247.55.06 1.21-.463 1.511l-.657.38c-.551.318-1.26.117-1.527-.461a20.845 20.845 0 01-1.44-4.282m3.102.069a18.03 18.03 0 01-.59-4.59c0-1.586.205-3.124.59-4.59m0 9.18a23.848 23.848 0 018.835 2.535M10.34 6.66a23.847 23.847 0 008.835-2.535m0 0A23.74 23.74 0 0018.795 3m.38 1.125a23.91 23.91 0 011.014 5.395m-1.014 8.855c-.118.38-.245.754-.38 1.125m.38-1.125a23.91 23.91 0 001.014-5.395m0-3.46c.495.413.811 1.035.811 1.73 0 .695-.316 1.317-.811 1.73m0-3.46a24.347 24.347 0 010 3.46"/>',
        'calendar' => '<path stroke-linecap="round" stroke-linejoin="round" d="M6.75 3v2.25M17.25 3v2.25M3 18.75V7.5a2.25 2.25 0 012.25-2.25h13.5A2.25 2.25 0 0121 7.5v11.25m-18 0A2.25 2.25 0 005.25 21h13.5A2.25 2.25 0 0021 18.75m-18 0v-7.5A2.25 2.25 0 015.25 9h13.5A2.25 2.25 0 0121 11.25v7.5"/>',
        'heart' => '<path stroke-linecap="round" stroke-linejoin="round" d="M21 8.25c0-2.485-2.099-4.5-4.688-4.5-1.935 0-3.597 1.126-4.312 2.733-.715-1.607-2.377-2.733-4.313-2.733C5.1 3.75 3 5.765 3 8.25c0 7.22 9 12 9 12s9-4.78 9-12z"/>',
        'hand' => '<path stroke-linecap="round" stroke-linejoin="round" d="M12 6v12m-3-2.818l.879.659c1.171.879 3.07.879 4.242 0 1.172-.879 1.172-2.303 0-3.182C13.536 12.219 12.768 12 12 12c-.725 0-1.45-.22-2.003-.659-1.106-.879-1.106-2.303 0-3.182s2.9-.879 4.006 0l.415.33M21 12a9 9 0 11-18 0 9 9 0 0118 0z"/>',
        'banknotes' => '<path stroke-linecap="round" stroke-linejoin="round" d="M2.25 18.75a60.07 60.07 0 0115.797 2.101c.727.198 1.453-.342 1.453-1.096V18.75M3.75 4.5v.75A.75.75 0 013 6h-.75m0 0v-.375c0-.621.504-1.125 1.125-1.125H20.25M2.25 6v9m18-10.5v.75c0 .414.336.75.75.75h.75m-1.5-1.5h.375c.621 0 1.125.504 1.125 1.125v9.75c0 .621-.504 1.125-1.125 1.125h-.375m1.5-1.5H21a.75.75 0 00-.75.75v.75m0 0H3.75m0 0h-.375a1.125 1.125 0 01-1.125-1.125V15m1.5 1.5v-.75A.75.75 0 003 15h-.75M15 10.5a3 3 0 11-6 0 3 3 0 016 0zm3 0h.008v.008H18V10.5zm-12 0h.008v.008H6V10.5z"/>',
        'wrench' => '<path stroke-linecap="round" stroke-linejoin="round" d="M11.42 15.17L17.25 21A2.652 2.652 0 0021 17.25l-5.877-5.877M11.42 15.17l2.496-3.03c.317-.384.74-.626 1.208-.766M11.42 15.17l-4.655 5.653a2.548 2.548 0 11-3.586-3.586l6.837-5.63m5.108-.233c.55-.164 1.163-.188 1.743-.14a4.5 4.5 0 004.486-6.336l-3.276 3.277a3.004 3.004 0 01-2.25-2.25l3.276-3.276a4.5 4.5 0 00-6.336 4.486c.091 1.076-.071 2.264-.904 2.95l-.102.085"/>',
        'clipboard' => '<path stroke-linecap="round" stroke-linejoin="round" d="M9 12h3.75M9 15h3.75M9 18h3.75m3 .75H18a2.25 2.25 0 002.25-2.25V6.108c0-1.135-.845-2.098-1.976-2.192a48.424 48.424 0 00-1.123-.08m-5.801 0c-.065.21-.1.433-.1.664 0 .414.336.75.75.75h4.5a.75.75 0 00.75-.75 2.25 2.25 0 00-.1-.664m-5.8 0A2.251 2.251 0 0113.5 2.25H15c1.012 0 1.867.668 2.15 1.586m-5.8 0c-.376.023-.75.05-1.124.08C9.095 4.01 8.25 4.973 8.25 6.108V8.25m0 0H4.875c-.621 0-1.125.504-1.125 1.125v11.25c0 .621.504 1.125 1.125 1.125h9.75c.621 0 1.125-.504 1.125-1.125V9.375c0-.621-.504-1.125-1.125-1.125H8.25z"/>',
        'users' => '<path stroke-linecap="round" stroke-linejoin="round" d="M15 19.128a9.38 9.38 0 002.625.372 9.337 9.337 0 004.121-.952 4.125 4.125 0 00-7.533-2.493M15 19.128v-.003c0-1.113-.285-2.16-.786-3.07M15 19.128v.106A12.318 12.318 0 018.624 21c-2.331 0-4.512-.645-6.374-1.766l-.001-.109a6.375 6.375 0 0111.964-3.07M12 6.375a3.375 3.375 0 11-6.75 0 3.375 3.375 0 016.75 0zm8.25 2.25a2.625 2.625 0 11-5.25 0 2.625 2.625 0 015.25 0z"/>',
        'clock' => '<path stroke-linecap="round" stroke-linejoin="round" d="M12 6v6h4.5m4.5 0a9 9 0 11-18 0 9 9 0 0118 0z"/>',
    ];
    return '<svg class="w-4 h-4 shrink-0" fill="none" stroke="currentColor" stroke-width="1.75" viewBox="0 0 24 24">' . ($paths[$name] ?? '') . '</svg>';
}

function paginate_items(array $items, string $param = 'p', int $perPage = 20): array
{
    $total = count($items);
    $totalPages = max(1, (int) ceil($total / $perPage));
    $curPage = max(1, min($totalPages, (int) ($_GET[$param] ?? 1)));
    $slice = array_slice($items, ($curPage - 1) * $perPage, $perPage);
    return [$slice, $curPage, $totalPages, $total];
}

function render_pagination(int $curPage, int $totalPages, int $totalItems, string $baseUrl, string $param = 'p'): string
{
    $sep = strpos($baseUrl, '?') !== false ? '&' : '?';
    $html = '<div class="px-5 py-3 bg-gray-50 border-t border-gray-200 flex flex-wrap items-center justify-between gap-2 text-xs text-gray-600">';
    $html .= '<span>Halaman <strong>' . $curPage . '</strong> dari <strong>' . $totalPages . '</strong> (Total ' . $totalItems . ' data • 20/halaman)</span>';
    $html .= '<div class="flex items-center gap-1">';
    if ($curPage > 1) {
        $html .= '<a href="' . e_html($baseUrl . $sep . $param . '=' . ($curPage - 1)) . '" class="px-2.5 py-1 rounded border border-gray-300 bg-white hover:bg-gray-100 font-semibold">Prev</a>';
    }
    for ($i = 1; $i <= $totalPages; $i++) {
        $active = $i === $curPage ? 'bg-emerald-600 text-white border-emerald-600' : 'bg-white text-gray-700 border-gray-300 hover:bg-gray-100';
        $html .= '<a href="' . e_html($baseUrl . $sep . $param . '=' . $i) . '" class="px-2.5 py-1 rounded border font-semibold ' . $active . '">' . $i . '</a>';
    }
    if ($curPage < $totalPages) {
        $html .= '<a href="' . e_html($baseUrl . $sep . $param . '=' . ($curPage + 1)) . '" class="px-2.5 py-1 rounded border border-gray-300 bg-white hover:bg-gray-100 font-semibold">Next</a>';
    }
    $html .= '</div>';
    $html .= '</div>';
    return $html;
}

$menu = [
    'overview' => ['label' => 'Dashboard', 'icon' => 'home'],
    'tasks' => ['label' => 'Tugas Pemeliharaan', 'icon' => 'wrench'],
    'reports' => ['label' => 'Laporan Fasilitas', 'icon' => 'clipboard'],
];
if ($isAdmin) {
    $menu = [
        'overview' => ['label' => 'Dashboard', 'icon' => 'home'],
        'announcements' => ['label' => 'Warta Masjid', 'icon' => 'megaphone'],
        'events' => ['label' => 'Kegiatan', 'icon' => 'calendar'],
        'campaigns' => ['label' => 'Kampanye Donasi', 'icon' => 'heart'],
        'bansos' => ['label' => 'Program Bansos', 'icon' => 'hand'],
        'social' => ['label' => 'Pengajuan Sosial', 'icon' => 'clipboard'],
        'qurban' => ['label' => 'Qurban', 'icon' => 'heart'],
        'zakat' => ['label' => 'Zakat & Penyaluran', 'icon' => 'banknotes'],
        'transactions' => ['label' => 'Keuangan Kas', 'icon' => 'banknotes'],
        'tasks' => ['label' => 'Tugas Pemeliharaan', 'icon' => 'wrench'],
        'reports' => ['label' => 'Laporan Fasilitas', 'icon' => 'clipboard'],
        'users' => ['label' => 'Pengguna & Role', 'icon' => 'users'],
        'logs' => ['label' => 'Activity Log', 'icon' => 'clock'],
    ];
}
?>
<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Panel Kelola — Masjid BGC</title>
  <link rel="icon" type="image/png" href="/logo.png" />
  <link rel="preconnect" href="https://fonts.googleapis.com" />
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin />
  <link href="https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap" rel="stylesheet" />
  <script src="https://cdn.tailwindcss.com"></script>
  <script src="https://cdn.jsdelivr.net/npm/chart.js@4.4.1/dist/chart.umd.min.js"></script>
  <script>tailwind.config = { theme: { extend: { fontFamily: { sans: ['"Plus Jakarta Sans"', 'sans-serif'] } } } };</script>
</head>
<body class="bg-gray-50 text-gray-900 font-sans antialiased">
  <div class="min-h-screen flex">
    <!-- Filament Sidebar -->
    <aside class="hidden md:flex md:w-64 md:flex-col bg-white border-r border-gray-200">
      <div class="h-16 px-5 flex items-center gap-3 border-b border-gray-200">
        <img src="/logo.png" alt="Logo" class="w-8 h-8 rounded-lg object-contain" />
        <div>
          <div class="font-bold text-sm text-gray-900">Masjid BGC</div>
          <div class="text-[11px] text-emerald-700 font-semibold capitalize"><?= e_html(str_replace('_', ' ', $role)) ?></div>
        </div>
      </div>

      <nav class="flex-1 p-3 space-y-0.5 overflow-y-auto">
        <?php foreach ($menu as $key => $item): ?>
          <?php $active = ($tab === $key); ?>
          <a href="/panel.php?tab=<?= e_html($key) ?>"
             class="flex items-center gap-3 px-3 py-2 rounded-lg text-sm font-medium transition <?= $active ? 'bg-gray-100 text-emerald-700 font-semibold' : 'text-gray-600 hover:bg-gray-50 hover:text-gray-900' ?>">
            <span class="<?= $active ? 'text-emerald-700' : 'text-gray-400' ?>"><?= svg_icon($item['icon']) ?></span>
            <span><?= e_html($item['label']) ?></span>
          </a>
        <?php endforeach; ?>
      </nav>

      <div class="p-3 border-t border-gray-200">
        <a href="/index.php" class="flex items-center justify-center w-full rounded-lg border border-gray-200 hover:bg-gray-50 py-2 text-xs font-semibold text-gray-700 transition">
          Kembali ke Portal
        </a>
      </div>
    </aside>

    <!-- Main Workspace -->
    <div class="flex-1 flex flex-col min-w-0">
      <header class="h-16 bg-white border-b border-gray-200 px-4 sm:px-8 flex items-center justify-between sticky top-0 z-20">
        <h1 class="text-base font-bold text-gray-900"><?= e_html($menu[$tab]['label'] ?? 'Dashboard') ?></h1>
        <div class="flex items-center gap-3">
          <span class="text-xs font-medium text-gray-500 hidden sm:inline"><?= e_html($user['name'] ?? '') ?></span>
          <a href="/index.php" class="md:hidden rounded-lg border border-gray-200 px-3 py-1.5 text-xs font-semibold text-gray-700">Portal</a>
          <a href="/logout.php" class="rounded-lg border border-gray-200 hover:bg-gray-50 px-3 py-1.5 text-xs font-semibold text-gray-700">Keluar</a>
        </div>
      </header>

      <div class="md:hidden bg-white border-b border-gray-200 px-3 py-2 flex gap-1.5 overflow-x-auto">
        <?php foreach ($menu as $key => $item): ?>
          <a href="/panel.php?tab=<?= e_html($key) ?>"
             class="shrink-0 px-3 py-1.5 rounded-lg text-xs font-semibold <?= $tab === $key ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">
            <?= e_html($item['label']) ?>
          </a>
        <?php endforeach; ?>
      </div>

      <main class="flex-1 p-4 sm:p-8 max-w-7xl w-full mx-auto space-y-6">
        <?php if ($flashSuccess): ?>
          <div class="rounded-xl bg-emerald-50 border border-emerald-200 px-4 py-3 text-sm text-emerald-800"><?= e_html($flashSuccess) ?></div>
        <?php endif; ?>
        <?php if ($flashError): ?>
          <div class="rounded-xl bg-red-50 border border-red-200 px-4 py-3 text-sm text-red-700"><?= e_html($flashError) ?></div>
        <?php endif; ?>

        <?php if ($tab === 'overview'): ?>
          <?php
            $pendingReports = count(array_filter($reports ?? [], fn($r) => ($r['status'] ?? 'open') === 'open'));
            $pendingSocial = count(array_filter($socialApps ?? [], fn($s) => ($s['status'] ?? 'pending') === 'pending'));
            $pendingTasks = count(array_filter($tasks ?? [], fn($t) => ($t['status'] ?? 'pending') === 'pending'));
          ?>
          <div class="flex flex-wrap items-center justify-between gap-2 mb-3">
            <div class="flex flex-wrap items-center gap-2">
              <span class="text-xs font-semibold text-emerald-700 bg-emerald-50 border border-emerald-200 px-2.5 py-1 rounded-full">● Live Sync Aktif (5 detik)</span>
              <span id="ov-last-sync" class="text-[11px] text-gray-400">Terakhir diperbarui: baru saja</span>
            </div>
            <div class="flex flex-wrap gap-1.5 text-xs font-semibold">
              <a href="/panel.php?tab=announcements" class="rounded-lg bg-emerald-600 hover:bg-emerald-700 text-white px-3 py-1.5">+ Buat Warta</a>
              <a href="/panel.php?tab=events" class="rounded-lg bg-white border border-gray-200 hover:border-emerald-400 text-gray-700 px-3 py-1.5">+ Tambah Kegiatan</a>
              <a href="/panel.php?tab=transactions" class="rounded-lg bg-white border border-gray-200 hover:border-emerald-400 text-gray-700 px-3 py-1.5">+ Catat Kas</a>
              <a href="/panel.php?tab=bansos" class="rounded-lg bg-white border border-gray-200 hover:border-emerald-400 text-gray-700 px-3 py-1.5">+ Program Bansos</a>
            </div>
          </div>
          <div class="grid grid-cols-1 sm:grid-cols-3 gap-3 mb-4">
            <a href="/panel.php?tab=reports&st=open" class="rounded-xl bg-amber-50/70 border border-amber-200 px-4 py-3 flex items-center justify-between hover:border-amber-400 transition">
              <span class="text-xs font-semibold text-amber-900">Laporan Fasilitas Menunggu</span>
              <span class="text-lg font-bold text-amber-700"><?= $pendingReports ?></span>
            </a>
            <a href="/panel.php?tab=social&st=pending" class="rounded-xl bg-blue-50/70 border border-blue-200 px-4 py-3 flex items-center justify-between hover:border-blue-400 transition">
              <span class="text-xs font-semibold text-blue-900">Pengajuan Sosial Menunggu</span>
              <span class="text-lg font-bold text-blue-700"><?= $pendingSocial ?></span>
            </a>
            <a href="/panel.php?tab=tasks&st=pending" class="rounded-xl bg-emerald-50/70 border border-emerald-200 px-4 py-3 flex items-center justify-between hover:border-emerald-400 transition">
              <span class="text-xs font-semibold text-emerald-900">Tugas Pemeliharaan Pending</span>
              <span class="text-lg font-bold text-emerald-700"><?= $pendingTasks ?></span>
            </a>
          </div>
          <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
            <a href="/panel.php?tab=users" class="bg-white rounded-xl p-5 border border-gray-200 hover:border-emerald-400 transition block">
              <div class="text-xs font-medium text-gray-500">Total Pengguna</div>
              <div id="ov-users" class="text-2xl font-bold text-gray-900 mt-1"><?= (int) ($overview['users'] ?? 0) ?></div>
            </a>
            <a href="/panel.php?tab=announcements" class="bg-white rounded-xl p-5 border border-gray-200 hover:border-emerald-400 transition block">
              <div class="text-xs font-medium text-gray-500">Warta &amp; Pengumuman</div>
              <div id="ov-announcements" class="text-2xl font-bold text-gray-900 mt-1"><?= (int) ($overview['announcements'] ?? 0) ?></div>
            </a>
            <a href="/panel.php?tab=events" class="bg-white rounded-xl p-5 border border-gray-200 hover:border-emerald-400 transition block">
              <div class="text-xs font-medium text-gray-500">Agenda Kegiatan</div>
              <div id="ov-events" class="text-2xl font-bold text-gray-900 mt-1"><?= (int) ($overview['events'] ?? 0) ?></div>
            </a>
            <a href="/panel.php?tab=campaigns" class="bg-white rounded-xl p-5 border border-gray-200 hover:border-emerald-400 transition block">
              <div class="text-xs font-medium text-gray-500">Kampanye Donasi</div>
              <div id="ov-campaigns" class="text-2xl font-bold text-gray-900 mt-1"><?= (int) ($overview['campaigns'] ?? 0) ?></div>
            </a>
            <a href="/panel.php?tab=bansos" class="bg-white rounded-xl p-5 border border-gray-200 hover:border-emerald-400 transition block">
              <div class="text-xs font-medium text-gray-500">Program Bansos</div>
              <div id="ov-bansos" class="text-2xl font-bold text-emerald-700 mt-1"><?= count($socialPrograms ?? []) ?></div>
            </a>
            <a href="/panel.php?tab=social" class="bg-white rounded-xl p-5 border border-gray-200 hover:border-emerald-400 transition block">
              <div class="text-xs font-medium text-gray-500">Pengajuan Sosial</div>
              <div id="ov-social" class="text-2xl font-bold text-blue-700 mt-1"><?= count($socialApps ?? []) ?></div>
            </a>
            <a href="/panel.php?tab=qurban" class="bg-white rounded-xl p-5 border border-gray-200 hover:border-emerald-400 transition block">
              <div class="text-xs font-medium text-gray-500">Peserta Qurban</div>
              <div id="ov-qurban" class="text-2xl font-bold text-purple-700 mt-1"><?= count($qurbanRegs ?? []) ?></div>
            </a>
            <a href="/panel.php?tab=zakat" class="bg-white rounded-xl p-5 border border-gray-200 hover:border-emerald-400 transition block">
              <div class="text-xs font-medium text-gray-500">Transaksi Zakat</div>
              <div id="ov-zakat" class="text-2xl font-bold text-teal-700 mt-1"><?= count($zakatTransactions ?? []) ?></div>
            </a>
            <a href="/panel.php?tab=reports" class="bg-white rounded-xl p-5 border border-gray-200 hover:border-emerald-400 transition block">
              <div class="text-xs font-medium text-gray-500">Laporan Fasilitas</div>
              <div id="ov-reports" class="text-2xl font-bold text-amber-600 mt-1"><?= (int) ($overview['facility_reports'] ?? 0) ?></div>
            </a>
            <a href="/panel.php?tab=tasks" class="bg-white rounded-xl p-5 border border-gray-200 hover:border-emerald-400 transition block">
              <div class="text-xs font-medium text-gray-500">Tugas Pemeliharaan</div>
              <div id="ov-tasks" class="text-2xl font-bold text-emerald-700 mt-1"><?= (int) ($overview['tasks'] ?? 0) ?></div>
            </a>
            <a href="/panel.php?tab=logs" class="bg-white rounded-xl p-5 border border-gray-200 hover:border-emerald-400 transition block">
              <div class="text-xs font-medium text-gray-500">Activity Log</div>
              <div id="ov-logs" class="text-2xl font-bold text-gray-900 mt-1"><?= count($activityLogs ?? []) ?></div>
            </a>
            <a href="/panel.php?tab=transactions" class="bg-white rounded-xl p-5 border border-gray-200 hover:border-emerald-400 transition block sm:col-span-2 lg:col-span-1">
              <div class="text-xs font-medium text-gray-500">Saldo Kas Masjid (Real-Time)</div>
              <div id="ov-balance" class="text-2xl font-bold text-emerald-700 mt-1"><?= format_rupiah($financeLive['ending_balance'] ?? 0) ?></div>
            </a>
          </div>
          <div class="bg-white rounded-xl p-6 border border-gray-200">
            <div class="flex flex-wrap items-center justify-between gap-2 mb-4">
              <h2 class="font-bold text-gray-900 text-sm">Grafik Keuangan Kas Masjid</h2>
              <div class="flex flex-wrap gap-2">
                <a href="/export.php?scope=operational&format=pdf" target="_blank" class="rounded-lg bg-gray-900 hover:bg-black text-white px-3 py-1.5 text-xs font-semibold">Laporan Operasional PDF</a>
                <a href="/export.php?scope=operational&format=excel" target="_blank" class="rounded-lg bg-emerald-700 hover:bg-emerald-800 text-white px-3 py-1.5 text-xs font-semibold">Laporan Operasional Excel</a>
              </div>
            </div>
            <div class="h-56"><canvas id="panelOverviewChart"></canvas></div>
          </div>
          <div class="bg-white rounded-xl border border-gray-200 overflow-hidden mt-5">
            <div class="px-5 py-3.5 border-b border-gray-200 flex items-center justify-between">
              <h2 class="font-bold text-gray-900 text-sm">5 Aktivitas Terbaru (Live)</h2>
              <a href="/panel.php?tab=logs" class="text-xs font-semibold text-emerald-700 hover:underline">Lihat Semua →</a>
            </div>
            <div id="ov-recent-logs" class="divide-y divide-gray-100">
              <?php foreach (array_slice($activityLogs ?? [], 0, 5) as $rl): ?>
                <div class="px-5 py-3 flex justify-between items-center gap-4 text-xs">
                  <div>
                    <div class="font-semibold text-gray-900"><?= e_html($rl['description'] ?? ($rl['action'] ?? '-')) ?></div>
                    <div class="text-gray-500">Aktor: <?= e_html($rl['actor_name'] ?? ($rl['user_name'] ?? 'System')) ?> • <?= e_html($rl['created_at'] ?? '') ?></div>
                  </div>
                  <span class="rounded-full bg-gray-100 px-2 py-0.5 text-[10px] font-semibold text-gray-700"><?= e_html($rl['action'] ?? '-') ?></span>
                </div>
              <?php endforeach; ?>
              <?php if (empty($activityLogs)): ?>
                <div class="p-5 text-center text-xs text-gray-400">Belum ada aktivitas.</div>
              <?php endif; ?>
            </div>
          </div>
          <script>
            document.addEventListener('DOMContentLoaded', () => {
              const c = document.getElementById('panelOverviewChart');
              let ovChart = null;
              if (c && window.Chart) {
                ovChart = new Chart(c, {
                  type: 'bar',
                  data: {
                    labels: ['Pemasukan', 'Pengeluaran', 'Saldo Akhir'],
                    datasets: [{
                      data: [<?= (float) ($financeLive['total_income'] ?? 0) ?>, <?= (float) ($financeLive['total_expense'] ?? 0) ?>, <?= (float) ($financeLive['ending_balance'] ?? 0) ?>],
                      backgroundColor: ['#059669', '#dc2626', '#eab308'],
                      borderRadius: 6
                    }]
                  },
                  options: { responsive: true, maintainAspectRatio: false, plugins: { legend: { display: false } } }
                });
              }
              const fmtRp = (n) => 'Rp ' + Math.round(Number(n || 0)).toLocaleString('id-ID');
              const syncOverview = async () => {
                try {
                  const res = await fetch('/panel.php?ajax=overview', { cache: 'no-store' });
                  if (!res.ok) return;
                  const j = await res.json();
                  const ov = j.overview || {};
                  const ex = j.extra || {};
                  const fin = j.finance || {};
                  const setTxt = (id, val) => { const el = document.getElementById(id); if (el) el.textContent = val; };
                  setTxt('ov-users', ov.users ?? 0);
                  setTxt('ov-announcements', ov.announcements ?? 0);
                  setTxt('ov-events', ov.events ?? 0);
                  setTxt('ov-campaigns', ov.campaigns ?? 0);
                  setTxt('ov-reports', ov.facility_reports ?? 0);
                  setTxt('ov-tasks', ov.tasks ?? 0);
                  setTxt('ov-bansos', ex.bansos ?? 0);
                  setTxt('ov-social', ex.social ?? 0);
                  setTxt('ov-qurban', ex.qurban ?? 0);
                  setTxt('ov-zakat', ex.zakat ?? 0);
                  setTxt('ov-logs', ex.logs ?? 0);
                  setTxt('ov-balance', fmtRp(fin.ending_balance ?? 0));
                  if (ovChart) {
                    ovChart.data.datasets[0].data = [Number(fin.total_income || 0), Number(fin.total_expense || 0), Number(fin.ending_balance || 0)];
                    ovChart.update();
                  }
                  setTxt('ov-last-sync', 'Terakhir diperbarui: ' + new Date().toLocaleTimeString('id-ID'));
                } catch (e) {}
              };
              syncOverview();
              setInterval(syncOverview, 5000);
            });
          </script>

        <?php elseif ($tab === 'announcements' && $isAdmin): ?>
          <?php
            $editAnnId = (int) ($_GET['edit'] ?? 0);
            $editAnn = null;
            foreach ($announcements as $a) {
              if ((int) ($a['id'] ?? 0) === $editAnnId) { $editAnn = $a; break; }
            }
          ?>
          <div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
            <div class="lg:col-span-5 bg-white rounded-xl border border-gray-200 p-6 h-fit">
              <h2 class="font-bold text-gray-900 mb-4"><?= $editAnn ? 'Edit Warta Masjid' : 'Buat Warta Masjid' ?></h2>
              <form method="POST" class="space-y-4">
                <input type="hidden" name="action" value="<?= $editAnn ? 'update_announcement' : 'create_announcement' ?>" />
                <?php if ($editAnn): ?><input type="hidden" name="id" value="<?= (int) $editAnn['id'] ?>" /><?php endif; ?>
                <div>
                  <label class="block text-xs font-semibold text-gray-700 mb-1">Judul Warta</label>
                  <input type="text" name="title" required value="<?= e_html($editAnn['title'] ?? '') ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                </div>
                <div>
                  <label class="block text-xs font-semibold text-gray-700 mb-1">Status</label>
                  <select name="status" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm">
                    <option value="published" <?= ($editAnn['status'] ?? 'published') === 'published' ? 'selected' : '' ?>>Terbitkan (Tayang)</option>
                    <option value="draft" <?= ($editAnn['status'] ?? '') === 'draft' ? 'selected' : '' ?>>Simpan sebagai Draf</option>
                    <option value="completed" <?= ($editAnn['status'] ?? '') === 'completed' ? 'selected' : '' ?>>Selesai</option>
                  </select>
                </div>
                <div>
                  <label class="block text-xs font-semibold text-gray-700 mb-1">Tayang Sampai Tanggal (Opsional, Auto-Selesai WIB)</label>
                  <input type="date" name="expires_at" value="<?= e_html(substr((string) ($editAnn['expires_at'] ?? ''), 0, 10)) ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                </div>
                <label class="flex items-center gap-2 text-xs font-semibold text-gray-700 cursor-pointer">
                  <input type="checkbox" name="is_pinned" value="1" <?= !empty($editAnn['is_pinned']) ? 'checked' : '' ?> class="rounded border-gray-300 text-emerald-600" />
                  Sematkan di paling atas (Pin Warta Penting)
                </label>
                <div>
                  <label class="block text-xs font-semibold text-gray-700 mb-1">Isi Pengumuman</label>
                  <textarea name="content" rows="4" required class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"><?= e_html($editAnn['content'] ?? '') ?></textarea>
                </div>
                <div class="flex gap-2">
                  <button type="submit" class="flex-1 rounded-lg bg-emerald-600 hover:bg-emerald-700 text-white font-semibold py-2 text-sm"><?= $editAnn ? 'Simpan Perubahan' : 'Simpan Warta' ?></button>
                  <?php if ($editAnn): ?><a href="/panel.php?tab=announcements" class="rounded-lg border border-gray-300 px-4 py-2 text-sm font-semibold text-gray-700">Batal</a><?php endif; ?>
                </div>
              </form>
            </div>
            <?php
              $annFilter = $_GET['st'] ?? 'all';
              $cntAll = count($announcements);
              $cntPub = 0; $cntDraft = 0; $cntDone = 0;
              foreach ($announcements as $aItem) {
                $s = $aItem['status'] ?? 'published';
                if ($s === 'published') $cntPub++;
                elseif ($s === 'draft') $cntDraft++;
                else $cntDone++;
              }
              $filteredAnn = array_values(array_filter($announcements, function ($aItem) use ($annFilter) {
                $s = $aItem['status'] ?? 'published';
                if ($annFilter === 'all') return true;
                if ($annFilter === 'completed') return in_array($s, ['completed', 'archived'], true);
                return $s === $annFilter;
              }));
            ?>
            <div class="lg:col-span-7 bg-white rounded-xl border border-gray-200 divide-y divide-gray-100 min-w-0">
              <div class="px-5 py-3.5 flex flex-wrap items-center justify-between gap-2">
                <div class="font-bold text-sm text-gray-900">Daftar Warta</div>
                <div class="flex flex-wrap gap-1.5 text-[11px] font-semibold">
                  <a href="/panel.php?tab=announcements&st=all" class="px-2.5 py-1 rounded-lg <?= $annFilter === 'all' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Semua (<?= $cntAll ?>)</a>
                  <a href="/panel.php?tab=announcements&st=published" class="px-2.5 py-1 rounded-lg <?= $annFilter === 'published' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Tayang (<?= $cntPub ?>)</a>
                  <a href="/panel.php?tab=announcements&st=draft" class="px-2.5 py-1 rounded-lg <?= $annFilter === 'draft' ? 'bg-amber-500 text-white' : 'bg-gray-100 text-gray-700' ?>">Draf (<?= $cntDraft ?>)</a>
                  <a href="/panel.php?tab=announcements&st=completed" class="px-2.5 py-1 rounded-lg <?= $annFilter === 'completed' ? 'bg-gray-700 text-white' : 'bg-gray-100 text-gray-700' ?>">Selesai (<?= $cntDone ?>)</a>
                </div>
              </div>
              <?php [$__pg_ann, $__cur_ann, $__totp_ann, $__tot_ann] = paginate_items($filteredAnn, 'p', 20); ?>
              <?php foreach ($__pg_ann as $ann): ?>
                <?php
                  $annSt = $ann['status'] ?? 'published';
                  $annMap = [
                    'published' => ['label' => 'Tayang', 'cls' => 'bg-emerald-50 text-emerald-700', 'row' => ''],
                    'draft' => ['label' => 'Draf', 'cls' => 'bg-amber-50 text-amber-700', 'row' => 'bg-amber-50/20'],
                    'completed' => ['label' => 'Selesai', 'cls' => 'bg-gray-200 text-gray-700', 'row' => 'opacity-60 bg-gray-50'],
                    'archived' => ['label' => 'Selesai', 'cls' => 'bg-gray-200 text-gray-700', 'row' => 'opacity-60 bg-gray-50'],
                  ];
                  $am = $annMap[$annSt] ?? $annMap['published'];
                ?>
                <div class="p-4 flex items-start justify-between gap-4 <?= $am['row'] ?>">
                  <div>
                    <div class="flex flex-wrap items-center gap-2">
                      <?php if (!empty($ann['is_pinned'])): ?>
                        <span class="rounded-full bg-amber-100 text-amber-800 px-2 py-0.5 text-[10px] font-bold">PIN</span>
                      <?php endif; ?>
                      <span class="font-semibold text-sm text-gray-900"><?= e_html($ann['title'] ?? '-') ?></span>
                      <span class="rounded-full px-2 py-0.5 text-[10px] font-bold <?= $am['cls'] ?>"><?= e_html($am['label']) ?></span>
                    </div>
                    <p class="text-xs text-gray-500 mt-1"><?= e_html(strip_tags($ann['content'] ?? '')) ?></p>
                    <?php if (!empty($ann['expires_at'])): ?>
                      <div class="text-[11px] text-gray-400 mt-1">Tayang s/d: <?= e_html(substr((string) $ann['expires_at'], 0, 10)) ?></div>
                    <?php endif; ?>
                  </div>
                  <div class="flex items-center gap-3 shrink-0">
                    <a href="/panel.php?tab=announcements&edit=<?= (int) ($ann['id'] ?? 0) ?>" class="text-xs font-semibold text-emerald-700 hover:text-emerald-800">Edit</a>
                    <form method="POST" onsubmit="return confirm('Hapus warta ini?')">
                      <input type="hidden" name="action" value="delete_announcement" />
                      <input type="hidden" name="id" value="<?= (int) ($ann['id'] ?? 0) ?>" />
                      <button type="submit" class="text-xs font-semibold text-red-600 hover:text-red-700">Hapus</button>
                    </form>
                  </div>
                </div>
              <?php endforeach; ?>
              <?php if (empty($filteredAnn)): ?>
                <div class="px-5 py-8 text-center text-sm text-gray-400">Belum ada warta pada kategori ini.</div>
              <?php endif; ?>
              <?= render_pagination($__cur_ann, $__totp_ann, $__tot_ann, '/panel.php?tab=announcements&st=' . urlencode($annFilter), 'p') ?>
            </div>
          </div>

        <?php elseif ($tab === 'events' && $isAdmin): ?>
          <?php
            $editEvId = (int) ($_GET['edit'] ?? 0);
            $editEv = null;
            foreach ($events as $eItem) {
              if ((int) ($eItem['id'] ?? 0) === $editEvId) { $editEv = $eItem; break; }
            }
          ?>
          <div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
            <div class="lg:col-span-5 bg-white rounded-xl border border-gray-200 p-6 h-fit">
              <h2 class="font-bold text-gray-900 mb-4"><?= $editEv ? 'Edit Kegiatan / Kajian' : 'Tambah Kegiatan / Kajian' ?></h2>
              <form method="POST" class="space-y-3">
                <input type="hidden" name="action" value="<?= $editEv ? 'update_event' : 'create_event' ?>" />
                <?php if ($editEv): ?><input type="hidden" name="id" value="<?= (int) $editEv['id'] ?>" /><?php endif; ?>
                <div>
                  <label class="block text-xs font-semibold text-gray-700 mb-1">Judul Kegiatan</label>
                  <input type="text" name="title" required value="<?= e_html($editEv['title'] ?? '') ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                </div>
                <div class="grid grid-cols-2 gap-2">
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Tanggal</label>
                    <input type="date" name="event_date" required value="<?= e_html($editEv['event_date'] ?? date('Y-m-d')) ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Jam</label>
                    <input type="time" name="event_time" required value="<?= e_html(substr((string) ($editEv['event_time'] ?? '08:00'), 0, 5)) ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                </div>
                <div class="grid grid-cols-2 gap-2">
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Lokasi</label>
                    <input type="text" name="location" value="<?= e_html($editEv['location'] ?? 'Masjid BGC') ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Kuota (opsional)</label>
                    <input type="number" name="capacity" min="1" value="<?= e_html($editEv['capacity'] ?? '') ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                </div>
                <div>
                  <label class="block text-xs font-semibold text-gray-700 mb-1">Penyelenggara</label>
                  <input type="text" name="organizer" value="<?= e_html($editEv['organizer'] ?? 'DKM Masjid BGC') ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                </div>
                <div class="grid grid-cols-2 gap-2 items-center">
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Status Kegiatan</label>
                    <select name="status" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm">
                      <option value="planned" <?= ($editEv['status'] ?? 'planned') === 'planned' ? 'selected' : '' ?>>Terjadwal</option>
                      <option value="ongoing" <?= ($editEv['status'] ?? '') === 'ongoing' ? 'selected' : '' ?>>Berlangsung</option>
                      <option value="completed" <?= ($editEv['status'] ?? '') === 'completed' ? 'selected' : '' ?>>Selesai</option>
                      <option value="cancelled" <?= ($editEv['status'] ?? '') === 'cancelled' ? 'selected' : '' ?>>Dibatalkan</option>
                    </select>
                  </div>
                  <label class="flex items-center gap-2 text-xs font-semibold text-gray-700 cursor-pointer pt-5">
                    <input type="checkbox" name="is_registration_open" value="1" <?= !isset($editEv) || !empty($editEv['is_registration_open']) ? 'checked' : '' ?> class="rounded border-gray-300 text-emerald-600" />
                    Pendaftaran Dibuka
                  </label>
                </div>
                <div>
                  <label class="block text-xs font-semibold text-gray-700 mb-1">Deskripsi</label>
                  <textarea name="description" rows="3" required class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"><?= e_html($editEv['description'] ?? '') ?></textarea>
                </div>
                <div class="flex gap-2">
                  <button type="submit" class="flex-1 rounded-lg bg-emerald-600 hover:bg-emerald-700 text-white font-semibold py-2 text-sm"><?= $editEv ? 'Simpan Perubahan' : 'Simpan Kegiatan' ?></button>
                  <?php if ($editEv): ?><a href="/panel.php?tab=events" class="rounded-lg border border-gray-300 px-4 py-2 text-sm font-semibold text-gray-700">Batal</a><?php endif; ?>
                </div>
              </form>
            </div>
            <?php
              $evFilter = $_GET['st'] ?? 'all';
              $evCntAll = count($events);
              $evCntPlan = 0; $evCntDone = 0; $evCntCancel = 0;
              foreach ($events as $eIt) {
                $es = (string) ($eIt['status'] ?? 'planned');
                if ($es === 'completed') $evCntDone++;
                elseif ($es === 'cancelled') $evCntCancel++;
                else $evCntPlan++;
              }
              $filteredEvents = array_values(array_filter($events, function ($eIt) use ($evFilter) {
                $es = (string) ($eIt['status'] ?? 'planned');
                if ($evFilter === 'all') return true;
                if ($evFilter === 'planned') return in_array($es, ['planned', 'ongoing'], true);
                return $es === $evFilter;
              }));
            ?>
            <div class="lg:col-span-7 bg-white rounded-xl border border-gray-200 divide-y divide-gray-100 min-w-0">
              <div class="px-5 py-3.5 flex flex-wrap items-center justify-between gap-2">
                <div class="font-bold text-sm text-gray-900">Daftar Kegiatan</div>
                <div class="flex flex-wrap gap-1.5 text-[11px] font-semibold">
                  <a href="/panel.php?tab=events&st=all" class="px-2.5 py-1 rounded-lg <?= $evFilter === 'all' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Semua (<?= $evCntAll ?>)</a>
                  <a href="/panel.php?tab=events&st=planned" class="px-2.5 py-1 rounded-lg <?= $evFilter === 'planned' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Terjadwal (<?= $evCntPlan ?>)</a>
                  <a href="/panel.php?tab=events&st=completed" class="px-2.5 py-1 rounded-lg <?= $evFilter === 'completed' ? 'bg-gray-700 text-white' : 'bg-gray-100 text-gray-700' ?>">Selesai (<?= $evCntDone ?>)</a>
                  <a href="/panel.php?tab=events&st=cancelled" class="px-2.5 py-1 rounded-lg <?= $evFilter === 'cancelled' ? 'bg-red-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Dibatalkan (<?= $evCntCancel ?>)</a>
                </div>
              </div>
              <?php if (empty($filteredEvents)): ?>
                <div class="p-6 text-center text-xs text-gray-400">Belum ada kegiatan pada kategori ini.</div>
              <?php endif; ?>
              <?php [$__pg_events, $__cur_events, $__totp_events, $__tot_events] = paginate_items($filteredEvents, 'p', 20); ?>
              <?php foreach ($__pg_events as $ev): ?>
                <?php
                  $evCountRes = api_request('GET', '/admin/events/' . (int) ($ev['id'] ?? 0) . '/participants', null, $token);
                  $evCount = is_array($evCountRes['data'] ?? null) ? count($evCountRes['data']) : 0;
                  $evStatus = (string) ($ev['status'] ?? 'planned');
                  $evMuted = in_array($evStatus, ['completed', 'cancelled'], true);
                  $evBadge = match ($evStatus) {
                    'completed' => ['label' => 'Selesai', 'cls' => 'bg-gray-200 text-gray-700'],
                    'cancelled' => ['label' => 'Dibatalkan', 'cls' => 'bg-red-100 text-red-600'],
                    'ongoing' => ['label' => 'Berlangsung', 'cls' => 'bg-blue-100 text-blue-700'],
                    default => ['label' => 'Terjadwal', 'cls' => 'bg-emerald-100 text-emerald-700'],
                  };
                ?>
                <div class="p-4 space-y-2 <?= $evMuted ? 'opacity-60 bg-gray-50' : '' ?>">
                  <div class="flex items-start justify-between gap-4">
                    <div>
                      <div class="flex flex-wrap items-center gap-2">
                        <span class="font-semibold text-sm text-gray-900"><?= e_html($ev['title'] ?? '-') ?></span>
                        <span class="rounded-full px-2 py-0.5 text-[10px] font-bold <?= $evBadge['cls'] ?>"><?= e_html($evBadge['label']) ?></span>
                        <?php if (empty($ev['is_registration_open']) && !$evMuted): ?>
                          <span class="rounded-full px-2 py-0.5 text-[10px] font-bold bg-amber-100 text-amber-800">Pendaftaran Tutup</span>
                        <?php endif; ?>
                      </div>
                      <p class="text-xs text-gray-500 mt-1"><?= e_html(strip_tags($ev['description'] ?? '')) ?></p>
                      <div class="text-xs text-gray-500 mt-1">
                        <?= $evCount ?> pendaftar • <?= e_html($ev['event_date'] ?? '') ?>, <?= e_html($ev['event_time'] ?? '') ?>
                      </div>
                    </div>
                    <div class="flex items-center gap-3 shrink-0">
                      <a href="/panel.php?tab=events&participants=<?= (int) ($ev['id'] ?? 0) ?>#daftar-pendaftar" class="inline-flex items-center rounded-lg bg-indigo-50 px-3 py-1.5 text-xs font-semibold text-indigo-700 hover:bg-indigo-100">Lihat Pendaftar (<?= $evCount ?>)</a>
                      <a href="/panel.php?tab=events&edit=<?= (int) ($ev['id'] ?? 0) ?>" class="text-xs font-semibold text-emerald-700 hover:text-emerald-800">Edit</a>
                      <form method="POST" onsubmit="return confirm('Hapus kegiatan ini?')">
                        <input type="hidden" name="action" value="delete_event" />
                        <input type="hidden" name="id" value="<?= (int) ($ev['id'] ?? 0) ?>" />
                        <button type="submit" class="text-xs font-semibold text-red-600 hover:text-red-700">Hapus</button>
                      </form>
                    </div>
                  </div>
                </div>
              <?php endforeach; ?>
              <?= render_pagination($__cur_events, $__totp_events, $__tot_events, '/panel.php?tab=events&st=' . urlencode($evFilter), 'p') ?>
            </div>
          </div>
          <?php
            $viewPartEvId = (int) ($_GET['participants'] ?? 0);
            if ($viewPartEvId > 0):
              $evPartsRes = api_request('GET', "/admin/events/{$viewPartEvId}/participants", null, $token);
              $evParts = is_array($evPartsRes['data'] ?? null) ? $evPartsRes['data'] : [];
              $evPartsError = empty($evPartsRes['success']) ? ($evPartsRes['message'] ?? 'Gagal memuat daftar pendaftar.') : null;
          ?>
            <div id="daftar-pendaftar" class="bg-white rounded-xl border border-gray-200 mt-6 overflow-hidden scroll-mt-20">
              <?php
                $viewEvent = null;
                foreach ($events as $evItem) {
                  if ((int) ($evItem['id'] ?? 0) === $viewPartEvId) { $viewEvent = $evItem; break; }
                }
              ?>
              <div class="px-6 py-4 border-b border-gray-200 flex items-start justify-between gap-4">
                <div>
                  <span class="font-bold text-gray-900">Daftar Pendaftar Kegiatan (<?= count($evParts) ?> Jamaah)</span>
                  <div class="text-sm text-gray-500 mt-0.5"><?= e_html($viewEvent['title'] ?? ('Kegiatan #' . $viewPartEvId)) ?></div>
                  <div class="inline-flex mt-2 rounded-lg bg-emerald-50 px-2.5 py-1 text-xs font-bold text-emerald-700"><?= isset($viewEvent['capacity']) && $viewEvent['capacity'] !== null ? 'Kuota: ' . (int) $viewEvent['capacity'] : '' ?></div>
                </div>
                <a href="/panel.php?tab=events" class="shrink-0 rounded-lg border border-gray-300 px-3 py-1.5 text-xs font-semibold text-gray-600 hover:bg-gray-50">Tutup</a>
              </div>
              <div class="divide-y divide-gray-100">
                <?php if (!empty($evPartsError)): ?>
                  <div class="p-6 text-center text-xs text-red-600"><?= e_html($evPartsError) ?></div>
                <?php elseif (empty($evParts)): ?>
                  <div class="p-8 text-center text-sm text-gray-400">Belum ada jamaah yang mendaftar pada kegiatan ini.</div>
                <?php endif; ?>
                <?php foreach ($evParts as $epIndex => $ep): ?>
                  <?php
                    $epUser = is_array($ep['user'] ?? null) ? $ep['user'] : [];
                    $epName = $epUser['name'] ?? $ep['name'] ?? 'Jamaah';
                    $epEmail = $epUser['email'] ?? $ep['email'] ?? '-';
                    $epPhone = $epUser['phone'] ?? $ep['phone'] ?? '-';
                  ?>
                  <div class="px-6 py-4 flex items-start gap-4">
                    <div class="flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-emerald-700 text-sm font-bold text-white"><?= (int) $epIndex + 1 ?></div>
                    <div class="min-w-0 flex-1">
                      <div class="font-bold text-sm text-gray-900"><?= e_html($epName) ?></div>
                      <div class="mt-1 text-xs text-gray-600">Email: <?= e_html($epEmail) ?></div>
                      <div class="mt-0.5 text-xs font-medium text-emerald-700">No. HP / WA: <?= e_html($epPhone) ?></div>
                      <?php if (!empty($ep['registered_at'])): ?>
                        <div class="mt-0.5 text-xs text-gray-400">Waktu Daftar: <?= e_html(date('d-m-Y H:i', strtotime($ep['registered_at']))) ?> WIB</div>
                      <?php endif; ?>
                    </div>
                    <?php $epSt = strtolower((string) ($ep['status'] ?? 'registered')); ?>
                    <div class="flex flex-wrap items-center gap-2 shrink-0">
                      <span class="rounded-full <?= $epSt === 'attended' ? 'bg-blue-100 text-blue-700' : (in_array(($viewEvent['status'] ?? ''), ['completed', 'cancelled'], true) ? 'bg-gray-200 text-gray-700' : 'bg-emerald-100 text-emerald-700') ?> px-2.5 py-1 text-[10px] font-bold">
                        <?= $epSt === 'attended' ? 'Hadir' : (($viewEvent['status'] ?? '') === 'cancelled' ? 'Dibatalkan' : (($viewEvent['status'] ?? '') === 'completed' ? 'Selesai' : 'Terdaftar')) ?>
                      </span>
                      <form method="POST">
                        <input type="hidden" name="action" value="update_event_registration_status" />
                        <input type="hidden" name="reg_id" value="<?= (int) ($ep['id'] ?? 0) ?>" />
                        <input type="hidden" name="event_id" value="<?= (int) $viewPartEvId ?>" />
                        <input type="hidden" name="status" value="<?= $epSt === 'attended' ? 'registered' : 'attended' ?>" />
                        <button type="submit" class="rounded-lg border border-blue-200 text-blue-700 hover:bg-blue-50 px-2 py-1 text-[11px] font-semibold"><?= $epSt === 'attended' ? 'Batal Hadir' : 'Tandai Hadir' ?></button>
                      </form>
                      <form method="POST" onsubmit="return confirm('Hapus pendaftar ini dari kegiatan?')">
                        <input type="hidden" name="action" value="delete_event_registration" />
                        <input type="hidden" name="reg_id" value="<?= (int) ($ep['id'] ?? 0) ?>" />
                        <input type="hidden" name="event_id" value="<?= (int) $viewPartEvId ?>" />
                        <button type="submit" class="rounded-lg border border-red-200 text-red-600 hover:bg-red-50 px-2 py-1 text-[11px] font-semibold">Hapus</button>
                      </form>
                    </div>
                  </div>
                <?php endforeach; ?>
              </div>
            </div>
          <?php endif; ?>

        <?php elseif ($tab === 'campaigns' && $isAdmin): ?>
          <?php
            $editCampId = (int) ($_GET['edit'] ?? 0);
            $editCamp = null;
            foreach ($campaigns as $cItem) {
              if ((int) ($cItem['id'] ?? 0) === $editCampId) { $editCamp = $cItem; break; }
            }
          ?>
          <div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
            <div class="lg:col-span-5 bg-white rounded-xl border border-gray-200 p-6 h-fit">
              <h2 class="font-bold text-gray-900 mb-4"><?= $editCamp ? 'Edit Kampanye Donasi' : 'Buat Kampanye Donasi' ?></h2>
              <form method="POST" class="space-y-3">
                <input type="hidden" name="action" value="<?= $editCamp ? 'update_campaign' : 'create_campaign' ?>" />
                <?php if ($editCamp): ?><input type="hidden" name="id" value="<?= (int) $editCamp['id'] ?>" /><?php endif; ?>
                <div>
                  <label class="block text-xs font-semibold text-gray-700 mb-1">Judul Kampanye</label>
                  <input type="text" name="title" required value="<?= e_html($editCamp['title'] ?? '') ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                </div>
                <div>
                  <label class="block text-xs font-semibold text-gray-700 mb-1">Target Dana (Rp)</label>
                  <input type="number" name="target_amount" required min="1000" value="<?= e_html($editCamp['target_amount'] ?? '') ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                </div>
                <div class="grid grid-cols-2 gap-2">
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Mulai</label>
                    <input type="date" name="start_date" required value="<?= e_html($editCamp['start_date'] ?? date('Y-m-d')) ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Selesai (opsional)</label>
                    <input type="date" name="end_date" value="<?= e_html($editCamp['end_date'] ?? '') ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                </div>
                <div>
                  <label class="block text-xs font-semibold text-gray-700 mb-1">Status Kampanye</label>
                  <select name="status" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm">
                    <option value="active" <?= ($editCamp['status'] ?? 'active') === 'active' ? 'selected' : '' ?>>Aktif (Buka Donasi)</option>
                    <option value="completed" <?= ($editCamp['status'] ?? '') === 'completed' ? 'selected' : '' ?>>Selesai</option>
                  </select>
                </div>
                <div>
                  <label class="block text-xs font-semibold text-gray-700 mb-1">Deskripsi</label>
                  <textarea name="description" rows="3" required class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"><?= e_html($editCamp['description'] ?? '') ?></textarea>
                </div>
                <div class="flex gap-2">
                  <button type="submit" class="flex-1 rounded-lg bg-emerald-600 hover:bg-emerald-700 text-white font-semibold py-2 text-sm"><?= $editCamp ? 'Simpan Perubahan' : 'Buat Kampanye' ?></button>
                  <?php if ($editCamp): ?><a href="/panel.php?tab=campaigns" class="rounded-lg border border-gray-300 px-4 py-2 text-sm font-semibold text-gray-700">Batal</a><?php endif; ?>
                </div>
              </form>
            </div>
            <?php
              $campFilter = $_GET['st'] ?? 'all';
              $campCntAll = count($campaigns);
              $campCntAct = 0; $campCntDone = 0;
              foreach ($campaigns as $cIt) {
                $cs = strtolower((string) ($cIt['status'] ?? 'active'));
                if ($cs === 'completed') $campCntDone++;
                else $campCntAct++;
              }
              $filteredCamps = array_values(array_filter($campaigns, function ($cIt) use ($campFilter) {
                $cs = strtolower((string) ($cIt['status'] ?? 'active'));
                if ($campFilter === 'all') return true;
                if ($campFilter === 'completed') return $cs === 'completed';
                return $cs !== 'completed';
              }));
            ?>
            <div class="lg:col-span-7 bg-white rounded-xl border border-gray-200 divide-y divide-gray-100 min-w-0">
              <div class="px-5 py-3.5 flex flex-wrap items-center justify-between gap-2">
                <div class="font-bold text-sm text-gray-900">Daftar Kampanye Donasi</div>
                <div class="flex flex-wrap gap-1.5 text-[11px] font-semibold">
                  <a href="/panel.php?tab=campaigns&st=all" class="px-2.5 py-1 rounded-lg <?= $campFilter === 'all' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Semua (<?= $campCntAll ?>)</a>
                  <a href="/panel.php?tab=campaigns&st=active" class="px-2.5 py-1 rounded-lg <?= $campFilter === 'active' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Aktif (<?= $campCntAct ?>)</a>
                  <a href="/panel.php?tab=campaigns&st=completed" class="px-2.5 py-1 rounded-lg <?= $campFilter === 'completed' ? 'bg-gray-700 text-white' : 'bg-gray-100 text-gray-700' ?>">Selesai (<?= $campCntDone ?>)</a>
                </div>
              </div>
              <?php [$__pg_campaigns, $__cur_campaigns, $__totp_campaigns, $__tot_campaigns] = paginate_items($filteredCamps, 'p', 20); ?>
              <?php foreach ($__pg_campaigns as $c): ?>
                <?php
                  $cSt = strtolower((string) ($c['status'] ?? 'active'));
                  $cDone = ($cSt === 'completed');
                  $cCol = (float) ($c['collected_amount'] ?? 0);
                  $cTgt = max(1, (float) ($c['target_amount'] ?? 1));
                  $cPct = min(100, round(($cCol / $cTgt) * 100));
                ?>
                <div class="p-4 space-y-2 <?= $cDone ? 'opacity-60 bg-gray-50' : '' ?>">
                  <div class="flex justify-between items-start gap-4">
                    <div class="min-w-0 flex-1">
                      <div class="flex flex-wrap items-center gap-2">
                        <span class="font-semibold text-sm text-gray-900"><?= e_html($c['title'] ?? '-') ?></span>
                        <span class="rounded-full px-2 py-0.5 text-[10px] font-bold <?= $cDone ? 'bg-gray-200 text-gray-700' : 'bg-emerald-50 text-emerald-700' ?>"><?= $cDone ? 'Selesai' : 'Aktif' ?></span>
                      </div>
                      <div class="text-xs text-gray-500 mt-1">
                        Terkumpul <?= format_rupiah($cCol) ?> / <?= format_rupiah($c['target_amount'] ?? 0) ?> (<?= $cPct ?>%)
                        • Tersalurkan <strong class="text-emerald-700"><?= format_rupiah($c['disbursed_amount'] ?? 0) ?></strong>
                        • Sisa <strong class="text-amber-700"><?= format_rupiah($c['remaining_amount'] ?? max(0, $cCol - (float) ($c['disbursed_amount'] ?? 0))) ?></strong>
                      </div>
                      <div class="w-full bg-gray-200 rounded-full h-1.5 mt-1.5 overflow-hidden">
                        <div class="h-1.5 rounded-full <?= $cDone ? 'bg-gray-500' : 'bg-emerald-600' ?>" style="width: <?= $cPct ?>%"></div>
                      </div>
                    </div>
                    <div class="flex items-center gap-3 shrink-0">
                      <a href="/panel.php?tab=campaigns&edit=<?= (int) ($c['id'] ?? 0) ?>" class="text-xs font-semibold text-emerald-700 hover:text-emerald-800">Edit</a>
                      <form method="POST" onsubmit="return confirm('Hapus kampanye ini beserta data donasinya?')">
                        <input type="hidden" name="action" value="delete_campaign" />
                        <input type="hidden" name="id" value="<?= (int) ($c['id'] ?? 0) ?>" />
                        <button type="submit" class="text-xs font-semibold text-red-600 hover:text-red-700">Hapus</button>
                      </form>
                    </div>
                  </div>
                  <?php if ($cDone): ?>
                    <div class="pt-2 border-t border-gray-200/70 flex flex-wrap items-center gap-3 text-[11px]">
                      <?php if (!empty($c['before_image_path'])): ?>
                        <a href="<?= e_html(storage_url($c['before_image_path'])) ?>" target="_blank" class="text-emerald-700 font-semibold underline">Foto Before</a>
                      <?php endif; ?>
                      <?php if (!empty($c['after_image_path'])): ?>
                        <a href="<?= e_html(storage_url($c['after_image_path'])) ?>" target="_blank" class="text-emerald-700 font-semibold underline">Foto After</a>
                      <?php endif; ?>
                      <form method="POST" enctype="multipart/form-data" class="flex flex-wrap items-center gap-1.5">
                        <input type="hidden" name="action" value="upload_before_after" />
                        <input type="hidden" name="entity" value="campaign" />
                        <input type="hidden" name="entity_id" value="<?= (int) ($c['id'] ?? 0) ?>" />
                        <input type="hidden" name="redirect_tab" value="campaigns" />
                        <select name="kind" class="rounded border border-gray-300 px-1.5 py-0.5 text-[11px]">
                          <option value="before">Before</option>
                          <option value="after">After</option>
                        </select>
                        <input type="file" name="photo" accept="image/*" required class="text-[11px] text-gray-500 w-36" />
                        <button type="submit" class="rounded bg-gray-800 text-white px-2 py-0.5 text-[11px] font-semibold">Upload</button>
                      </form>
                    </div>
                  <?php endif; ?>
                </div>
              <?php endforeach; ?>
              <?php if (empty($filteredCamps)): ?>
                <div class="px-5 py-8 text-center text-sm text-gray-400">Belum ada kampanye pada kategori ini.</div>
              <?php endif; ?>
              <?= render_pagination($__cur_campaigns, $__totp_campaigns, $__tot_campaigns, '/panel.php?tab=campaigns&st=' . urlencode($campFilter), 'p') ?>
            </div>
          </div>

          <div class="grid grid-cols-1 lg:grid-cols-12 gap-6 mt-6">
            <div class="lg:col-span-5 bg-white rounded-xl border border-gray-200 p-6 h-fit">
              <h2 class="font-bold text-gray-900 mb-1">Catat Penyaluran Dana Kampanye</h2>
              <p class="text-xs text-gray-500 mb-4">Tercatat di laporan keuangan (PDF/Excel) &amp; Jejak Amanah. Tidak dapat melebihi sisa dana terkumpul.</p>
              <form method="POST" class="space-y-3">
                <input type="hidden" name="action" value="create_campaign_distribution" />
                <div>
                  <label class="block text-xs font-semibold text-gray-700 mb-1">Pilih Kampanye Donasi</label>
                  <select name="campaign_id" required class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm">
                    <option value="">-- Pilih Kampanye --</option>
                    <?php foreach ($campaigns as $cOpt): ?>
                      <?php
                        $cOptCol = (float) ($cOpt['collected_amount'] ?? 0);
                        $cOptDis = (float) ($cOpt['disbursed_amount'] ?? 0);
                        $cOptRem = max(0, $cOptCol - $cOptDis);
                      ?>
                      <option value="<?= (int) $cOpt['id'] ?>">
                        <?= e_html($cOpt['title'] ?? '-') ?> (Sisa: <?= format_rupiah($cOptRem) ?>)
                      </option>
                    <?php endforeach; ?>
                  </select>
                </div>
                <div class="grid grid-cols-2 gap-2">
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Nominal Disalurkan (Rp)</label>
                    <input type="number" name="amount_used" required min="1000" step="1000" placeholder="100000" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Tanggal Penyaluran</label>
                    <input type="date" name="realization_date" required value="<?= date('Y-m-d') ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                </div>
                <div>
                  <label class="block text-xs font-semibold text-gray-700 mb-1">Keterangan Penyaluran</label>
                  <input type="text" name="description" required placeholder="Misal: Pembelian komponen / penyerahan ke penerima" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                </div>
                <div>
                  <label class="block text-xs font-semibold text-gray-700 mb-1">Catatan (opsional)</label>
                  <textarea name="notes" rows="2" placeholder="Nomor kwitansi / penerima / rincian" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"></textarea>
                </div>
                <button type="submit" class="w-full rounded-lg bg-emerald-600 hover:bg-emerald-700 text-white font-semibold py-2 text-sm">Simpan Penyaluran Dana</button>
              </form>
            </div>
            <div class="lg:col-span-7 bg-white rounded-xl border border-gray-200 divide-y divide-gray-100 min-w-0">
              <div class="px-5 py-3.5 font-bold text-sm text-gray-900">Riwayat Penyaluran Dana Kampanye (<?= count($campaignDistributions) ?>)</div>
              <?php foreach ($campaignDistributions as $cd): ?>
                <div class="p-4 flex justify-between items-start gap-4">
                  <div class="min-w-0">
                    <div class="font-semibold text-sm text-gray-900"><?= e_html($cd['campaign_title'] ?? '-') ?></div>
                    <div class="text-xs text-gray-700 mt-0.5"><?= e_html($cd['description'] ?? '-') ?></div>
                    <div class="text-xs text-gray-500 mt-0.5">
                      <strong class="text-emerald-700"><?= format_rupiah($cd['amount_used'] ?? 0) ?></strong> • <?= e_html(substr((string) ($cd['realization_date'] ?? ''), 0, 10)) ?>
                      <?php if (!empty($cd['notes'])): ?> • <?= e_html($cd['notes']) ?><?php endif; ?>
                    </div>
                  </div>
                  <form method="POST" onsubmit="return confirm('Hapus catatan penyaluran ini?')">
                    <input type="hidden" name="action" value="delete_campaign_distribution" />
                    <input type="hidden" name="id" value="<?= (int) ($cd['id'] ?? 0) ?>" />
                    <button type="submit" class="text-xs font-semibold text-red-600 hover:text-red-700">Hapus</button>
                  </form>
                </div>
              <?php endforeach; ?>
              <?php if (empty($campaignDistributions)): ?>
                <div class="px-5 py-8 text-center text-sm text-gray-400">Belum ada penyaluran dana kampanye yang dicatat.</div>
              <?php endif; ?>
            </div>
          </div>

          <div class="bg-white rounded-xl border border-gray-200 overflow-hidden mt-6">
            <div class="px-6 py-4 border-b border-gray-200 font-bold text-gray-900">Daftar Transaksi Donasi Masuk &amp; Invoice</div>
            <div class="overflow-x-auto">
              <table class="w-full text-sm text-left">
                <thead class="bg-gray-50 text-xs uppercase text-gray-500 border-b border-gray-200">
                  <tr>
                    <th class="px-5 py-3">Donatur &amp; Kampanye</th>
                    <th class="px-5 py-3">Nominal</th>
                    <th class="px-5 py-3">Status</th>
                    <th class="px-5 py-3">Aksi &amp; Invoice</th>
                  </tr>
                </thead>
                <tbody class="divide-y divide-gray-100">
                  <?php [$__pg_dons, $__cur_dons, $__totp_dons, $__tot_dons] = paginate_items($donationsList, 'p_don', 20); ?>
                  <?php foreach ($__pg_dons as $don): ?>
                    <?php
                      $donSt = strtolower((string) ($don['payment_status'] ?? 'pending'));
                      $isDonPaid = in_array($donSt, ['paid', 'success', 'settlement'], true);
                      $isDonCancelled = in_array($donSt, ['cancelled', 'failed', 'expired'], true);
                      $donCampDone = strtolower((string) ($don['campaign_status'] ?? 'active')) === 'completed';
                      $donOrderId = trim((string) ($don['order_id'] ?? ($don['midtrans_order_id'] ?? '')));
                      $donFormId = 'don-form-' . (int) ($don['id'] ?? 0);
                    ?>
                    <tr class="<?= $donCampDone ? 'opacity-60 bg-gray-50' : '' ?>">
                      <td class="px-5 py-3.5">
                        <div class="font-semibold text-gray-900"><?= e_html($don['donor_name'] ?? 'Hamba Allah') ?></div>
                        <div class="text-xs text-gray-500"><?= e_html($don['campaign_title'] ?? '-') ?><?= $donOrderId !== '' ? ' • ' . e_html($donOrderId) : '' ?></div>
                      </td>
                      <td class="px-5 py-3.5">
                        <div class="font-bold text-emerald-700 mb-1"><?= format_rupiah($don['amount'] ?? 0) ?></div>
                        <input type="number" name="amount" form="<?= e_html($donFormId) ?>" min="1000" step="500" value="<?= (int) round((float) ($don['amount'] ?? 0)) ?>" class="w-28 rounded-lg border border-gray-300 px-2 py-1 text-xs text-gray-800" title="Edit nominal donasi" />
                      </td>
                      <td class="px-5 py-3.5">
                        <form id="<?= e_html($donFormId) ?>" method="POST" class="flex items-center gap-1.5">
                          <input type="hidden" name="action" value="update_donation_status" />
                          <input type="hidden" name="id" value="<?= (int) ($don['id'] ?? 0) ?>" />
                          <select name="status" class="rounded-lg border border-gray-300 px-2 py-1 text-xs font-semibold <?= $isDonPaid ? 'text-emerald-700 bg-emerald-50 border-emerald-200' : ($isDonCancelled ? 'text-red-700 bg-red-50 border-red-200' : 'text-amber-700 bg-amber-50 border-amber-200') ?>">
                            <option value="pending" <?= (!$isDonPaid && !$isDonCancelled) ? 'selected' : '' ?>>PENDING</option>
                            <option value="success" <?= $isDonPaid ? 'selected' : '' ?>>PAID / LUNAS</option>
                            <option value="cancelled" <?= $isDonCancelled ? 'selected' : '' ?>>CANCELLED</option>
                          </select>
                          <button type="submit" class="rounded-lg bg-emerald-600 hover:bg-emerald-700 text-white px-2.5 py-1 text-xs font-semibold">Simpan</button>
                        </form>
                      </td>
                      <td class="px-5 py-3.5">
                        <div class="flex flex-wrap items-center gap-2.5">
                          <?php if ($donOrderId !== ''): ?>
                            <a href="/invoice.php?type=donation&amp;order_id=<?= urlencode($donOrderId) ?>" target="_blank" class="rounded-lg border border-indigo-200 bg-indigo-50 px-2.5 py-1 text-xs font-semibold text-indigo-700 hover:bg-indigo-100">Invoice PDF</a>
                          <?php endif; ?>
                          <form method="POST" onsubmit="return confirm('Hapus transaksi donasi ini?')">
                            <input type="hidden" name="action" value="delete_donation" />
                            <input type="hidden" name="id" value="<?= (int) ($don['id'] ?? 0) ?>" />
                            <button type="submit" class="text-xs font-semibold text-red-600 hover:underline">Hapus</button>
                          </form>
                        </div>
                      </td>
                    </tr>
                  <?php endforeach; ?>
                  <?php if (empty($donationsList)): ?>
                    <tr><td colspan="4" class="px-6 py-8 text-center text-gray-400">Belum ada transaksi donasi masuk.</td></tr>
                  <?php endif; ?>
                </tbody>
              </table>
            </div>
            <?= render_pagination($__cur_dons, $__totp_dons, $__tot_dons, '/panel.php?tab=campaigns&st=' . urlencode($campFilter), 'p_don') ?>
          </div>

        <?php elseif ($tab === 'qurban' && $isAdmin): ?>
          <?php $sub = $_GET['sub'] ?? 'packages'; ?>
          <div class="flex flex-wrap gap-2 mb-6">
            <a href="/panel.php?tab=qurban&sub=packages" class="rounded-lg px-3 py-2 text-xs font-semibold <?= $sub === 'packages' ? 'bg-emerald-600 text-white' : 'bg-white border border-gray-200 text-gray-700' ?>">Paket Qurban</a>
            <a href="/panel.php?tab=qurban&sub=animals" class="rounded-lg px-3 py-2 text-xs font-semibold <?= $sub === 'animals' ? 'bg-emerald-600 text-white' : 'bg-white border border-gray-200 text-gray-700' ?>">Hewan Qurban</a>
            <a href="/panel.php?tab=qurban&sub=participants" class="rounded-lg px-3 py-2 text-xs font-semibold <?= $sub === 'participants' ? 'bg-emerald-600 text-white' : 'bg-white border border-gray-200 text-gray-700' ?>">Peserta</a>
            <a href="/panel.php?tab=qurban&sub=distributions" class="rounded-lg px-3 py-2 text-xs font-semibold <?= $sub === 'distributions' ? 'bg-emerald-600 text-white' : 'bg-white border border-gray-200 text-gray-700' ?>">Distribusi</a>
          </div>

          <?php if ($sub === 'packages'): ?>
            <?php
              $editPkgId = (int) ($_GET['edit'] ?? 0);
              $editPkg = null;
              foreach ($qurbanPackages as $pItem) {
                if ((int) ($pItem['id'] ?? 0) === $editPkgId) { $editPkg = $pItem; break; }
              }
            ?>
            <div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
              <div class="lg:col-span-5 bg-white rounded-xl border border-gray-200 p-6 h-fit">
                <h2 class="font-bold text-gray-900 mb-4"><?= $editPkg ? 'Edit Paket Qurban' : 'Tambah Paket Qurban' ?></h2>
                <form method="POST" class="space-y-3">
                  <input type="hidden" name="action" value="save_qurban_package" />
                  <?php if ($editPkg): ?><input type="hidden" name="id" value="<?= (int) $editPkg['id'] ?>" /><?php endif; ?>
                  <input type="text" name="name" required value="<?= e_html($editPkg['name'] ?? '') ?>" placeholder="Nama Paket" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  <select name="animal_type" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm">
                    <option value="kambing" <?= ($editPkg['animal_type'] ?? 'kambing') === 'kambing' ? 'selected' : '' ?>>Kambing</option>
                    <option value="domba" <?= ($editPkg['animal_type'] ?? '') === 'domba' ? 'selected' : '' ?>>Domba</option>
                    <option value="sapi" <?= ($editPkg['animal_type'] ?? '') === 'sapi' ? 'selected' : '' ?>>Sapi</option>
                  </select>
                  <input type="number" name="price" min="0" required value="<?= e_html((string) ($editPkg['price'] ?? '')) ?>" placeholder="Harga (Rp)" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  <div class="grid grid-cols-2 gap-2"><input type="number" name="quota" min="1" value="<?= (int) ($editPkg['quota'] ?? 10) ?>" required placeholder="Kuota" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" /><input type="number" name="max_shares" min="1" value="<?= (int) ($editPkg['max_shares'] ?? 1) ?>" required placeholder="Max Bagian" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" /></div>
                  <textarea name="description" rows="3" required placeholder="Deskripsi paket" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"><?= e_html($editPkg['description'] ?? '') ?></textarea>
                  <div class="flex gap-2">
                    <button type="submit" class="flex-1 rounded-lg bg-emerald-600 text-white font-semibold py-2 text-sm"><?= $editPkg ? 'Update Paket' : 'Simpan Paket' ?></button>
                    <?php if ($editPkg): ?><a href="/panel.php?tab=qurban&sub=packages" class="rounded-lg border border-gray-300 px-3 py-2 text-sm font-semibold text-gray-700">Batal</a><?php endif; ?>
                  </div>
                </form>
              </div>
              <div class="lg:col-span-7 bg-white rounded-xl border border-gray-200 divide-y divide-gray-100 min-w-0">
                <div class="px-5 py-3.5 font-bold text-sm text-gray-900">Daftar Paket Qurban</div>
                <?php [$__pg_qurbanPackages, $__cur_qurbanPackages, $__totp_qurbanPackages, $__tot_qurbanPackages] = paginate_items($qurbanPackages, 'p', 20); ?>
                <?php foreach ($__pg_qurbanPackages as $pkg): ?>
                  <div class="p-4 flex justify-between items-start gap-4"><div><div class="font-semibold text-sm text-gray-900"><?= e_html($pkg['name'] ?? '-') ?> — <?= e_html($pkg['animal_type'] ?? '-') ?></div><div class="text-xs text-gray-500 mt-1"><?= e_html($pkg['description'] ?? '') ?></div><div class="text-xs text-emerald-700 font-semibold mt-1"><?= format_rupiah($pkg['price'] ?? 0) ?> • Kuota <?= (int) ($pkg['remaining_quota'] ?? $pkg['quota'] ?? 0) ?>/<?= (int) ($pkg['quota'] ?? 0) ?></div></div><div class="flex items-center gap-3 shrink-0"><a href="/panel.php?tab=qurban&sub=packages&edit=<?= (int) ($pkg['id'] ?? 0) ?>" class="text-xs font-semibold text-emerald-700 hover:text-emerald-800">Edit</a><form method="POST" onsubmit="return confirm('Hapus paket qurban ini?')"><input type="hidden" name="action" value="delete_qurban_package" /><input type="hidden" name="id" value="<?= (int) ($pkg['id'] ?? 0) ?>" /><button type="submit" class="text-xs font-semibold text-red-600">Hapus</button></form></div></div>
                <?php endforeach; ?>
                <?= render_pagination($__cur_qurbanPackages, $__totp_qurbanPackages, $__tot_qurbanPackages, '/panel.php?tab=qurban&sub=packages', 'p') ?>
                <?php if (empty($qurbanPackages)): ?><div class="px-5 py-8 text-center text-sm text-gray-400">Belum ada paket qurban.</div><?php endif; ?>
              </div>
            </div>

          <?php elseif ($sub === 'animals'): ?>
            <?php
              $editAnId = (int) ($_GET['edit'] ?? 0);
              $editAn = null;
              foreach ($qurbanAnimals as $aItem) {
                if ((int) ($aItem['id'] ?? 0) === $editAnId) { $editAn = $aItem; break; }
              }
            ?>
            <div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
              <div class="lg:col-span-5 bg-white rounded-xl border border-gray-200 p-6 h-fit">
                <h2 class="font-bold text-gray-900 mb-4"><?= $editAn ? 'Edit Fisik Hewan Qurban' : 'Tambah Fisik Hewan Qurban' ?></h2>
                <form method="POST" class="space-y-3">
                  <input type="hidden" name="action" value="save_qurban_animal" />
                  <?php if ($editAn): ?><input type="hidden" name="id" value="<?= (int) $editAn['id'] ?>" /><?php endif; ?>
                  <select name="package_id" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm">
                    <option value="">-- Kaitkan ke Paket Qurban (Opsional) --</option>
                    <?php foreach ($qurbanPackages as $qp): ?>
                      <option value="<?= (int) $qp['id'] ?>" <?= (int) ($editAn['package_id'] ?? 0) === (int) $qp['id'] ? 'selected' : '' ?>><?= e_html($qp['name'] ?? '-') ?> (<?= strtoupper(e_html($qp['animal_type'] ?? '-')) ?>)</option>
                    <?php endforeach; ?>
                  </select>
                  <select name="animal_type" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm">
                    <option value="kambing" <?= ($editAn['animal_type'] ?? 'kambing') === 'kambing' ? 'selected' : '' ?>>Kambing</option>
                    <option value="domba" <?= ($editAn['animal_type'] ?? '') === 'domba' ? 'selected' : '' ?>>Domba</option>
                    <option value="sapi" <?= ($editAn['animal_type'] ?? '') === 'sapi' ? 'selected' : '' ?>>Sapi</option>
                  </select>
                  <input type="text" name="tag_number" required value="<?= e_html($editAn['tag_number'] ?? '') ?>" placeholder="Nomor Tag / Eartag" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  <input type="number" name="weight_kg" min="0" step="0.01" required value="<?= e_html((string) ($editAn['weight_kg'] ?? '')) ?>" placeholder="Berat (kg)" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  <select name="health_status" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm">
                    <option value="sehat" <?= ($editAn['health_status'] ?? 'sehat') === 'sehat' ? 'selected' : '' ?>>Sehat</option>
                    <option value="cacat_ringan" <?= ($editAn['health_status'] ?? '') === 'cacat_ringan' ? 'selected' : '' ?>>Cacat Ringan</option>
                    <option value="tidak_layak" <?= ($editAn['health_status'] ?? '') === 'tidak_layak' ? 'selected' : '' ?>>Tidak Layak</option>
                  </select>
                  <select name="status" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm">
                    <option value="tersedia" <?= ($editAn['status'] ?? 'tersedia') === 'tersedia' ? 'selected' : '' ?>>Tersedia</option>
                    <option value="siap_sembelih" <?= ($editAn['status'] ?? '') === 'siap_sembelih' ? 'selected' : '' ?>>Siap Sembelih</option>
                    <option value="disembelih" <?= ($editAn['status'] ?? '') === 'disembelih' ? 'selected' : '' ?>>Disembelih</option>
                  </select>
                  <textarea name="notes" rows="2" placeholder="Catatan hewan" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"><?= e_html($editAn['notes'] ?? '') ?></textarea>
                  <div class="flex gap-2">
                    <button type="submit" class="flex-1 rounded-lg bg-emerald-600 text-white font-semibold py-2 text-sm"><?= $editAn ? 'Update Hewan' : 'Simpan Hewan' ?></button>
                    <?php if ($editAn): ?><a href="/panel.php?tab=qurban&sub=animals" class="rounded-lg border border-gray-300 px-3 py-2 text-sm font-semibold text-gray-700">Batal</a><?php endif; ?>
                  </div>
                </form>
              </div>
              <div class="lg:col-span-7 bg-white rounded-xl border border-gray-200 divide-y divide-gray-100 min-w-0">
                <div class="px-5 py-3.5 font-bold text-sm text-gray-900">Daftar Hewan Qurban</div>
                <?php [$__pg_qurbanAnimals, $__cur_qurbanAnimals, $__totp_qurbanAnimals, $__tot_qurbanAnimals] = paginate_items($qurbanAnimals, 'p', 20); ?>
                <?php foreach ($__pg_qurbanAnimals as $animal): ?>
                  <div class="p-4 flex justify-between items-start gap-4">
                    <div>
                      <div class="font-semibold text-sm text-gray-900">
                        <?= e_html($animal['tag_number'] ?? '-') ?> — <?= strtoupper(e_html($animal['animal_type'] ?? '-')) ?>
                        <?php if (!empty($animal['package_name'])): ?>
                          <span class="ml-1 rounded-full bg-emerald-50 text-emerald-700 px-2 py-0.5 text-[10px] font-bold"><?= e_html($animal['package_name']) ?></span>
                        <?php endif; ?>
                      </div>
                      <div class="text-xs text-gray-500 mt-1">
                        Berat <?= (float) ($animal['weight_kg'] ?? 0) ?> kg • <?= e_html($animal['health_status'] ?? '-') ?> • Status: <strong><?= e_html($animal['status'] ?? '-') ?></strong>
                      </div>
                      <div class="text-[11px] text-emerald-700 font-semibold mt-1">
                        Peserta: <?= (int) ($animal['assigned_shares'] ?? 0) ?>/<?= (int) ($animal['max_shares'] ?? 1) ?> bagian • Terdistribusi: <?= (float) ($animal['distributed_kg'] ?? 0) ?> kg
                      </div>
                    </div>
                    <div class="flex items-center gap-3 shrink-0">
                      <a href="/panel.php?tab=qurban&sub=animals&edit=<?= (int) ($animal['id'] ?? 0) ?>" class="text-xs font-semibold text-emerald-700 hover:text-emerald-800">Edit</a>
                      <form method="POST" onsubmit="return confirm('Hapus hewan qurban ini?')">
                        <input type="hidden" name="action" value="delete_qurban_animal" />
                        <input type="hidden" name="id" value="<?= (int) ($animal['id'] ?? 0) ?>" />
                        <button type="submit" class="text-xs font-semibold text-red-600">Hapus</button>
                      </form>
                    </div>
                  </div>
                <?php endforeach; ?>
                <?php if (empty($qurbanAnimals)): ?><div class="px-5 py-8 text-center text-sm text-gray-400">Belum ada hewan qurban.</div><?php endif; ?>
                <?= render_pagination($__cur_qurbanAnimals, $__totp_qurbanAnimals, $__tot_qurbanAnimals, '/panel.php?tab=qurban&sub=animals', 'p') ?>
              </div>
            </div>

          <?php elseif ($sub === 'participants'): ?>
            <?php [$__pg_qurbanParticipants, $__cur_qurbanParticipants, $__totp_qurbanParticipants, $__tot_qurbanParticipants] = paginate_items($qurbanParticipants, 'p', 20); ?>
            <div class="bg-white rounded-xl border border-gray-200 overflow-hidden">
              <div class="px-6 py-4 border-b border-gray-200 font-bold text-gray-900">Peserta Qurban &amp; Penetapan Fisik Hewan</div>
              <div class="overflow-x-auto">
                <table class="w-full text-sm text-left">
                  <thead class="bg-gray-50 text-xs uppercase text-gray-500">
                    <tr>
                      <th class="px-5 py-3">Peserta</th>
                      <th class="px-5 py-3">Paket</th>
                      <th class="px-5 py-3">Bagian</th>
                      <th class="px-5 py-3">Status Bayar</th>
                      <th class="px-5 py-3">Tetapkan Fisik Hewan</th>
                    </tr>
                  </thead>
                  <tbody class="divide-y divide-gray-100">
                    <?php foreach ($__pg_qurbanParticipants as $participant): ?>
                      <?php $pType = strtolower($participant['animal_type'] ?? ''); ?>
                      <tr>
                        <td class="px-5 py-4">
                          <div class="font-semibold text-gray-900"><?= e_html($participant['participant_name'] ?? '-') ?></div>
                          <div class="text-xs text-gray-500"><?= e_html($participant['order_id'] ?? '') ?></div>
                        </td>
                        <td class="px-5 py-4">
                          <div class="font-medium"><?= e_html($participant['package_name'] ?? '-') ?></div>
                          <div class="text-[11px] text-gray-500 uppercase"><?= e_html($pType) ?></div>
                        </td>
                        <td class="px-5 py-4"><?= (int) ($participant['shares_count'] ?? 0) ?></td>
                        <td class="px-5 py-4">
                          <div class="flex flex-wrap items-center gap-2">
                            <span class="rounded-full px-2.5 py-0.5 text-[11px] font-bold uppercase <?= in_array(strtolower((string) ($participant['payment_status'] ?? '')), ['paid', 'success'], true) ? 'bg-emerald-50 text-emerald-700' : 'bg-amber-50 text-amber-700' ?>"><?= e_html($participant['payment_status'] ?? '-') ?></span>
                            <?php if (!empty($participant['order_id'])): ?>
                              <a href="/invoice.php?type=qurban&amp;order_id=<?= urlencode($participant['order_id']) ?>" target="_blank" class="rounded border border-indigo-200 bg-indigo-50 px-2 py-0.5 text-[11px] font-semibold text-indigo-700 hover:bg-indigo-100">Invoice PDF</a>
                            <?php endif; ?>
                          </div>
                        </td>
                        <td class="px-5 py-4">
                          <form method="POST" class="flex items-center gap-2">
                            <input type="hidden" name="action" value="assign_qurban_animal" />
                            <input type="hidden" name="participant_id" value="<?= (int) ($participant['id'] ?? 0) ?>" />
                            <select name="animal_id" class="rounded-lg border border-gray-300 px-2.5 py-1.5 text-xs">
                              <option value="">-- Belum Ditetapkan --</option>
                              <?php foreach ($qurbanAnimals as $an): ?>
                                <?php
                                  $anType = strtolower($an['animal_type'] ?? '');
                                  $pPkgId = (int) ($participant['qurban_package_id'] ?? 0);
                                  $anPkgId = !empty($an['package_id']) ? (int) $an['package_id'] : 0;
                                  $isCurrent = (int) ($participant['animal_id'] ?? 0) === (int) ($an['id'] ?? 0);
                                  $assigned = (int) ($an['assigned_shares'] ?? 0);
                                  $maxSh = (int) ($an['max_shares'] ?? 1);
                                  if (!$isCurrent && $pPkgId > 0 && $anPkgId > 0 && $pPkgId !== $anPkgId) continue;
                                  if (!$isCurrent && $pType && $anType && $pType !== $anType) continue;
                                  if (!$isCurrent && $assigned >= $maxSh) continue;
                                ?>
                                <option value="<?= (int) $an['id'] ?>" <?= $isCurrent ? 'selected' : '' ?>>
                                  <?= e_html($an['tag_number'] ?? '-') ?> (<?= strtoupper($anType) ?><?= !empty($an['weight_kg']) ? ' • ' . e_html($an['weight_kg']) . ' kg' : '' ?> • <?= $assigned ?>/<?= $maxSh ?> • <?= e_html($an['status'] ?? '-') ?>)
                                </option>
                              <?php endforeach; ?>
                            </select>
                            <button type="submit" class="rounded-lg bg-emerald-600 hover:bg-emerald-700 text-white px-2.5 py-1.5 text-xs font-semibold">Simpan</button>
                          </form>
                          <?php if (!empty($participant['animal_tag_number'])): ?>
                            <div class="text-[11px] text-emerald-700 mt-1">Hewan: <strong><?= e_html($participant['animal_tag_number']) ?></strong> (<?= e_html($participant['animal_status'] ?? '-') ?>)</div>
                          <?php endif; ?>
                        </td>
                      </tr>
                    <?php endforeach; ?>
                    <?php if (empty($qurbanParticipants)): ?>
                      <tr><td colspan="5" class="px-6 py-8 text-center text-gray-400">Belum ada peserta qurban.</td></tr>
                    <?php endif; ?>
                  </tbody>
                </table>
              </div>
              <?= render_pagination($__cur_qurbanParticipants, $__totp_qurbanParticipants, $__tot_qurbanParticipants, '/panel.php?tab=qurban&sub=participants', 'p') ?>
            </div>

          <?php elseif ($sub === 'distributions'): ?>
            <?php
              $editDistId = (int) ($_GET['edit'] ?? 0);
              $editDist = null;
              foreach ($qurbanDistributions as $dItem) {
                if ((int) ($dItem['id'] ?? 0) === $editDistId) { $editDist = $dItem; break; }
              }
            ?>
            <?php if (!empty($qurbanAnimals)): ?>
              <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3 mb-5">
                <?php foreach ($qurbanAnimals as $an): ?>
                  <div class="bg-white rounded-xl border border-gray-200 p-3.5">
                    <div class="flex items-center justify-between">
                      <span class="font-bold text-xs text-gray-900"><?= e_html($an['tag_number'] ?? '-') ?> (<?= strtoupper(e_html($an['animal_type'] ?? '-')) ?>)</span>
                      <span class="rounded-full px-2 py-0.5 text-[10px] font-bold <?= ($an['status'] ?? '') === 'disembelih' ? 'bg-emerald-50 text-emerald-700' : 'bg-amber-50 text-amber-700' ?>"><?= e_html($an['status'] ?? '-') ?></span>
                    </div>
                    <div class="text-xs text-gray-500 mt-1">
                      Bobot: <strong><?= number_format((float) ($an['weight_kg'] ?? 0), 1) ?> kg</strong>
                      • Tersalurkan: <strong class="text-emerald-700"><?= number_format((float) ($an['distributed_kg'] ?? 0), 1) ?> kg</strong>
                      • Sisa: <strong class="text-amber-700"><?= number_format((float) ($an['remaining_kg'] ?? max(0, (float) ($an['weight_kg'] ?? 0) - (float) ($an['distributed_kg'] ?? 0))), 1) ?> kg</strong>
                    </div>
                  </div>
                <?php endforeach; ?>
              </div>
            <?php endif; ?>
            <div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
              <div class="lg:col-span-5 bg-white rounded-xl border border-gray-200 p-6 h-fit">
                <h2 class="font-bold text-gray-900 mb-4"><?= $editDist ? 'Edit Distribusi Daging Qurban' : 'Tambah Distribusi Daging Qurban' ?></h2>
                <form method="POST" class="space-y-3">
                  <input type="hidden" name="action" value="save_qurban_distribution" />
                  <?php if ($editDist): ?><input type="hidden" name="id" value="<?= (int) $editDist['id'] ?>" /><?php endif; ?>
                  <select name="animal_id" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm">
                    <option value="">-- Pilih Sumber Hewan Qurban --</option>
                    <?php foreach ($qurbanAnimals as $an): ?>
                      <option value="<?= (int) $an['id'] ?>" <?= (int) ($editDist['animal_id'] ?? 0) === (int) $an['id'] ? 'selected' : '' ?>>
                        <?= e_html($an['tag_number'] ?? '-') ?> — <?= strtoupper(e_html($an['animal_type'] ?? '-')) ?> (Sisa: <?= number_format((float) ($an['remaining_kg'] ?? max(0, (float) ($an['weight_kg'] ?? 0) - (float) ($an['distributed_kg'] ?? 0))), 1) ?> kg / <?= number_format((float) ($an['weight_kg'] ?? 0), 1) ?> kg)
                      </option>
                    <?php endforeach; ?>
                  </select>
                  <input type="text" name="recipient_name" required value="<?= e_html($editDist['recipient_name'] ?? '') ?>" placeholder="Nama Penerima" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  <input type="text" name="recipient_address" value="<?= e_html($editDist['recipient_address'] ?? '') ?>" placeholder="Alamat / RT / RW" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  <div class="grid grid-cols-2 gap-2">
                    <input type="number" name="weight_kg" min="0" step="0.1" required value="<?= e_html((string) ($editDist['weight_kg'] ?? '1.5')) ?>" placeholder="Berat (kg)" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                    <input type="number" name="package_count" min="1" required value="<?= (int) ($editDist['package_count'] ?? 1) ?>" placeholder="Jumlah Paket" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                  <div class="grid grid-cols-2 gap-2">
                    <input type="date" name="distributed_at" value="<?= e_html(substr((string) ($editDist['distributed_at'] ?? date('Y-m-d')), 0, 10)) ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                    <input type="text" name="officer_name" value="<?= e_html($editDist['officer_name'] ?? 'Panitia Qurban Masjid BGC') ?>" placeholder="Petugas" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                  <textarea name="notes" rows="2" placeholder="Catatan distribusi" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"><?= e_html($editDist['notes'] ?? '') ?></textarea>
                  <div class="flex gap-2">
                    <button type="submit" class="flex-1 rounded-lg bg-emerald-600 text-white font-semibold py-2 text-sm"><?= $editDist ? 'Update Distribusi' : 'Simpan Distribusi' ?></button>
                    <?php if ($editDist): ?><a href="/panel.php?tab=qurban&sub=distributions" class="rounded-lg border border-gray-300 px-3 py-2 text-sm font-semibold text-gray-700">Batal</a><?php endif; ?>
                  </div>
                </form>
              </div>
              <div class="lg:col-span-7 bg-white rounded-xl border border-gray-200 divide-y divide-gray-100 min-w-0">
                <div class="px-6 py-4 font-bold text-sm text-gray-900">Distribusi Daging Qurban</div>
                <?php [$__pg_qurbanDistributions, $__cur_qurbanDistributions, $__totp_qurbanDistributions, $__tot_qurbanDistributions] = paginate_items($qurbanDistributions, 'p', 20); ?>
                <?php foreach ($__pg_qurbanDistributions as $dist): ?>
                  <div class="p-4 flex justify-between items-start gap-4">
                    <div class="space-y-1">
                      <div class="font-semibold text-sm text-gray-900">
                        <?= e_html($dist['recipient_name'] ?? '-') ?>
                        <?php if (!empty($dist['animal_tag_number'])): ?>
                          <span class="ml-1 rounded-full bg-emerald-50 text-emerald-700 px-2 py-0.5 text-[10px] font-bold">Hewan: <?= e_html($dist['animal_tag_number']) ?> (<?= strtoupper(e_html($dist['animal_type'] ?? '')) ?>)</span>
                        <?php endif; ?>
                      </div>
                      <div class="text-xs text-gray-500"><?= e_html($dist['recipient_address'] ?? '-') ?> • <?= (float) ($dist['weight_kg'] ?? 0) ?> kg (<?= (int) ($dist['package_count'] ?? 1) ?> paket) • <?= e_html($dist['distributed_at'] ?? '-') ?></div>
                      <?php if (!empty($dist['participants'])): ?>
                        <div class="flex flex-wrap items-center gap-1 pt-1">
                          <span class="text-[10px] font-semibold text-gray-500">Shohibul Qurban:</span>
                          <?php foreach ($dist['participants'] as $dp): ?>
                            <span class="rounded bg-gray-100 text-gray-700 px-1.5 py-0.5 text-[10px] font-medium"><?= e_html($dp['participant_name'] ?? '-') ?></span>
                          <?php endforeach; ?>
                        </div>
                      <?php endif; ?>
                    </div>
                    <div class="flex items-center gap-3 shrink-0">
                      <a href="/panel.php?tab=qurban&sub=distributions&edit=<?= (int) ($dist['id'] ?? 0) ?>" class="text-xs font-semibold text-emerald-700 hover:text-emerald-800">Edit</a>
                      <form method="POST" onsubmit="return confirm('Hapus data distribusi ini?')">
                        <input type="hidden" name="action" value="delete_qurban_distribution" />
                        <input type="hidden" name="id" value="<?= (int) ($dist['id'] ?? 0) ?>" />
                        <button type="submit" class="text-xs font-semibold text-red-600">Hapus</button>
                      </form>
                    </div>
                  </div>
                <?php endforeach; ?>
                <?php if (empty($qurbanDistributions)): ?><div class="px-6 py-8 text-center text-sm text-gray-400">Belum ada data distribusi qurban.</div><?php endif; ?>
                <?= render_pagination($__cur_qurbanDistributions, $__totp_qurbanDistributions, $__tot_qurbanDistributions, '/panel.php?tab=qurban&sub=distributions', 'p') ?>
              </div>
            </div>
          <?php endif; ?>

        <?php elseif ($tab === 'social' && $isAdmin): ?>
          <?php
            $saFilter = $_GET['st'] ?? 'all';
            $saCntAll = count($socialApps);
            $saCntPend = 0; $saCntApp = 0; $saCntRej = 0; $saCntDone = 0;
            foreach ($socialApps as $sItem) {
              $st = strtolower((string) ($sItem['status'] ?? 'pending'));
              if ($st === 'approved') $saCntApp++;
              elseif ($st === 'rejected') $saCntRej++;
              elseif (in_array($st, ['completed', 'distributed'], true)) $saCntDone++;
              else $saCntPend++;
            }
            $filteredSa = array_values(array_filter($socialApps, function ($sItem) use ($saFilter) {
              $st = strtolower((string) ($sItem['status'] ?? 'pending'));
              if ($saFilter === 'all') return true;
              if ($saFilter === 'completed') return in_array($st, ['completed', 'distributed'], true);
              return $st === $saFilter;
            }));
          ?>
          <div class="bg-white rounded-xl border border-gray-200 overflow-hidden">
            <div class="px-6 py-4 border-b border-gray-200 flex flex-wrap items-center justify-between gap-2">
              <div class="font-bold text-gray-900">Pengajuan Bantuan Sosial</div>
              <div class="flex flex-wrap gap-1.5 text-[11px] font-semibold">
                <a href="/panel.php?tab=social&st=all" class="px-2.5 py-1 rounded-lg <?= $saFilter === 'all' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Semua (<?= $saCntAll ?>)</a>
                <a href="/panel.php?tab=social&st=pending" class="px-2.5 py-1 rounded-lg <?= $saFilter === 'pending' ? 'bg-amber-500 text-white' : 'bg-gray-100 text-gray-700' ?>">Menunggu (<?= $saCntPend ?>)</a>
                <a href="/panel.php?tab=social&st=approved" class="px-2.5 py-1 rounded-lg <?= $saFilter === 'approved' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Disetujui (<?= $saCntApp ?>)</a>
                <a href="/panel.php?tab=social&st=completed" class="px-2.5 py-1 rounded-lg <?= $saFilter === 'completed' ? 'bg-gray-700 text-white' : 'bg-gray-100 text-gray-700' ?>">Selesai (<?= $saCntDone ?>)</a>
                <a href="/panel.php?tab=social&st=rejected" class="px-2.5 py-1 rounded-lg <?= $saFilter === 'rejected' ? 'bg-red-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Ditolak (<?= $saCntRej ?>)</a>
              </div>
            </div>
            <div class="overflow-x-auto">
              <table class="w-full text-sm text-left">
                <thead class="bg-gray-50 text-xs uppercase text-gray-500 border-b border-gray-200">
                  <tr>
                    <th class="px-5 py-3">Pemohon &amp; Catatan</th>
                    <th class="px-5 py-3">Program</th>
                    <th class="px-5 py-3">Nominal</th>
                    <th class="px-5 py-3">Status</th>
                    <th class="px-5 py-3">Tindakan &amp; Pesan Admin</th>
                  </tr>
                </thead>
                <tbody class="divide-y divide-gray-100">
                  <?php [$__pg_socialApps, $__cur_socialApps, $__totp_socialApps, $__tot_socialApps] = paginate_items($filteredSa, 'p', 20); ?>
                  <?php foreach ($__pg_socialApps as $sa): ?>
                    <?php
                      $saSt = strtolower((string) ($sa['status'] ?? 'pending'));
                      $isSaDone = in_array($saSt, ['completed', 'distributed'], true);
                      $saMuted = ($saSt === 'rejected' || $isSaDone);
                      $saBadgeCls = $saSt === 'approved' ? 'bg-emerald-50 text-emerald-700' : ($saSt === 'rejected' ? 'bg-red-50 text-red-700' : ($isSaDone ? 'bg-gray-200 text-gray-700' : 'bg-amber-50 text-amber-700'));
                      $saLabel = match (true) {
                        $saSt === 'approved' => 'Disetujui',
                        $saSt === 'rejected' => 'Ditolak',
                        $isSaDone => 'Selesai Disalurkan',
                        default => 'Menunggu',
                      };
                    ?>
                    <tr class="<?= $saMuted ? 'opacity-60 bg-gray-50' : '' ?>">
                      <td class="px-5 py-4">
                        <div class="font-semibold text-gray-900"><?= e_html($sa['applicant_name'] ?? '-') ?></div>
                        <div class="text-xs text-gray-500"><?= e_html($sa['reason'] ?? '') ?></div>
                        <?php if (!empty($sa['notes'])): ?>
                          <div class="mt-1.5 rounded bg-emerald-50 border border-emerald-200 px-2 py-1 text-[11px] text-emerald-800">
                            <strong>Pesan Admin:</strong> <?= e_html($sa['notes']) ?>
                          </div>
                        <?php endif; ?>
                      </td>
                      <td class="px-5 py-4 text-gray-600"><?= e_html($sa['program_name'] ?? '-') ?></td>
                      <td class="px-5 py-4 font-semibold"><?= format_rupiah($sa['requested_amount'] ?? 0) ?></td>
                      <td class="px-5 py-4"><span class="rounded-full px-2.5 py-1 text-xs font-semibold <?= $saBadgeCls ?>"><?= e_html($saLabel) ?></span></td>
                      <td class="px-5 py-4 space-y-2">
                        <form method="POST" class="flex flex-wrap items-center gap-1.5">
                          <input type="hidden" name="action" value="review_social" />
                          <input type="hidden" name="id" value="<?= (int) ($sa['id'] ?? 0) ?>" />
                          <input type="text" name="notes" value="<?= e_html($sa['notes'] ?? '') ?>" placeholder="Pesan untuk pemohon..." class="rounded-lg border border-gray-300 px-2.5 py-1 text-xs w-44" />
                          <select name="status" class="rounded-lg border border-gray-300 px-2 py-1 text-xs">
                            <option value="pending" <?= (!$isSaDone && !in_array($saSt, ['approved', 'rejected'], true)) ? 'selected' : '' ?>>Menunggu</option>
                            <option value="approved" <?= $saSt === 'approved' ? 'selected' : '' ?>>Setujui</option>
                            <option value="distributed" <?= $isSaDone ? 'selected' : '' ?>>Selesai Disalurkan</option>
                            <option value="rejected" <?= $saSt === 'rejected' ? 'selected' : '' ?>>Tolak</option>
                          </select>
                          <button type="submit" class="rounded-lg bg-emerald-600 hover:bg-emerald-700 text-white px-2.5 py-1 text-xs font-semibold">Simpan</button>
                        </form>
                        <form method="POST" onsubmit="return confirm('Hapus pengajuan ini?')">
                          <input type="hidden" name="action" value="delete_social" />
                          <input type="hidden" name="id" value="<?= (int) ($sa['id'] ?? 0) ?>" />
                          <button type="submit" class="text-[11px] font-semibold text-red-600 hover:underline">Hapus Pengajuan</button>
                        </form>
                      </td>
                    </tr>
                  <?php endforeach; ?>
                  <?php if (empty($filteredSa)): ?>
                    <tr><td colspan="5" class="px-6 py-8 text-center text-gray-400">Belum ada pengajuan sosial pada kategori ini.</td></tr>
                  <?php endif; ?>
                </tbody>
              </table>
            </div>
            <?= render_pagination($__cur_socialApps, $__totp_socialApps, $__tot_socialApps, '/panel.php?tab=social&st=' . urlencode($saFilter), 'p') ?>
          </div>

        <?php elseif ($tab === 'transactions' && $isAdmin): ?>
          <?php
            $txFilter = $panelTxFilter;
            $txDateFrom = $panelTxDateFrom;
            $txDateTo = $panelTxDateTo;
            $txSearch = $panelTxSearch;
            $txPdfUrl = '/export.php?' . http_build_query(array_merge(['scope' => 'finance', 'format' => 'pdf'], $panelFinParams));
            $txExcelUrl = '/export.php?' . http_build_query(array_merge(['scope' => 'finance', 'format' => 'excel'], $panelFinParams));
            $pThisMonthStart = date('Y-m-01');
            $pThisMonthEnd = date('Y-m-t');
            $pLastMonthStart = date('Y-m-01', strtotime('first day of last month'));
            $pLastMonthEnd = date('Y-m-t', strtotime('last day of last month'));
            $pThisYearStart = date('Y-01-01');
            $pThisYearEnd = date('Y-12-31');
            $txPeriodLabel = $financeLive['period_label'] ?? 'Semua Periode';
          ?>
          <div class="grid grid-cols-1 sm:grid-cols-3 gap-4 mb-5">
            <div class="bg-white rounded-xl p-4 border border-gray-200">
              <div class="text-xs font-medium text-gray-500">Total Pemasukan</div>
              <div class="text-xl font-bold text-emerald-700 mt-1"><?= format_rupiah($financeLive['total_income'] ?? 0) ?></div>
            </div>
            <div class="bg-white rounded-xl p-4 border border-gray-200">
              <div class="text-xs font-medium text-gray-500">Total Pengeluaran</div>
              <div class="text-xl font-bold text-red-600 mt-1"><?= format_rupiah($financeLive['total_expense'] ?? 0) ?></div>
            </div>
            <div class="bg-white rounded-xl p-4 border border-emerald-200 bg-emerald-50/40">
              <div class="text-xs font-semibold text-emerald-800">Saldo Akhir Kas</div>
              <div class="text-xl font-bold text-amber-600 mt-1"><?= format_rupiah($financeLive['ending_balance'] ?? 0) ?></div>
              <div class="text-[11px] text-emerald-700/80 mt-0.5">Pemasukan − Pengeluaran</div>
            </div>
          </div>
          <div class="bg-white rounded-xl border border-gray-200 p-5">
            <div class="flex flex-wrap items-center justify-between gap-2 mb-3">
              <div>
                <h2 class="font-bold text-gray-900 text-sm">Grafik Pemasukan &amp; Pengeluaran Kas</h2>
                <div class="text-xs text-gray-500 mt-0.5">Periode aktif: <span class="font-semibold text-emerald-700"><?= e_html($txPeriodLabel) ?></span> • PDF &amp; Excel mengikuti filter aktif</div>
              </div>
              <div class="flex flex-wrap gap-2">
                <a href="<?= e_html($txPdfUrl) ?>" target="_blank" class="rounded-lg bg-gray-900 hover:bg-black text-white px-3 py-1.5 text-xs font-semibold">Download PDF</a>
                <a href="<?= e_html($txExcelUrl) ?>" target="_blank" class="rounded-lg bg-emerald-700 hover:bg-emerald-800 text-white px-3 py-1.5 text-xs font-semibold">Download Excel</a>
              </div>
            </div>
            <div class="h-48"><canvas id="panelTxChart"></canvas></div>
          </div>
          <script>
            document.addEventListener('DOMContentLoaded', () => {
              const c = document.getElementById('panelTxChart');
              if (c && window.Chart) {
                new Chart(c, {
                  type: 'bar',
                  data: {
                    labels: ['Pemasukan', 'Pengeluaran', 'Saldo Akhir'],
                    datasets: [{
                      data: [<?= (float) ($financeLive['total_income'] ?? 0) ?>, <?= (float) ($financeLive['total_expense'] ?? 0) ?>, <?= (float) ($financeLive['ending_balance'] ?? 0) ?>],
                      backgroundColor: ['#059669', '#dc2626', '#eab308'],
                      borderRadius: 6
                    }]
                  },
                  options: { responsive: true, maintainAspectRatio: false, plugins: { legend: { display: false } } }
                });
              }
            });
          </script>
          <?php
            $editTxId = (int) ($_GET['edit'] ?? 0);
            $editTx = null;
            foreach ($transactions as $tItem) {
              if ((int) ($tItem['id'] ?? 0) === $editTxId) { $editTx = $tItem; break; }
            }
            $txCntAll = count($transactions);
            $txCntIn = 0; $txCntOut = 0;
            foreach ($transactions as $tIt) {
              if (($tIt['type'] ?? 'income') === 'expense') $txCntOut++;
              else $txCntIn++;
            }
            $filteredTx = array_values(array_filter($transactions, function ($tIt) use ($txFilter, $txDateFrom, $txDateTo, $txSearch) {
              if ($txFilter !== 'all' && ($tIt['type'] ?? 'income') !== $txFilter) return false;
              $td = substr((string) ($tIt['transaction_date'] ?? ''), 0, 10);
              if ($txDateFrom !== '' && $td < $txDateFrom) return false;
              if ($txDateTo !== '' && $td > $txDateTo) return false;
              if ($txSearch !== '') {
                $hay = strtolower(($tIt['description'] ?? '') . ' ' . ($tIt['category_name'] ?? ''));
                if (strpos($hay, strtolower($txSearch)) === false) return false;
              }
              return true;
            }));
          ?>
          <div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
            <div class="lg:col-span-5 bg-white rounded-xl border border-gray-200 p-6 h-fit">
              <h2 class="font-bold text-gray-900 mb-4"><?= $editTx ? 'Edit Transaksi Kas' : 'Catat Transaksi Kas' ?></h2>
              <form method="POST" class="space-y-3">
                <input type="hidden" name="action" value="<?= $editTx ? 'update_transaction' : 'create_transaction' ?>" />
                <?php if ($editTx): ?><input type="hidden" name="id" value="<?= (int) $editTx['id'] ?>" /><?php endif; ?>
                <div class="grid grid-cols-2 gap-2">
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Tipe</label>
                    <select name="type" id="tx_type_select" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm">
                      <option value="income" <?= ($editTx['type'] ?? 'income') === 'income' ? 'selected' : '' ?>>Pemasukan</option>
                      <option value="expense" <?= ($editTx['type'] ?? '') === 'expense' ? 'selected' : '' ?>>Pengeluaran</option>
                    </select>
                  </div>
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Tanggal</label>
                    <input type="date" name="transaction_date" required value="<?= e_html(substr((string) ($editTx['transaction_date'] ?? date('Y-m-d')), 0, 10)) ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                </div>
                <div>
                  <label class="block text-xs font-semibold text-gray-700 mb-1">Kategori</label>
                  <select name="category_id" required
                          onchange="const t = this.options[this.selectedIndex].dataset.type; if (t) document.getElementById('tx_type_select').value = t;"
                          class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm">
                    <?php foreach ($txCategories as $cat): ?>
                      <option value="<?= (int) ($cat['id'] ?? 1) ?>" data-type="<?= e_html($cat['type'] ?? 'income') ?>" <?= (int) ($editTx['category_id'] ?? 0) === (int) ($cat['id'] ?? 0) ? 'selected' : '' ?>><?= e_html($cat['name'] ?? '') ?> (<?= ($cat['type'] ?? '') === 'expense' ? 'Pengeluaran' : 'Pemasukan' ?>)</option>
                    <?php endforeach; ?>
                  </select>
                </div>
                <div>
                  <label class="block text-xs font-semibold text-gray-700 mb-1">Nominal (Rp)</label>
                  <input type="number" name="amount" required min="1" value="<?= e_html((string) ($editTx['amount'] ?? '')) ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                </div>
                <div>
                  <label class="block text-xs font-semibold text-gray-700 mb-1">Keterangan</label>
                  <input type="text" name="description" required value="<?= e_html($editTx['description'] ?? '') ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                </div>
                <div class="flex gap-2">
                  <button type="submit" class="flex-1 rounded-lg bg-emerald-600 hover:bg-emerald-700 text-white font-semibold py-2 text-sm"><?= $editTx ? 'Update Transaksi' : 'Simpan Transaksi' ?></button>
                  <?php if ($editTx): ?><a href="/panel.php?tab=transactions" class="rounded-lg border border-gray-300 px-4 py-2 text-sm font-semibold text-gray-700">Batal</a><?php endif; ?>
                </div>
              </form>
              <div class="mt-5 pt-4 border-t border-gray-100">
                <div class="text-xs font-bold text-gray-700 mb-2">+ Tambah Kategori Kas Baru</div>
                <form method="POST" class="flex flex-wrap gap-2">
                  <input type="hidden" name="action" value="create_tx_category" />
                  <input type="text" name="name" required placeholder="Nama kategori..." class="flex-1 min-w-0 rounded-lg border border-gray-300 px-2.5 py-1.5 text-xs" />
                  <select name="type" class="rounded-lg border border-gray-300 px-2 py-1.5 text-xs">
                    <option value="income">Pemasukan</option>
                    <option value="expense">Pengeluaran</option>
                  </select>
                  <button type="submit" class="rounded-lg bg-gray-800 text-white px-3 py-1.5 text-xs font-semibold">Tambah</button>
                </form>
              </div>
            </div>
            <div class="lg:col-span-7 bg-white rounded-xl border border-gray-200 divide-y divide-gray-100 min-w-0">
              <div class="px-5 py-3.5 space-y-2.5">
                <div class="flex flex-wrap items-center justify-between gap-2">
                  <div class="font-bold text-sm text-gray-900">Riwayat Transaksi Terakhir</div>
                  <div class="flex flex-wrap gap-1.5 text-[11px] font-semibold">
                    <a href="/panel.php?tab=transactions&st=all" class="px-2.5 py-1 rounded-lg <?= $txFilter === 'all' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Semua (<?= $txCntAll ?>)</a>
                    <a href="/panel.php?tab=transactions&st=income" class="px-2.5 py-1 rounded-lg <?= $txFilter === 'income' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Pemasukan (<?= $txCntIn ?>)</a>
                    <a href="/panel.php?tab=transactions&st=expense" class="px-2.5 py-1 rounded-lg <?= $txFilter === 'expense' ? 'bg-red-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Pengeluaran (<?= $txCntOut ?>)</a>
                  </div>
                </div>
                <div class="flex flex-wrap items-center gap-1.5 text-[11px] font-semibold">
                  <span class="text-gray-400">Periode:</span>
                  <a href="/panel.php?tab=transactions&st=<?= urlencode($txFilter) ?>" class="px-2 py-0.5 rounded <?= ($txDateFrom === '' && $txDateTo === '') ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700 hover:bg-gray-200' ?>">Semua</a>
                  <a href="/panel.php?tab=transactions&st=<?= urlencode($txFilter) ?>&date_from=<?= $pThisMonthStart ?>&date_to=<?= $pThisMonthEnd ?>" class="px-2 py-0.5 rounded <?= ($txDateFrom === $pThisMonthStart && $txDateTo === $pThisMonthEnd) ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700 hover:bg-gray-200' ?>">Bulan Ini</a>
                  <a href="/panel.php?tab=transactions&st=<?= urlencode($txFilter) ?>&date_from=<?= $pLastMonthStart ?>&date_to=<?= $pLastMonthEnd ?>" class="px-2 py-0.5 rounded <?= ($txDateFrom === $pLastMonthStart && $txDateTo === $pLastMonthEnd) ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700 hover:bg-gray-200' ?>">Bulan Lalu</a>
                  <a href="/panel.php?tab=transactions&st=<?= urlencode($txFilter) ?>&date_from=<?= $pThisYearStart ?>&date_to=<?= $pThisYearEnd ?>" class="px-2 py-0.5 rounded <?= ($txDateFrom === $pThisYearStart && $txDateTo === $pThisYearEnd) ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700 hover:bg-gray-200' ?>">Tahun Ini</a>
                </div>
                <form method="GET" class="flex flex-wrap items-center gap-2 text-xs">
                  <input type="hidden" name="tab" value="transactions" />
                  <input type="hidden" name="st" value="<?= e_html($txFilter) ?>" />
                  <input type="text" name="q" value="<?= e_html($txSearch) ?>" placeholder="Cari keterangan..." class="flex-1 min-w-[130px] rounded-lg border border-gray-300 px-2.5 py-1.5 text-xs" />
                  <input type="date" name="date_from" value="<?= e_html($txDateFrom) ?>" class="rounded-lg border border-gray-300 px-2 py-1.5 text-xs" />
                  <span class="text-gray-400">s/d</span>
                  <input type="date" name="date_to" value="<?= e_html($txDateTo) ?>" class="rounded-lg border border-gray-300 px-2 py-1.5 text-xs" />
                  <button type="submit" class="rounded-lg bg-emerald-600 text-white px-3 py-1.5 font-semibold">Filter</button>
                  <?php if ($txSearch !== '' || $txDateFrom !== '' || $txDateTo !== ''): ?>
                    <a href="/panel.php?tab=transactions&st=<?= urlencode($txFilter) ?>" class="text-gray-500 hover:underline">Reset</a>
                  <?php endif; ?>
                </form>
              </div>
              <?php [$__pg_transactions, $__cur_transactions, $__totp_transactions, $__tot_transactions] = paginate_items($filteredTx, 'p', 20); ?>
              <?php foreach ($__pg_transactions as $tx): ?>
                <div class="p-4 flex justify-between items-center gap-4">
                  <div>
                    <div class="font-semibold text-sm text-gray-900"><?= e_html($tx['description'] ?? '-') ?></div>
                    <div class="text-xs text-gray-500"><?= e_html($tx['category_name'] ?? '-') ?> • <?= e_html($tx['transaction_date'] ?? '') ?></div>
                  </div>
                  <div class="flex items-center gap-3 shrink-0">
                    <div class="font-bold text-sm <?= ($tx['type'] ?? '') === 'income' ? 'text-emerald-700' : 'text-red-600' ?>">
                      <?= ($tx['type'] ?? '') === 'income' ? '+' : '-' ?><?= format_rupiah($tx['amount'] ?? 0) ?>
                    </div>
                    <a href="/panel.php?tab=transactions&edit=<?= (int) ($tx['id'] ?? 0) ?>" class="text-xs font-semibold text-emerald-700 hover:text-emerald-800">Edit</a>
                    <form method="POST" onsubmit="return confirm('Hapus transaksi ini?')">
                      <input type="hidden" name="action" value="delete_transaction" />
                      <input type="hidden" name="id" value="<?= (int) ($tx['id'] ?? 0) ?>" />
                      <button type="submit" class="text-xs font-semibold text-red-600 hover:text-red-700">Hapus</button>
                    </form>
                  </div>
                </div>
              <?php endforeach; ?>
              <?php if (empty($filteredTx)): ?>
                <div class="px-5 py-8 text-center text-sm text-gray-400">Belum ada transaksi pada kategori ini.</div>
              <?php endif; ?>
              <?= render_pagination($__cur_transactions, $__totp_transactions, $__tot_transactions, '/panel.php?tab=transactions&st=' . urlencode($txFilter), 'p') ?>
            </div>
          </div>

        <?php elseif ($tab === 'tasks'): ?>
          <?php
            $editTaskId = (int) ($_GET['edit'] ?? 0);
            $editTask = null;
            foreach ($tasks as $tkItem) {
              if ((int) ($tkItem['id'] ?? 0) === $editTaskId) { $editTask = $tkItem; break; }
            }
            $fromRepId = (int) ($_GET['from_report'] ?? 0);
            $fromRep = null;
            if ($fromRepId > 0 && !$editTask) {
              foreach ($reports as $rpItem) {
                if ((int) ($rpItem['id'] ?? 0) === $fromRepId) { $fromRep = $rpItem; break; }
              }
            }
            $taskFilter = $_GET['st'] ?? 'all';
            $tkCntAll = count($tasks); $tkCntPend = 0; $tkCntProg = 0; $tkCntDone = 0;
            foreach ($tasks as $tkIt) {
              $ts = strtolower((string) ($tkIt['status'] ?? 'pending'));
              if ($ts === 'completed') $tkCntDone++;
              elseif ($ts === 'in_progress') $tkCntProg++;
              else $tkCntPend++;
            }
            $filteredTasks = array_values(array_filter($tasks, function ($tkIt) use ($taskFilter) {
              $ts = strtolower((string) ($tkIt['status'] ?? 'pending'));
              if ($taskFilter === 'all') return true;
              return $ts === $taskFilter;
            }));
          ?>
          <div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
            <?php if ($isAdmin): ?>
              <div class="lg:col-span-4 bg-white rounded-xl border border-gray-200 p-6 h-fit">
                <h2 class="font-bold text-gray-900 mb-4"><?= $editTask ? 'Edit Tugas Pemeliharaan' : 'Tugaskan Pemeliharaan' ?></h2>
                <form method="POST" class="space-y-3">
                  <input type="hidden" name="action" value="<?= $editTask ? 'update_task' : 'create_task' ?>" />
                  <?php if ($editTask): ?><input type="hidden" name="id" value="<?= (int) $editTask['id'] ?>" /><?php endif; ?>
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Judul Tugas</label>
                    <input type="text" name="title" required value="<?= e_html($editTask['title'] ?? ($fromRep ? 'Perbaikan: ' . ($fromRep['title'] ?? '') : '')) ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Tugaskan Ke</label>
                    <select name="assigned_to" required class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm">
                      <?php foreach ($users as $u): ?>
                        <?php if (in_array($u['role'] ?? '', ['marbot', 'super_admin'], true)): ?>
                          <option value="<?= (int) $u['id'] ?>" <?= (int) ($editTask['assigned_to'] ?? 0) === (int) $u['id'] ? 'selected' : '' ?>><?= e_html($u['name']) ?> (<?= e_html($u['role']) ?>)</option>
                        <?php endif; ?>
                      <?php endforeach; ?>
                    </select>
                  </div>
                  <div class="grid grid-cols-2 gap-2">
                    <div>
                      <label class="block text-xs font-semibold text-gray-700 mb-1">Lokasi</label>
                      <input type="text" name="location" value="<?= e_html($editTask['location'] ?? ($fromRep['location'] ?? '')) ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                    </div>
                    <div>
                      <label class="block text-xs font-semibold text-gray-700 mb-1">Prioritas</label>
                      <select name="priority" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm">
                        <option value="low" <?= ($editTask['priority'] ?? 'medium') === 'low' ? 'selected' : '' ?>>Rendah</option>
                        <option value="medium" <?= ($editTask['priority'] ?? 'medium') === 'medium' ? 'selected' : '' ?>>Sedang</option>
                        <option value="high" <?= ($editTask['priority'] ?? 'medium') === 'high' ? 'selected' : '' ?>>Tinggi</option>
                      </select>
                    </div>
                  </div>
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Tenggat Waktu (Opsional)</label>
                    <input type="date" name="due_date" value="<?= e_html(substr((string) ($editTask['due_date'] ?? ''), 0, 10)) ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Deskripsi</label>
                    <textarea name="description" rows="2" required class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"><?= e_html($editTask['description'] ?? ($fromRep['description'] ?? '')) ?></textarea>
                  </div>
                  <div class="flex gap-2">
                    <button type="submit" class="flex-1 rounded-lg bg-emerald-600 hover:bg-emerald-700 text-white font-semibold py-2 text-sm"><?= $editTask ? 'Update Tugas' : 'Buat Tugas' ?></button>
                    <?php if ($editTask || $fromRep): ?><a href="/panel.php?tab=tasks" class="rounded-lg border border-gray-300 px-3 py-2 text-sm font-semibold text-gray-700">Batal</a><?php endif; ?>
                  </div>
                </form>
              </div>
            <?php endif; ?>

            <div class="<?= $isAdmin ? 'lg:col-span-8' : 'lg:col-span-12' ?> bg-white rounded-xl border border-gray-200 overflow-hidden">
              <div class="px-6 py-4 border-b border-gray-200 flex flex-wrap items-center justify-between gap-2">
                <div class="font-bold text-gray-900">Daftar Tugas Pemeliharaan</div>
                <div class="flex flex-wrap gap-1.5 text-[11px] font-semibold">
                  <a href="/panel.php?tab=tasks&st=all" class="px-2.5 py-1 rounded-lg <?= $taskFilter === 'all' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Semua (<?= $tkCntAll ?>)</a>
                  <a href="/panel.php?tab=tasks&st=pending" class="px-2.5 py-1 rounded-lg <?= $taskFilter === 'pending' ? 'bg-amber-500 text-white' : 'bg-gray-100 text-gray-700' ?>">Pending (<?= $tkCntPend ?>)</a>
                  <a href="/panel.php?tab=tasks&st=in_progress" class="px-2.5 py-1 rounded-lg <?= $taskFilter === 'in_progress' ? 'bg-blue-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Dikerjakan (<?= $tkCntProg ?>)</a>
                  <a href="/panel.php?tab=tasks&st=completed" class="px-2.5 py-1 rounded-lg <?= $taskFilter === 'completed' ? 'bg-gray-700 text-white' : 'bg-gray-100 text-gray-700' ?>">Selesai (<?= $tkCntDone ?>)</a>
                </div>
              </div>
              <div class="overflow-x-auto">
                <table class="w-full text-sm text-left">
                  <thead class="bg-gray-50 text-xs uppercase text-gray-500 border-b border-gray-200">
                    <tr>
                      <th class="px-5 py-3">Tugas &amp; Prioritas</th>
                      <th class="px-5 py-3">Lokasi &amp; Tenggat</th>
                      <th class="px-5 py-3">Status</th>
                      <th class="px-5 py-3">Ubah Status &amp; Aksi</th>
                    </tr>
                  </thead>
                  <tbody class="divide-y divide-gray-100">
                    <?php [$__pg_tasks, $__cur_tasks, $__totp_tasks, $__tot_tasks] = paginate_items($filteredTasks, 'p', 20); ?>
                    <?php foreach ($__pg_tasks as $t): ?>
                      <?php
                        $tSt = strtolower((string) ($t['status'] ?? 'pending'));
                        $tDone = ($tSt === 'completed');
                        $tPrio = strtolower((string) ($t['priority'] ?? 'medium'));
                        $tPrioCls = $tPrio === 'high' ? 'bg-red-50 text-red-700' : ($tPrio === 'low' ? 'bg-gray-100 text-gray-600' : 'bg-amber-50 text-amber-700');
                      ?>
                      <tr class="<?= $tDone ? 'opacity-60 bg-gray-50' : '' ?>">
                        <td class="px-5 py-4">
                          <div class="font-semibold text-gray-900"><?= e_html($t['title'] ?? '-') ?></div>
                          <div class="flex flex-wrap items-center gap-1.5 mt-1">
                            <span class="rounded-full px-2 py-0.5 text-[10px] font-bold uppercase <?= $tPrioCls ?>"><?= e_html($tPrio) ?></span>
                            <?php if (!empty($t['assigned_name'])): ?><span class="text-xs text-gray-500">• <?= e_html($t['assigned_name']) ?></span><?php endif; ?>
                          </div>
                        </td>
                        <td class="px-5 py-4 text-gray-600 text-xs">
                          <div><?= e_html($t['location'] ?? '-') ?></div>
                          <?php if (!empty($t['due_date'])): ?><div class="text-gray-400 mt-0.5">S/d <?= e_html(substr((string) $t['due_date'], 0, 10)) ?></div><?php endif; ?>
                        </td>
                        <td class="px-5 py-4"><span class="rounded-full px-2.5 py-1 text-xs font-semibold <?= $tDone ? 'bg-gray-200 text-gray-700' : 'bg-emerald-50 text-emerald-700' ?>"><?= e_html($tSt) ?></span></td>
                        <td class="px-5 py-4">
                          <form method="POST" class="flex items-center gap-2">
                            <input type="hidden" name="action" value="update_task_status" />
                            <input type="hidden" name="task_id" value="<?= (int) ($t['id'] ?? 0) ?>" />
                            <select name="status" class="rounded-lg border border-gray-300 px-2.5 py-1.5 text-xs">
                              <option value="pending" <?= $tSt === 'pending' ? 'selected' : '' ?>>Pending</option>
                              <option value="in_progress" <?= $tSt === 'in_progress' ? 'selected' : '' ?>>Dikerjakan</option>
                              <option value="completed" <?= $tSt === 'completed' ? 'selected' : '' ?>>Selesai</option>
                            </select>
                            <button type="submit" class="rounded-lg bg-emerald-600 hover:bg-emerald-700 text-white px-3 py-1.5 text-xs font-semibold">Simpan</button>
                          </form>
                          <?php if ($isAdmin): ?>
                            <div class="flex items-center gap-3 mt-1.5">
                              <a href="/panel.php?tab=tasks&edit=<?= (int) ($t['id'] ?? 0) ?>" class="text-[11px] font-semibold text-emerald-700 hover:underline">Edit</a>
                              <form method="POST" onsubmit="return confirm('Hapus tugas ini?')">
                                <input type="hidden" name="action" value="delete_task" />
                                <input type="hidden" name="id" value="<?= (int) ($t['id'] ?? 0) ?>" />
                                <button type="submit" class="text-[11px] font-semibold text-red-600 hover:text-red-700">Hapus Tugas</button>
                              </form>
                            </div>
                          <?php endif; ?>
                        </td>
                      </tr>
                    <?php endforeach; ?>
                    <?php if (empty($filteredTasks)): ?>
                      <tr><td colspan="4" class="px-6 py-8 text-center text-gray-400">Belum ada tugas pemeliharaan pada kategori ini.</td></tr>
                    <?php endif; ?>
                  </tbody>
                </table>
              </div>
              <?= render_pagination($__cur_tasks, $__totp_tasks, $__tot_tasks, '/panel.php?tab=tasks&st=' . urlencode($taskFilter), 'p') ?>
            </div>
          </div>

        <?php elseif ($tab === 'reports'): ?>
          <?php
            $statusLabels = [
              'open' => ['label' => 'Menunggu', 'cls' => 'bg-gray-100 text-gray-700'],
              'acknowledged' => ['label' => 'Diterima', 'cls' => 'bg-blue-50 text-blue-700'],
              'in_progress' => ['label' => 'Dikerjakan', 'cls' => 'bg-amber-50 text-amber-700'],
              'resolved' => ['label' => 'Selesai', 'cls' => 'bg-emerald-50 text-emerald-700'],
            ];
            $repFilter = $_GET['st'] ?? 'all';
            $repCntAll = count($reports);
            $repCntOpen = 0; $repCntAck = 0; $repCntProg = 0; $repCntRes = 0;
            foreach ($reports as $rIt) {
              $rk = $rIt['status'] ?? 'open';
              if ($rk === 'acknowledged') $repCntAck++;
              elseif ($rk === 'in_progress') $repCntProg++;
              elseif ($rk === 'resolved') $repCntRes++;
              else $repCntOpen++;
            }
            $filteredReps = array_values(array_filter($reports, function ($rIt) use ($repFilter) {
              if ($repFilter === 'all') return true;
              return ($rIt['status'] ?? 'open') === $repFilter;
            }));
          ?>
          <div class="bg-white rounded-xl border border-gray-200 overflow-hidden">
            <div class="px-6 py-4 border-b border-gray-200 flex flex-wrap items-center justify-between gap-2">
              <div class="font-bold text-gray-900">Semua Laporan Kerusakan Fasilitas</div>
              <div class="flex flex-wrap gap-1.5 text-[11px] font-semibold">
                <a href="/panel.php?tab=reports&st=all" class="px-2.5 py-1 rounded-lg <?= $repFilter === 'all' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Semua (<?= $repCntAll ?>)</a>
                <a href="/panel.php?tab=reports&st=open" class="px-2.5 py-1 rounded-lg <?= $repFilter === 'open' ? 'bg-gray-700 text-white' : 'bg-gray-100 text-gray-700' ?>">Menunggu (<?= $repCntOpen ?>)</a>
                <a href="/panel.php?tab=reports&st=acknowledged" class="px-2.5 py-1 rounded-lg <?= $repFilter === 'acknowledged' ? 'bg-blue-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Diterima (<?= $repCntAck ?>)</a>
                <a href="/panel.php?tab=reports&st=in_progress" class="px-2.5 py-1 rounded-lg <?= $repFilter === 'in_progress' ? 'bg-amber-500 text-white' : 'bg-gray-100 text-gray-700' ?>">Dikerjakan (<?= $repCntProg ?>)</a>
                <a href="/panel.php?tab=reports&st=resolved" class="px-2.5 py-1 rounded-lg <?= $repFilter === 'resolved' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Selesai (<?= $repCntRes ?>)</a>
              </div>
            </div>
            <div class="overflow-x-auto">
              <table class="w-full text-sm text-left">
                <thead class="bg-gray-50 text-xs uppercase text-gray-500 border-b border-gray-200">
                  <tr>
                    <th class="px-5 py-3">Laporan</th>
                    <th class="px-5 py-3">Pelapor</th>
                    <th class="px-5 py-3">Status</th>
                    <th class="px-5 py-3">Ubah Status &amp; Pesan ke Pelapor</th>
                  </tr>
                </thead>
                <tbody class="divide-y divide-gray-100">
                  <?php [$__pg_reports, $__cur_reports, $__totp_reports, $__tot_reports] = paginate_items($filteredReps, 'p', 20); ?>
              <?php foreach ($__pg_reports as $rep): ?>
                    <?php
                      $stKey = $rep['status'] ?? 'open';
                      $stMeta = $statusLabels[$stKey] ?? $statusLabels['open'];
                    ?>
                    <tr class="<?= $stKey === 'resolved' ? 'opacity-60 bg-gray-50' : '' ?>">
                      <td class="px-5 py-4 align-top">
                        <div class="font-semibold text-gray-900"><?= e_html($rep['title'] ?? '-') ?></div>
                        <div class="text-xs text-gray-500"><?= e_html($rep['location'] ?? '-') ?> • <?= e_html($rep['description'] ?? '') ?></div>
                        <?php if (!empty($rep['notes'])): ?>
                          <div class="mt-1.5 text-xs text-emerald-800 bg-emerald-50 border border-emerald-200 rounded-lg px-2.5 py-1.5">
                            <strong>Pesan ke Jamaah:</strong> <?= e_html($rep['notes']) ?>
                          </div>
                        <?php endif; ?>
                        <div class="flex flex-wrap gap-3 mt-2.5">
                          <?php if (!empty($rep['image_path'])): ?>
                            <?php $admBeforeUrl = storage_url($rep['image_path']); ?>
                            <a href="<?= e_html($admBeforeUrl) ?>" target="_blank" class="block group">
                              <div class="text-[10px] font-bold text-gray-500 uppercase mb-1">Foto Before (Jamaah)</div>
                              <img src="<?= e_html($admBeforeUrl) ?>" alt="Foto Before" class="w-28 h-20 object-cover rounded-lg border border-gray-200 group-hover:ring-2 group-hover:ring-emerald-400 transition" />
                            </a>
                          <?php else: ?>
                            <div class="text-[11px] text-gray-400 italic">Tanpa foto Before</div>
                          <?php endif; ?>
                          <?php if (!empty($rep['after_image_path'])): ?>
                            <?php $admAfterUrl = storage_url($rep['after_image_path']); ?>
                            <a href="<?= e_html($admAfterUrl) ?>" target="_blank" class="block group">
                              <div class="text-[10px] font-bold text-emerald-700 uppercase mb-1">Foto After (Selesai)</div>
                              <img src="<?= e_html($admAfterUrl) ?>" alt="Foto After" class="w-28 h-20 object-cover rounded-lg border border-emerald-200 group-hover:ring-2 group-hover:ring-emerald-500 transition" />
                            </a>
                          <?php endif; ?>
                        </div>
                      </td>
                      <td class="px-5 py-4 align-top text-xs text-gray-600 whitespace-nowrap"><?= e_html($rep['reporter_name'] ?? '-') ?></td>
                      <td class="px-5 py-4 align-top whitespace-nowrap">
                        <span class="rounded-full px-2.5 py-1 text-xs font-semibold <?= $stMeta['cls'] ?>"><?= e_html($stMeta['label']) ?></span>
                      </td>
                      <td class="px-5 py-4 align-top">
                        <form method="POST" enctype="multipart/form-data" class="flex flex-col gap-2 min-w-[270px]">
                          <input type="hidden" name="action" value="update_report_status" />
                          <input type="hidden" name="report_id" value="<?= (int) ($rep['id'] ?? 0) ?>" />
                          <div class="flex gap-2">
                            <select name="status" class="rounded-lg border border-gray-300 px-2 py-1.5 text-xs">
                              <option value="open" <?= $stKey === 'open' ? 'selected' : '' ?>>Menunggu</option>
                              <option value="acknowledged" <?= $stKey === 'acknowledged' ? 'selected' : '' ?>>Diterima</option>
                              <option value="in_progress" <?= $stKey === 'in_progress' ? 'selected' : '' ?>>Dikerjakan</option>
                              <option value="resolved" <?= $stKey === 'resolved' ? 'selected' : '' ?>>Selesai</option>
                            </select>
                            <input type="text" name="notes" placeholder="Tulis pesan balasan ke jamaah..." value="<?= e_html($rep['notes'] ?? '') ?>" class="flex-1 rounded-lg border border-gray-300 px-2.5 py-1.5 text-xs" />
                          </div>
                          <div class="flex flex-wrap items-center justify-between gap-2">
                            <label class="text-[11px] text-gray-600 flex-1">
                              <span class="font-semibold block mb-0.5">Foto After (Bukti Selesai):</span>
                              <input type="file" name="after_photo" accept="image/*" class="text-[11px] text-gray-500 w-full" />
                            </label>
                            <button type="submit" class="rounded-lg bg-emerald-600 hover:bg-emerald-700 text-white px-3.5 py-1.5 text-xs font-semibold shrink-0">Simpan</button>
                          </div>
                        </form>
                        <?php if ($isAdmin): ?>
                          <form method="POST" class="mt-1.5" onsubmit="return confirm('Hapus laporan ini?')">
                            <input type="hidden" name="action" value="delete_report" />
                            <input type="hidden" name="id" value="<?= (int) ($rep['id'] ?? 0) ?>" />
                            <button type="submit" class="text-[11px] font-semibold text-red-600 hover:text-red-700">Hapus Laporan</button>
                          </form>
                        <?php endif; ?>
                      </td>
                    </tr>
                  <?php endforeach; ?>
                  <?php if (empty($reports)): ?>
                    <tr><td colspan="4" class="px-6 py-8 text-center text-gray-400">Belum ada laporan fasilitas.</td></tr>
                  <?php endif; ?>
                </tbody>
              </table>
            </div>
              <?= render_pagination($__cur_reports, $__totp_reports, $__tot_reports, '/panel.php?tab=reports', 'p') ?>
          </div>

        <?php elseif ($tab === 'bansos' && $isAdmin): ?>
          <?php
            $editSpId = (int) ($_GET['edit'] ?? 0);
            $editSp = null;
            foreach ($socialPrograms as $spItem) {
              if ((int) ($spItem['id'] ?? 0) === $editSpId) { $editSp = $spItem; break; }
            }
          ?>
          <div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
            <div class="lg:col-span-5 bg-white rounded-xl border border-gray-200 p-6 h-fit">
              <h2 class="font-bold text-gray-900 mb-4"><?= $editSp ? 'Edit Program Bansos' : 'Tambah Program Bansos' ?></h2>
              <form method="POST" class="space-y-3">
                <input type="hidden" name="action" value="save_social_program" />
                <?php if ($editSp): ?><input type="hidden" name="id" value="<?= (int) $editSp['id'] ?>" /><?php endif; ?>
                <input type="text" name="title" required placeholder="Nama Program Bansos" value="<?= e_html($editSp['title'] ?? '') ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                <div class="grid grid-cols-2 gap-2">
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Anggaran (Rp)</label>
                    <input type="number" name="budget" min="0" placeholder="Anggaran (Rp)" value="<?= e_html($editSp['budget'] ?? '0') ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Batas Tanggal (Opsional, WIB)</label>
                    <input type="date" name="end_date" value="<?= e_html(substr((string) ($editSp['end_date'] ?? ''), 0, 10)) ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                </div>
                <select name="status" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm">
                  <option value="active" <?= ($editSp['status'] ?? 'active') === 'active' ? 'selected' : '' ?>>Aktif</option>
                  <option value="in_progress" <?= in_array(($editSp['status'] ?? ''), ['in_progress', 'pending'], true) ? 'selected' : '' ?>>Diproses</option>
                  <option value="completed" <?= ($editSp['status'] ?? '') === 'completed' ? 'selected' : '' ?>>Selesai</option>
                  <option value="cancelled" <?= ($editSp['status'] ?? '') === 'cancelled' ? 'selected' : '' ?>>Dibatalkan</option>
                </select>
                <textarea name="description" rows="3" required placeholder="Deskripsi program" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"><?= e_html($editSp['description'] ?? '') ?></textarea>
                <div class="flex gap-2">
                  <button type="submit" class="flex-1 rounded-lg bg-emerald-600 text-white font-semibold py-2 text-sm">Simpan</button>
                  <?php if ($editSp): ?><a href="/panel.php?tab=bansos" class="rounded-lg border border-gray-300 px-4 py-2 text-sm font-semibold">Batal</a><?php endif; ?>
                </div>
              </form>
            </div>
            <?php
              $spFilter = $_GET['st'] ?? 'all';
              $spCntAll = count($socialPrograms);
              $spCntAct = 0; $spCntProc = 0; $spCntDone = 0;
              foreach ($socialPrograms as $sIt) {
                $ss = strtolower((string) ($sIt['status'] ?? 'active'));
                if (in_array($ss, ['completed', 'cancelled'], true)) $spCntDone++;
                elseif (in_array($ss, ['in_progress', 'pending'], true)) $spCntProc++;
                else $spCntAct++;
              }
              $filteredSp = array_values(array_filter($socialPrograms, function ($sIt) use ($spFilter) {
                $ss = strtolower((string) ($sIt['status'] ?? 'active'));
                if ($spFilter === 'all') return true;
                if ($spFilter === 'completed') return in_array($ss, ['completed', 'cancelled'], true);
                if ($spFilter === 'in_progress') return in_array($ss, ['in_progress', 'pending'], true);
                return $ss === 'active';
              }));
            ?>
            <div class="lg:col-span-7 bg-white rounded-xl border border-gray-200 divide-y divide-gray-100 min-w-0">
              <div class="px-5 py-3.5 flex flex-wrap items-center justify-between gap-2">
                <div class="font-bold text-sm text-gray-900">Daftar Program Bansos</div>
                <div class="flex flex-wrap gap-1.5 text-[11px] font-semibold">
                  <a href="/panel.php?tab=bansos&st=all" class="px-2.5 py-1 rounded-lg <?= $spFilter === 'all' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Semua (<?= $spCntAll ?>)</a>
                  <a href="/panel.php?tab=bansos&st=active" class="px-2.5 py-1 rounded-lg <?= $spFilter === 'active' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Aktif (<?= $spCntAct ?>)</a>
                  <a href="/panel.php?tab=bansos&st=in_progress" class="px-2.5 py-1 rounded-lg <?= $spFilter === 'in_progress' ? 'bg-amber-500 text-white' : 'bg-gray-100 text-gray-700' ?>">Diproses (<?= $spCntProc ?>)</a>
                  <a href="/panel.php?tab=bansos&st=completed" class="px-2.5 py-1 rounded-lg <?= $spFilter === 'completed' ? 'bg-gray-700 text-white' : 'bg-gray-100 text-gray-700' ?>">Selesai (<?= $spCntDone ?>)</a>
                </div>
              </div>
              <?php [$__pg_socialPrograms, $__cur_socialPrograms, $__totp_socialPrograms, $__tot_socialPrograms] = paginate_items($filteredSp, 'p', 20); ?>
              <?php foreach ($__pg_socialPrograms as $sp): ?>
                <?php
                  $spSt = strtolower($sp['status'] ?? 'active');
                  $spMuted = in_array($spSt, ['completed', 'cancelled'], true);
                  $spBadge = $spSt === 'active' ? 'bg-emerald-50 text-emerald-700' : ($spSt === 'in_progress' ? 'bg-amber-50 text-amber-700' : ($spSt === 'pending' ? 'bg-blue-50 text-blue-700' : 'bg-gray-200 text-gray-700'));
                  $spBudget = (float) ($sp['budget'] ?? 0);
                  $spDisb = (float) ($sp['disbursed_amount'] ?? 0);
                  $spPct = $spBudget > 0 ? min(100, round(($spDisb / $spBudget) * 100)) : 0;
                  $spApps = (int) ($sp['applicants_count'] ?? 0);
                ?>
                <div class="p-4 space-y-2 <?= $spMuted ? 'opacity-60 bg-gray-50' : '' ?>">
                  <div class="flex justify-between items-start gap-4">
                    <div class="min-w-0 flex-1">
                      <div class="flex flex-wrap items-center gap-2">
                        <span class="font-semibold text-sm text-gray-900"><?= e_html($sp['title'] ?? '-') ?></span>
                        <span class="rounded-full px-2 py-0.5 text-[10px] font-bold <?= $spBadge ?>"><?= e_html($spSt) ?></span>
                        <span class="rounded-full bg-indigo-50 text-indigo-700 px-2 py-0.5 text-[10px] font-bold"><?= $spApps ?> Pemohon</span>
                      </div>
                      <div class="text-xs text-gray-500 mt-1"><?= e_html($sp['description'] ?? '') ?></div>
                      <div class="text-xs text-emerald-700 font-semibold mt-1">
                        Tersalurkan <?= format_rupiah($spDisb) ?> / Anggaran <?= format_rupiah($spBudget) ?><?= $spBudget > 0 ? " ({$spPct}%)" : '' ?>
                        <?php if (!empty($sp['end_date'])): ?>
                          <span class="text-gray-400 font-normal"> • S/d <?= e_html(substr((string) $sp['end_date'], 0, 10)) ?></span>
                        <?php endif; ?>
                      </div>
                      <?php if ($spBudget > 0): ?>
                        <div class="w-full bg-gray-200 rounded-full h-1.5 mt-1.5 overflow-hidden">
                          <div class="h-1.5 rounded-full <?= $spMuted ? 'bg-gray-500' : 'bg-emerald-600' ?>" style="width: <?= $spPct ?>%"></div>
                        </div>
                      <?php endif; ?>
                    </div>
                    <div class="flex items-center gap-3 shrink-0">
                      <a href="/panel.php?tab=bansos&edit=<?= (int) $sp['id'] ?>" class="text-xs font-semibold text-emerald-700">Edit</a>
                      <form method="POST" onsubmit="return confirm('Hapus program ini beserta pengajuan terkait?')">
                        <input type="hidden" name="action" value="delete_social_program" />
                        <input type="hidden" name="id" value="<?= (int) $sp['id'] ?>" />
                        <button type="submit" class="text-xs font-semibold text-red-600">Hapus</button>
                      </form>
                    </div>
                  </div>
                  <?php if ($spSt === 'completed'): ?>
                    <div class="pt-2 border-t border-gray-200/70 flex flex-wrap items-center gap-3 text-[11px]">
                      <?php if (!empty($sp['before_image_path'])): ?>
                        <a href="<?= e_html(storage_url($sp['before_image_path'])) ?>" target="_blank" class="text-emerald-700 font-semibold underline">Foto Before</a>
                      <?php endif; ?>
                      <?php if (!empty($sp['after_image_path'])): ?>
                        <a href="<?= e_html(storage_url($sp['after_image_path'])) ?>" target="_blank" class="text-emerald-700 font-semibold underline">Foto After</a>
                      <?php endif; ?>
                      <form method="POST" enctype="multipart/form-data" class="flex flex-wrap items-center gap-1.5">
                        <input type="hidden" name="action" value="upload_before_after" />
                        <input type="hidden" name="entity" value="bansos" />
                        <input type="hidden" name="entity_id" value="<?= (int) ($sp['id'] ?? 0) ?>" />
                        <input type="hidden" name="redirect_tab" value="bansos" />
                        <select name="kind" class="rounded border border-gray-300 px-1.5 py-0.5 text-[11px]">
                          <option value="before">Before</option>
                          <option value="after">After</option>
                        </select>
                        <input type="file" name="photo" accept="image/*" required class="text-[11px] text-gray-500 w-36" />
                        <button type="submit" class="rounded bg-gray-800 text-white px-2 py-0.5 text-[11px] font-semibold">Upload</button>
                      </form>
                    </div>
                  <?php endif; ?>
                </div>
              <?php endforeach; ?>
              <?php if (empty($filteredSp)): ?>
                <div class="px-5 py-8 text-center text-sm text-gray-400">Belum ada program bansos pada kategori ini.</div>
              <?php endif; ?>
              <?= render_pagination($__cur_socialPrograms, $__totp_socialPrograms, $__tot_socialPrograms, '/panel.php?tab=bansos&st=' . urlencode($spFilter), 'p') ?>
            </div>
          </div>

        <?php elseif ($tab === 'zakat' && $isAdmin): ?>
          <?php
            $zCollected = 0.0;
            $zCntAll = count($zakatTransactions); $zCntPaid = 0; $zCntPend = 0; $zCntCan = 0;
            foreach ($zakatTransactions as $ztItem) {
              $st = strtolower((string) ($ztItem['payment_status'] ?? 'pending'));
              if ($st === 'paid') { $zCollected += (float) ($ztItem['total_amount'] ?? 0); $zCntPaid++; }
              elseif ($st === 'pending') $zCntPend++;
              else $zCntCan++;
            }
            $zDisbursed = 0.0; $zRiceKg = 0.0;
            foreach ($zakatDistributions as $zdItem) {
              $zDisbursed += (float) ($zdItem['amount'] ?? 0);
              $zRiceKg += (float) ($zdItem['rice_kg'] ?? 0);
            }
            $zRemaining = max(0.0, $zCollected - $zDisbursed);
            $ztFilter = $_GET['st_zt'] ?? 'all';
            $filteredZt = array_values(array_filter($zakatTransactions, function ($ztItem) use ($ztFilter) {
              $st = strtolower((string) ($ztItem['payment_status'] ?? 'pending'));
              if ($ztFilter === 'all') return true;
              if ($ztFilter === 'cancelled') return in_array($st, ['cancelled', 'expired'], true);
              return $st === $ztFilter;
            }));
          ?>
          <div class="space-y-6">
            <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
              <div class="bg-white rounded-xl p-4 border border-gray-200">
                <div class="text-xs font-medium text-gray-500">Total Zakat Terkumpul (Paid)</div>
                <div class="text-xl font-bold text-emerald-700 mt-1"><?= format_rupiah($zCollected) ?></div>
              </div>
              <div class="bg-white rounded-xl p-4 border border-gray-200">
                <div class="text-xs font-medium text-gray-500">Total Zakat Tersalurkan</div>
                <div class="text-xl font-bold text-blue-700 mt-1"><?= format_rupiah($zDisbursed) ?></div>
              </div>
              <div class="bg-white rounded-xl p-4 border border-gray-200">
                <div class="text-xs font-medium text-gray-500">Sisa Dana Zakat</div>
                <div class="text-xl font-bold text-amber-600 mt-1"><?= format_rupiah($zRemaining) ?></div>
              </div>
              <div class="bg-white rounded-xl p-4 border border-gray-200">
                <div class="text-xs font-medium text-gray-500">Beras Tersalurkan</div>
                <div class="text-xl font-bold text-gray-900 mt-1"><?= number_format($zRiceKg, 1, ',', '.') ?> kg</div>
              </div>
            </div>
            <?php
              $editZpId = (int) ($_GET['edit_zp'] ?? 0);
              $editZp = null;
              foreach ($zakatPeriods as $zpItem) {
                if ((int) ($zpItem['id'] ?? 0) === $editZpId) { $editZp = $zpItem; break; }
              }
            ?>
            <div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
              <div class="lg:col-span-5 bg-white rounded-xl border border-gray-200 p-6 h-fit">
                <h2 class="font-bold text-gray-900 mb-4"><?= $editZp ? 'Edit Periode Zakat' : 'Tambah Periode Zakat' ?></h2>
                <form method="POST" class="space-y-3">
                  <input type="hidden" name="action" value="create_zakat_period" />
                  <?php if ($editZp): ?><input type="hidden" name="id" value="<?= (int) $editZp['id'] ?>" /><?php endif; ?>
                  <input type="text" name="name" required value="<?= e_html($editZp['name'] ?? ($editZp['notes'] ?? ($editZp['hijri_year'] ?? ''))) ?>" placeholder="Nama Periode (misal: Ramadhan 1447 H)" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  <div class="grid grid-cols-2 gap-2">
                    <input type="number" name="year" required value="<?= (int) ($editZp['year'] ?? 2026) ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                    <input type="number" name="fitrah_amount_cash" required value="<?= (int) ($editZp['fitrah_amount'] ?? ($editZp['fitrah_cash'] ?? ($editZp['fitrah_amount_cash'] ?? 45000))) ?>" placeholder="Nominal Fitrah (Rp)" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                  <textarea name="description" rows="2" placeholder="Keterangan" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"><?= e_html($editZp['description'] ?? '') ?></textarea>
                  <div class="flex gap-2">
                    <button type="submit" class="flex-1 rounded-lg bg-emerald-600 text-white font-semibold py-2 text-sm"><?= $editZp ? 'Update Periode' : 'Simpan Periode' ?></button>
                    <?php if ($editZp): ?><a href="/panel.php?tab=zakat" class="rounded-lg border border-gray-300 px-3 py-2 text-sm font-semibold text-gray-700">Batal</a><?php endif; ?>
                  </div>
                </form>
              </div>
              <div class="lg:col-span-7 bg-white rounded-xl border border-gray-200 divide-y divide-gray-100">
                <div class="px-5 py-3.5 font-bold text-sm text-gray-900">Daftar Periode Zakat</div>
                <?php [$__pg_zp, $__cur_zp, $__totp_zp, $__tot_zp] = paginate_items($zakatPeriods, 'p_zp', 20); ?>
                <?php foreach ($__pg_zp as $zp): ?>
                  <div class="p-4 flex justify-between items-center gap-4">
                    <div>
                      <div class="font-semibold text-sm text-gray-900"><?= e_html($zp['name'] ?? ($zp['notes'] ?? ($zp['hijri_year'] ?? ($zp['year'] ?? '-')))) ?> (<?= e_html($zp['year'] ?? '') ?>)</div>
                      <div class="text-xs text-gray-500">Fitrah: <?= format_rupiah($zp['fitrah_amount'] ?? ($zp['fitrah_cash'] ?? ($zp['fitrah_amount_cash'] ?? 45000))) ?> • Beras: <?= e_html($zp['rice_kg'] ?? ($zp['fitrah_rice_kg'] ?? '2.5')) ?> kg</div>
                    </div>
                    <div class="flex items-center gap-3 shrink-0">
                      <a href="/panel.php?tab=zakat&edit_zp=<?= (int) $zp['id'] ?>" class="text-xs font-semibold text-emerald-700 hover:text-emerald-800">Edit</a>
                      <form method="POST" onsubmit="return confirm('Hapus periode ini?')">
                        <input type="hidden" name="action" value="delete_zakat_period" />
                        <input type="hidden" name="id" value="<?= (int) $zp['id'] ?>" />
                        <button type="submit" class="text-xs font-semibold text-red-600">Hapus</button>
                      </form>
                    </div>
                  </div>
                <?php endforeach; ?>
                <?= render_pagination($__cur_zp, $__totp_zp, $__tot_zp, '/panel.php?tab=zakat', 'p_zp') ?>
              </div>
            </div>

            <div class="bg-white rounded-xl border border-gray-200 overflow-hidden">
              <div class="px-6 py-4 border-b border-gray-200 flex flex-wrap items-center justify-between gap-2">
                <div class="font-bold text-gray-900">Daftar Pembayar Zakat (Muzakki) &amp; Invoice</div>
                <div class="flex flex-wrap gap-1.5 text-[11px] font-semibold">
                  <a href="/panel.php?tab=zakat&st_zt=all" class="px-2.5 py-1 rounded-lg <?= $ztFilter === 'all' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Semua (<?= $zCntAll ?>)</a>
                  <a href="/panel.php?tab=zakat&st_zt=paid" class="px-2.5 py-1 rounded-lg <?= $ztFilter === 'paid' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Paid (<?= $zCntPaid ?>)</a>
                  <a href="/panel.php?tab=zakat&st_zt=pending" class="px-2.5 py-1 rounded-lg <?= $ztFilter === 'pending' ? 'bg-amber-500 text-white' : 'bg-gray-100 text-gray-700' ?>">Pending (<?= $zCntPend ?>)</a>
                  <a href="/panel.php?tab=zakat&st_zt=cancelled" class="px-2.5 py-1 rounded-lg <?= $ztFilter === 'cancelled' ? 'bg-red-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Cancelled (<?= $zCntCan ?>)</a>
                </div>
              </div>
              <div class="overflow-x-auto">
                <table class="w-full text-sm text-left">
                  <thead class="bg-gray-50 text-xs uppercase text-gray-500 border-b border-gray-200">
                    <tr>
                      <th class="px-5 py-3">Muzakki</th>
                      <th class="px-5 py-3">Jenis &amp; Metode</th>
                      <th class="px-5 py-3">Nominal</th>
                      <th class="px-5 py-3">Status &amp; Invoice</th>
                    </tr>
                  </thead>
                  <tbody class="divide-y divide-gray-100">
                    <?php [$__pg_zt, $__cur_zt, $__totp_zt, $__tot_zt] = paginate_items($filteredZt, 'p_zt', 20); ?>
                    <?php foreach ($__pg_zt as $zt): ?>
                      <tr>
                        <td class="px-5 py-3">
                          <div class="font-semibold text-gray-900"><?= e_html($zt['payer_name'] ?? '-') ?></div>
                          <div class="text-xs text-gray-500"><?= e_html($zt['order_id'] ?? '-') ?> • <?= e_html($zt['payer_email'] ?? ($zt['user_email'] ?? '-')) ?></div>
                        </td>
                        <td class="px-5 py-3 text-xs">
                          <span class="font-bold uppercase"><?= e_html($zt['type'] ?? '-') ?></span>
                          <div class="text-gray-500">Payment: <?= e_html(strtoupper($zt['payment_method'] ?? 'midtrans')) ?></div>
                        </td>
                        <td class="px-5 py-3 font-bold text-emerald-700"><?= format_rupiah($zt['total_amount'] ?? 0) ?></td>
                        <td class="px-5 py-3">
                          <div class="flex flex-wrap items-center gap-2">
                            <form method="POST" class="flex items-center gap-1">
                              <input type="hidden" name="action" value="update_zakat_tx_status" />
                              <input type="hidden" name="id" value="<?= (int) $zt['id'] ?>" />
                              <select name="status" class="rounded border border-gray-300 px-2 py-1 text-xs">
                                <?php foreach (['pending', 'paid', 'cancelled', 'expired'] as $zst): ?>
                                  <option value="<?= $zst ?>" <?= ($zt['payment_status'] ?? 'pending') === $zst ? 'selected' : '' ?>><?= strtoupper($zst) ?></option>
                                <?php endforeach; ?>
                              </select>
                              <button type="submit" class="rounded bg-emerald-600 text-white px-2 py-1 text-xs font-semibold">Set</button>
                            </form>
                            <?php if (!empty($zt['order_id'])): ?>
                              <a href="/invoice.php?type=zakat&amp;order_id=<?= urlencode($zt['order_id']) ?>" target="_blank"
                                 class="rounded border border-indigo-200 bg-indigo-50 px-2.5 py-1 text-xs font-semibold text-indigo-700 hover:bg-indigo-100">
                                Invoice PDF
                              </a>
                            <?php endif; ?>
                            <form method="POST" onsubmit="return confirm('Hapus transaksi zakat ini?')">
                              <input type="hidden" name="action" value="delete_zakat_transaction" />
                              <input type="hidden" name="id" value="<?= (int) $zt['id'] ?>" />
                              <button type="submit" class="text-xs font-semibold text-red-600 hover:text-red-700">Hapus</button>
                            </form>
                          </div>
                        </td>
                      </tr>
                    <?php endforeach; ?>
                    <?php if (empty($zakatTransactions)): ?>
                      <tr><td colspan="4" class="px-6 py-8 text-center text-gray-400">Belum ada transaksi zakat.</td></tr>
                    <?php endif; ?>
                  </tbody>
                </table>
              </div>
              <?= render_pagination($__cur_zt, $__totp_zt, $__tot_zt, '/panel.php?tab=zakat', 'p_zt') ?>
            </div>

            <div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
              <div class="lg:col-span-5 bg-white rounded-xl border border-gray-200 p-6 h-fit">
                <h2 class="font-bold text-gray-900 mb-4">Catat Penyaluran Zakat &amp; Bukti Foto</h2>
                <form method="POST" enctype="multipart/form-data" class="space-y-3">
                  <input type="hidden" name="action" value="create_zakat_distribution" />
                  <input type="text" name="mustahik_name" required placeholder="Nama Penerima / Mustahik" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  <select name="asnaf_category" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm">
                    <?php foreach (['fakir', 'miskin', 'amil', 'mualaf', 'riqab', 'gharimin', 'fisabilillah', 'ibnu_sabil'] as $as): ?>
                      <option value="<?= $as ?>"><?= strtoupper($as) ?></option>
                    <?php endforeach; ?>
                  </select>
                  <div class="grid grid-cols-2 gap-2">
                    <input type="number" name="amount" min="0" value="0" placeholder="Nominal (Rp)" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                    <input type="number" step="0.5" name="rice_kg" min="0" value="0" placeholder="Beras (kg)" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                  <div class="grid grid-cols-2 gap-2">
                    <input type="date" name="distributed_at" required value="<?= date('Y-m-d') ?>" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                    <input type="text" name="officer_name" value="<?= e_html($user['name'] ?? 'Amil Masjid BGC') ?>" placeholder="Petugas" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm" />
                  </div>
                  <textarea name="notes" rows="2" placeholder="Keterangan penyaluran" class="w-full rounded-lg border border-gray-300 px-3 py-2 text-sm"></textarea>
                  <div>
                    <label class="block text-xs font-semibold text-gray-700 mb-1">Upload Foto Bukti Penyaluran</label>
                    <input type="file" name="proof_image" accept="image/*" class="w-full text-xs text-gray-500" />
                  </div>
                  <button type="submit" class="w-full rounded-lg bg-emerald-600 text-white font-semibold py-2 text-sm">Simpan Bukti Penyaluran</button>
                </form>
              </div>
              <div class="lg:col-span-7 bg-white rounded-xl border border-gray-200 divide-y divide-gray-100">
                <div class="px-5 py-3.5 font-bold text-sm text-gray-900">Riwayat Penyaluran Zakat ke Mustahik</div>
                <?php [$__pg_zd, $__cur_zd, $__totp_zd, $__tot_zd] = paginate_items($zakatDistributions, 'p_zd', 20); ?>
                <?php foreach ($__pg_zd as $zd): ?>
                  <div class="p-4 flex justify-between items-start gap-4">
                    <div class="space-y-1.5 flex-1">
                      <div class="font-semibold text-sm text-gray-900">
                        <?= e_html($zd['recipient_name'] ?? ($zd['mustahik_name'] ?? '-')) ?>
                        <span class="rounded-full bg-emerald-50 text-emerald-700 px-2 py-0.5 text-[10px] font-bold uppercase ml-1"><?= e_html($zd['asnaf_category'] ?? '-') ?></span>
                      </div>
                      <div class="text-xs text-gray-500"><?= format_rupiah($zd['amount'] ?? 0) ?> • <?= e_html($zd['distributed_at'] ?? '-') ?> • Petugas: <?= e_html($zd['officer_name'] ?? '-') ?></div>
                      <?php if (!empty($zd['notes'])): ?>
                        <div class="text-xs text-gray-600"><?= e_html($zd['notes']) ?></div>
                      <?php endif; ?>
                      <?php if (!empty($zd['documentation_url'])): ?>
                        <?php $admZDocUrl = storage_url($zd['documentation_url']); ?>
                        <a href="<?= e_html($admZDocUrl) ?>" target="_blank" class="inline-block pt-1">
                          <img src="<?= e_html($admZDocUrl) ?>" alt="Bukti Penyaluran Zakat" class="w-40 h-28 object-cover rounded-lg border border-gray-200 hover:ring-2 hover:ring-emerald-400 transition" />
                        </a>
                      <?php else: ?>
                        <div class="text-[11px] text-amber-700 italic">Belum ada foto bukti penyaluran.</div>
                      <?php endif; ?>
                      <form method="POST" enctype="multipart/form-data" class="flex flex-wrap items-center gap-2 pt-1">
                        <input type="hidden" name="action" value="upload_zakat_dist_photo" />
                        <input type="hidden" name="dist_id" value="<?= (int) $zd['id'] ?>" />
                        <input type="file" name="proof_image" accept="image/*" required class="text-[11px] text-gray-500 w-48" />
                        <button type="submit" class="rounded-lg bg-gray-800 hover:bg-gray-900 text-white px-2.5 py-1 text-[11px] font-semibold">
                          <?= !empty($zd['documentation_url']) ? 'Ganti Foto Bukti' : 'Upload Foto Bukti' ?>
                        </button>
                      </form>
                    </div>
                    <form method="POST" onsubmit="return confirm('Hapus data penyaluran ini?')">
                      <input type="hidden" name="action" value="delete_zakat_distribution" />
                      <input type="hidden" name="id" value="<?= (int) $zd['id'] ?>" />
                      <button type="submit" class="text-xs font-semibold text-red-600">Hapus</button>
                    </form>
                  </div>
                <?php endforeach; ?>
                <?= render_pagination($__cur_zd, $__totp_zd, $__tot_zd, '/panel.php?tab=zakat', 'p_zd') ?>
                <?php if (empty($zakatDistributions)): ?>
                  <div class="p-6 text-center text-xs text-gray-400">Belum ada data penyaluran zakat.</div>
                <?php endif; ?>
              </div>
            </div>
          </div>

        <?php elseif ($tab === 'users' && $isAdmin): ?>
          <?php
            $uFilter = $_GET['st'] ?? 'all';
            $uSearch = trim($_GET['q'] ?? '');
            $uCntAll = count($users); $uCntJam = 0; $uCntMar = 0; $uCntAdm = 0;
            foreach ($users as $uIt) {
              $ur = strtolower((string) ($uIt['role'] ?? 'jamaah'));
              if ($ur === 'super_admin') $uCntAdm++;
              elseif ($ur === 'marbot') $uCntMar++;
              else $uCntJam++;
            }
            $filteredUsers = array_values(array_filter($users, function ($uIt) use ($uFilter, $uSearch) {
              $ur = strtolower((string) ($uIt['role'] ?? 'jamaah'));
              if ($uFilter !== 'all' && $ur !== $uFilter) return false;
              if ($uSearch !== '') {
                $hay = strtolower(($uIt['name'] ?? '') . ' ' . ($uIt['email'] ?? ''));
                if (strpos($hay, strtolower($uSearch)) === false) return false;
              }
              return true;
            }));
          ?>
          <div class="bg-white rounded-xl border border-gray-200 p-5 mb-5">
            <div class="font-bold text-sm text-gray-900 mb-3">+ Tambah Pengguna Baru</div>
            <form method="POST" class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-5 gap-2.5">
              <input type="hidden" name="action" value="create_user" />
              <input type="text" name="name" required placeholder="Nama Lengkap" class="rounded-lg border border-gray-300 px-3 py-2 text-xs" />
              <input type="email" name="email" required placeholder="Email" class="rounded-lg border border-gray-300 px-3 py-2 text-xs" />
              <input type="password" name="password" required minlength="6" placeholder="Password (min 6)" class="rounded-lg border border-gray-300 px-3 py-2 text-xs" />
              <select name="role" class="rounded-lg border border-gray-300 px-3 py-2 text-xs">
                <option value="jamaah">jamaah</option>
                <option value="marbot">marbot</option>
                <option value="super_admin">super_admin</option>
              </select>
              <button type="submit" class="rounded-lg bg-emerald-600 hover:bg-emerald-700 text-white font-semibold py-2 px-4 text-xs">Tambah Akun</button>
            </form>
          </div>
          <div class="bg-white rounded-xl border border-gray-200 overflow-hidden">
            <div class="px-6 py-4 border-b border-gray-200 space-y-2.5">
              <div class="flex flex-wrap items-center justify-between gap-2">
                <div class="font-bold text-gray-900">Kelola Akun Pengguna &amp; Role</div>
                <div class="flex flex-wrap gap-1.5 text-[11px] font-semibold">
                  <a href="/panel.php?tab=users&st=all" class="px-2.5 py-1 rounded-lg <?= $uFilter === 'all' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Semua (<?= $uCntAll ?>)</a>
                  <a href="/panel.php?tab=users&st=jamaah" class="px-2.5 py-1 rounded-lg <?= $uFilter === 'jamaah' ? 'bg-emerald-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Jamaah (<?= $uCntJam ?>)</a>
                  <a href="/panel.php?tab=users&st=marbot" class="px-2.5 py-1 rounded-lg <?= $uFilter === 'marbot' ? 'bg-blue-600 text-white' : 'bg-gray-100 text-gray-700' ?>">Marbot (<?= $uCntMar ?>)</a>
                  <a href="/panel.php?tab=users&st=super_admin" class="px-2.5 py-1 rounded-lg <?= $uFilter === 'super_admin' ? 'bg-gray-800 text-white' : 'bg-gray-100 text-gray-700' ?>">Super Admin (<?= $uCntAdm ?>)</a>
                </div>
              </div>
              <form method="GET" class="flex flex-wrap items-center gap-2 text-xs">
                <input type="hidden" name="tab" value="users" />
                <input type="hidden" name="st" value="<?= e_html($uFilter) ?>" />
                <input type="text" name="q" value="<?= e_html($uSearch) ?>" placeholder="Cari nama atau email..." class="flex-1 min-w-[200px] rounded-lg border border-gray-300 px-3 py-1.5 text-xs" />
                <button type="submit" class="rounded-lg bg-emerald-600 text-white px-3 py-1.5 font-semibold">Cari</button>
                <?php if ($uSearch !== ''): ?><a href="/panel.php?tab=users&st=<?= urlencode($uFilter) ?>" class="text-gray-500 hover:underline">Reset</a><?php endif; ?>
              </form>
            </div>
            <div class="overflow-x-auto">
              <table class="w-full text-sm text-left">
                <thead class="bg-gray-50 text-xs uppercase text-gray-500 border-b border-gray-200">
                  <tr>
                    <th class="px-6 py-3">Pengguna</th>
                    <th class="px-6 py-3">Role</th>
                    <th class="px-6 py-3">Aksi</th>
                  </tr>
                </thead>
                <tbody class="divide-y divide-gray-100">
                  <?php [$__pg_users, $__cur_users, $__totp_users, $__tot_users] = paginate_items($filteredUsers, 'p', 20); ?>
                  <?php foreach ($__pg_users as $u): ?>
                    <?php $isSelf = ((int) ($u['id'] ?? 0) === (int) ($user['id'] ?? 0)); ?>
                    <tr>
                      <td class="px-6 py-4">
                        <div class="font-semibold text-gray-900">
                          <?= e_html($u['name'] ?? '-') ?>
                          <?php if ($isSelf): ?><span class="ml-1 rounded-full bg-emerald-50 text-emerald-700 px-2 py-0.5 text-[10px] font-bold">Akun Anda</span><?php endif; ?>
                        </div>
                        <div class="text-xs text-gray-500"><?= e_html($u['email'] ?? '-') ?></div>
                      </td>
                      <td class="px-6 py-4">
                        <?php if ($isSelf): ?>
                          <span class="rounded-full bg-gray-100 text-gray-700 px-2.5 py-1 text-xs font-semibold"><?= e_html($u['role'] ?? 'super_admin') ?></span>
                        <?php else: ?>
                          <form method="POST" class="flex items-center gap-2">
                            <input type="hidden" name="action" value="update_role" />
                            <input type="hidden" name="user_id" value="<?= (int) ($u['id'] ?? 0) ?>" />
                            <select name="role" class="rounded-lg border border-gray-300 px-2.5 py-1 text-xs">
                              <option value="jamaah" <?= ($u['role'] ?? '') === 'jamaah' ? 'selected' : '' ?>>jamaah</option>
                              <option value="marbot" <?= ($u['role'] ?? '') === 'marbot' ? 'selected' : '' ?>>marbot</option>
                              <option value="super_admin" <?= ($u['role'] ?? '') === 'super_admin' ? 'selected' : '' ?>>super_admin</option>
                            </select>
                            <button type="submit" class="rounded-lg bg-emerald-600 text-white px-2.5 py-1 text-xs font-semibold">Simpan</button>
                          </form>
                        <?php endif; ?>
                      </td>
                      <td class="px-6 py-4">
                        <?php if ($isSelf): ?>
                          <span class="text-xs text-gray-400">Dilindungi</span>
                        <?php else: ?>
                          <form method="POST" onsubmit="return confirm('Hapus akun pengguna ini beserta seluruh data aktivitasnya?')">
                            <input type="hidden" name="action" value="delete_user" />
                            <input type="hidden" name="user_id" value="<?= (int) ($u['id'] ?? 0) ?>" />
                            <button type="submit" class="text-xs font-semibold text-red-600 hover:text-red-700">Hapus</button>
                          </form>
                        <?php endif; ?>
                      </td>
                    </tr>
                  <?php endforeach; ?>
                  <?php if (empty($filteredUsers)): ?>
                    <tr><td colspan="3" class="px-6 py-8 text-center text-gray-400">Tidak ada pengguna ditemukan.</td></tr>
                  <?php endif; ?>
                </tbody>
              </table>
            </div>
            <?= render_pagination($__cur_users, $__totp_users, $__tot_users, '/panel.php?tab=users&st=' . urlencode($uFilter) . '&q=' . urlencode($uSearch), 'p') ?>
          </div>

        <?php elseif ($tab === 'logs' && $isAdmin): ?>
          <?php
            $logSearch = trim($_GET['q'] ?? '');
            $filteredLogs = array_values(array_filter($activityLogs, function ($lIt) use ($logSearch) {
              if ($logSearch === '') return true;
              $hay = strtolower(($lIt['description'] ?? '') . ' ' . ($lIt['action'] ?? '') . ' ' . ($lIt['actor_name'] ?? ($lIt['user_name'] ?? '')));
              return strpos($hay, strtolower($logSearch)) !== false;
            }));
          ?>
          <div class="bg-white rounded-xl border border-gray-200 overflow-hidden">
            <div class="px-6 py-4 border-b border-gray-200 flex flex-wrap items-center justify-between gap-3">
              <div class="font-bold text-gray-900">Activity Log Sistem</div>
              <div class="flex flex-wrap items-center gap-2">
                <form method="GET" class="flex items-center gap-1.5 text-xs">
                  <input type="hidden" name="tab" value="logs" />
                  <input type="text" name="q" value="<?= e_html($logSearch) ?>" placeholder="Cari log / aktor / aksi..." class="rounded-lg border border-gray-300 px-2.5 py-1.5 text-xs" />
                  <button type="submit" class="rounded-lg bg-emerald-600 text-white px-3 py-1.5 font-semibold">Cari</button>
                  <?php if ($logSearch !== ''): ?><a href="/panel.php?tab=logs" class="text-gray-500 hover:underline px-1">Reset</a><?php endif; ?>
                </form>
                <form method="POST" onsubmit="return confirm('Kosongkan semua activity log?')">
                  <input type="hidden" name="action" value="clear_logs" />
                  <button type="submit" class="rounded-lg border border-red-200 text-red-600 hover:bg-red-50 px-3 py-1.5 text-xs font-semibold">Bersihkan Log</button>
                </form>
              </div>
            </div>
            <div class="divide-y divide-gray-100">
              <?php [$__pg_logs, $__cur_logs, $__totp_logs, $__tot_logs] = paginate_items($filteredLogs, 'p', 20); ?>
              <?php foreach ($__pg_logs as $log): ?>
                <?php
                  $act = strtolower((string) ($log['action'] ?? ''));
                  $actCls = strpos($act, 'delete') !== false ? 'bg-red-50 text-red-700'
                    : (strpos($act, 'create') !== false ? 'bg-emerald-50 text-emerald-700'
                    : (strpos($act, 'update') !== false ? 'bg-blue-50 text-blue-700'
                    : (strpos($act, 'login') !== false ? 'bg-amber-50 text-amber-700' : 'bg-gray-100 text-gray-700')));
                ?>
                <div class="px-6 py-3 flex justify-between items-center gap-4 text-sm">
                  <div>
                    <div class="font-semibold text-gray-900"><?= e_html($log['description'] ?? ($log['action'] ?? '-')) ?></div>
                    <div class="text-xs text-gray-500">Aktor: <?= e_html($log['actor_name'] ?? ($log['user_name'] ?? 'System')) ?> • <?= e_html($log['created_at'] ?? '') ?></div>
                  </div>
                  <span class="rounded-full px-2.5 py-0.5 text-[11px] font-semibold <?= $actCls ?>"><?= e_html($log['action'] ?? '-') ?></span>
                </div>
              <?php endforeach; ?>
              <?php if (empty($filteredLogs)): ?>
                <div class="p-6 text-center text-xs text-gray-400">Belum ada activity log.</div>
              <?php endif; ?>
            </div>
            <?= render_pagination($__cur_logs, $__totp_logs, $__tot_logs, '/panel.php?tab=logs&q=' . urlencode($logSearch), 'p') ?>
          </div>
                    <?php endif; ?>
                  </main>
                </div>
              </div>
            </body>
            </html>