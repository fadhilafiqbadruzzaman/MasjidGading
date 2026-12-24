<?php
require_once __DIR__ . '/config.php';

$user = current_user();
$token = current_token();
if ($user && $token && user_needs_profile_completion($user)) {
    header('Location: /complete_profile.php');
    exit;
}
$page = $_GET['page'] ?? 'home';
if ($page === 'transparency') {
    $page = 'finance';
}
$role = $user['role'] ?? 'jamaah';
$canAccessPanel = in_array($role, ['super_admin', 'marbot'], true);

$flashSuccess = $_SESSION['flash_success'] ?? null;
$flashError = $_SESSION['flash_error'] ?? null;
$zakatResult = $_SESSION['zakat_result'] ?? null;
unset($_SESSION['flash_success'], $_SESSION['flash_error'], $_SESSION['zakat_result']);

if ($page === 'payment_finish') {
    $orderId = trim($_GET['order_id'] ?? '');
    $kind = trim($_GET['kind'] ?? 'donation');
    if ($orderId !== '' && $token) {
        if ($kind === 'zakat') {
            api_request('POST', "/zakat/{$orderId}/sync-status", null, $token);
            $_SESSION['flash_invoice_url'] = '/invoice.php?type=zakat&order_id=' . urlencode($orderId);
            $_SESSION['flash_success'] = 'Pembayaran zakat selesai diproses. Status telah disinkronkan.';
            header('Location: /index.php?page=zakat&tab=mine');
            exit;
        } elseif ($kind === 'qurban') {
            api_request('POST', "/qurban/{$orderId}/sync-status", null, $token);
            $_SESSION['flash_invoice_url'] = '/invoice.php?type=qurban&order_id=' . urlencode($orderId);
            $_SESSION['flash_success'] = 'Pembayaran qurban selesai diproses. Status telah disinkronkan.';
            header('Location: /index.php?page=qurban&tab=mine');
            exit;
        } else {
            api_request('POST', "/donations/{$orderId}/sync-status", null, $token);
            $_SESSION['flash_invoice_url'] = '/invoice.php?type=donation&order_id=' . urlencode($orderId);
            $_SESSION['flash_success'] = 'Pembayaran donasi selesai diproses. Status telah disinkronkan.';
            header('Location: /index.php?page=profile');
            exit;
        }
    }
    $_SESSION['flash_success'] = 'Terima kasih! Pembayaran sedang diproses.';
    header('Location: /index.php?page=home');
    exit;
}

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $action = $_POST['action'] ?? '';

    if ($action === 'cancel_payment') {
        if (!$token) {
            header('Location: /login.php');
            exit;
        }
        $orderId = trim($_POST['order_id'] ?? '');
        $kind = trim($_POST['kind'] ?? 'donation');
        $redirect = trim($_POST['redirect'] ?? '/index.php?page=profile');
        if ($orderId !== '') {
            if ($kind === 'zakat') {
                $res = api_request('POST', "/zakat/{$orderId}/cancel", null, $token);
            } elseif ($kind === 'qurban') {
                $res = api_request('POST', "/qurban/{$orderId}/cancel", null, $token);
            } else {
                $res = api_request('POST', "/donations/{$orderId}/cancel", null, $token);
            }
            if (!empty($res['success'])) {
                $_SESSION['flash_success'] = 'Transaksi berhasil dibatalkan.';
            } else {
                $_SESSION['flash_error'] = $res['message'] ?? ($res['detail'] ?? 'Gagal membatalkan transaksi.');
            }
        }
        header("Location: {$redirect}");
        exit;
    }

    if ($action === 'sync_payment') {
        if (!$token) {
            header('Location: /login.php');
            exit;
        }
        $orderId = trim($_POST['order_id'] ?? '');
        $kind = trim($_POST['kind'] ?? 'donation');
        $redirect = trim($_POST['redirect'] ?? '/index.php?page=profile');
        if ($orderId !== '') {
            if ($kind === 'zakat') {
                $res = api_request('POST', "/zakat/{$orderId}/sync-status", null, $token);
            } elseif ($kind === 'qurban') {
                $res = api_request('POST', "/qurban/{$orderId}/sync-status", null, $token);
            } else {
                $res = api_request('POST', "/donations/{$orderId}/sync-status", null, $token);
            }
            $newSt = $res['data']['payment_status'] ?? 'pending';
            $_SESSION['flash_success'] = "Status transaksi {$orderId}: " . strtoupper($newSt);
        }
        header("Location: {$redirect}");
        exit;
    }

    if ($action === 'update_profile') {
        if (!$token) {
            header('Location: /login.php');
            exit;
        }
        $avatarUrl = trim($_POST['avatar_preset'] ?? '');
        if (!empty($_FILES['photo']['tmp_name'])) {
            $upRes = api_upload_file('/profile/avatar', 'photo', $_FILES['photo'], $token);
            if (empty($upRes['success'])) {
                $_SESSION['flash_error'] = $upRes['message'] ?? 'Gagal mengunggah foto profil.';
                header('Location: /index.php?page=profile');
                exit;
            }
            $avatarUrl = $upRes['data']['avatar'] ?? $avatarUrl;
        }

        $res = api_request('PUT', '/profile', [
            'name' => trim($_POST['name'] ?? ''),
            'phone' => trim($_POST['phone'] ?? ''),
            'address' => trim($_POST['address'] ?? ''),
            'avatar' => $avatarUrl !== '' ? $avatarUrl : null,
        ], $token);

        if (!empty($res['success']) && !empty($res['data'])) {
            $_SESSION['user'] = $res['data'];
            $_SESSION['flash_success'] = $res['message'] ?? 'Profil berhasil diperbarui.';
        } else {
            $_SESSION['flash_error'] = $res['message'] ?? 'Gagal memperbarui profil.';
        }
        header('Location: /index.php?page=profile');
        exit;
    }

    if ($action === 'register_event') {
        if (!$token) {
            header('Location: /login.php');
            exit;
        }
        $eventId = (int) ($_POST['event_id'] ?? 0);
        $res = api_request('POST', "/events/{$eventId}/register", [], $token);
        if (!empty($res['success'])) {
            $_SESSION['flash_success'] = $res['message'] ?? 'Berhasil mendaftar kegiatan.';
        } else {
            $_SESSION['flash_error'] = $res['message'] ?? 'Gagal mendaftar kegiatan.';
        }
        header('Location: /index.php?page=events');
        exit;
    }

    if ($action === 'donate_midtrans') {
        if (!$token) {
            header('Location: /login.php');
            exit;
        }
        $cid = (int) ($_POST['campaign_id'] ?? 0);
        $amt = (float) ($_POST['amount'] ?? 0);
        $notes = trim($_POST['notes'] ?? '');
        $res = api_request('POST', '/donations/initiate', [
            'campaign_id' => $cid,
            'amount' => $amt,
            'notes' => $notes,
        ], $token);
        if (!empty($res['success'])) {
            $d = $res['data'] ?? [];
            $invUrl = $d['invoice_url'] ?? '';
            $redir = $d['redirect_url'] ?? '';
            if (is_string($redir) && strpos($redir, 'http') === 0) {
                header('Location: ' . $redir);
                exit;
            }
            if (!empty($d['sandbox_direct']) || (is_string($invUrl) && strpos($invUrl, '/api/') === 0)) {
                $_SESSION['flash_success'] = $res['message'] ?? 'Donasi berhasil dicatat.';
                if (!empty($d['order_id'])) {
                    $_SESSION['flash_invoice_url'] = '/invoice.php?type=donation&order_id=' . urlencode($d['order_id']);
                } elseif ($invUrl) {
                    $_SESSION['flash_invoice_url'] = PUBLIC_STORAGE_URL . $invUrl;
                }
                header('Location: /index.php?page=donations');
                exit;
            }
            $_SESSION['flash_success'] = $res['message'] ?? 'Donasi berhasil diproses.';
            header('Location: /index.php?page=donations');
            exit;
        }
        $_SESSION['flash_error'] = $res['message'] ?? 'Gagal membuat permintaan donasi.';
        header('Location: /index.php?page=donations');
        exit;
    }

    if ($action === 'calc_zakat') {
        $wealth = (float) ($_POST['total_wealth'] ?? 0);
        $debt = (float) ($_POST['debt'] ?? 0);
        $goldPrice = (float) ($_POST['gold_price_per_gram'] ?? 1500000);
        if ($goldPrice <= 0) $goldPrice = 1500000;
        $maalType = trim($_POST['maal_type'] ?? 'harta');
        $haulFulfilled = !empty($_POST['haul_fulfilled']);
        $_SESSION['zakat_input'] = [
            'total_wealth' => $wealth,
            'debt' => $debt,
            'gold_price_per_gram' => $goldPrice,
            'maal_type' => $maalType,
            'haul_fulfilled' => $haulFulfilled,
        ];
        $res = api_request('POST', '/zakat/calculate-maal', [
            'total_wealth' => $wealth,
            'debt' => $debt,
            'gold_price_per_gram' => $goldPrice,
            'maal_type' => $maalType,
            'haul_fulfilled' => $haulFulfilled,
        ]);
        if (!empty($res['success']) && !empty($res['data'])) {
            $_SESSION['zakat_result'] = $res['data'];
        } else {
            $_SESSION['flash_error'] = $res['message'] ?? 'Gagal menghitung zakat.';
        }
        header('Location: /index.php?page=zakat&tab=calc');
        exit;
    }

    if ($action === 'pay_zakat') {
        if (!$token) {
            header('Location: /login.php');
            exit;
        }
        $res = api_request('POST', '/zakat/initiate', [
            'zakat_period_id' => !empty($_POST['zakat_period_id']) ? (int) $_POST['zakat_period_id'] : null,
            'type' => $_POST['type'] ?? 'fitrah',
            'fitrah_type' => $_POST['fitrah_type'] ?? 'cash',
            'number_of_souls' => max(1, (int) ($_POST['number_of_souls'] ?? 1)),
            'maal_category' => $_POST['maal_category'] ?? 'tabungan_kas',
            'wealth_amount' => (float) ($_POST['wealth_amount'] ?? 0),
            'nisab_amount' => (float) ($_POST['nisab_amount'] ?? 0),
            'total_amount' => (float) ($_POST['total_amount'] ?? 0),
            'total_rice_kg' => (float) ($_POST['total_rice_kg'] ?? 0),
            'payment_method' => $_POST['payment_method'] ?? 'midtrans',
            'notes' => trim($_POST['notes'] ?? ''),
        ], $token);
        if (!empty($res['success'])) {
            $d = $res['data'] ?? [];
            if (!empty($d['redirect_url']) && strpos($d['redirect_url'], 'http') === 0) {
                header('Location: ' . $d['redirect_url']);
                exit;
            }
            if (!empty($d['order_id'])) {
                $_SESSION['flash_invoice_url'] = '/invoice.php?type=zakat&order_id=' . urlencode($d['order_id']);
            } elseif (!empty($d['invoice_url'])) {
                $_SESSION['flash_invoice_url'] = PUBLIC_STORAGE_URL . $d['invoice_url'];
            }
            $_SESSION['flash_success'] = $res['message'] ?? 'Transaksi zakat berhasil dibuat.';
        } else {
            $_SESSION['flash_error'] = $res['message'] ?? 'Gagal memproses pembayaran zakat.';
        }
        header('Location: /index.php?page=zakat&tab=mine');
        exit;
    }

    if ($action === 'register_qurban') {
        if (!$token) {
            header('Location: /login.php');
            exit;
        }
        $res = api_request('POST', '/qurban/register', [
            'qurban_package_id' => (int) ($_POST['qurban_package_id'] ?? 0),
            'participant_name' => trim($_POST['participant_name'] ?? ($user['name'] ?? '')),
            'phone' => trim($_POST['phone'] ?? ($user['phone'] ?? '081234567890')),
            'address' => trim($_POST['address'] ?? ($user['address'] ?? 'Bukit Gading Cisoka')),
            'shares_count' => max(1, (int) ($_POST['shares_count'] ?? 1)),
            'payment_method' => $_POST['payment_method'] ?? 'midtrans',
            'notes' => trim($_POST['notes'] ?? ''),
        ], $token);
        if (!empty($res['success'])) {
            $d = $res['data'] ?? [];
            if (!empty($d['redirect_url']) && strpos($d['redirect_url'], 'http') === 0) {
                header('Location: ' . $d['redirect_url']);
                exit;
            }
            if (!empty($d['order_id'])) {
                $_SESSION['flash_invoice_url'] = '/invoice.php?type=qurban&order_id=' . urlencode($d['order_id']);
            } elseif (!empty($d['invoice_url'])) {
                $_SESSION['flash_invoice_url'] = PUBLIC_STORAGE_URL . $d['invoice_url'];
            }
            $_SESSION['flash_success'] = $res['message'] ?? 'Pendaftaran qurban berhasil dibuat.';
        } else {
            $_SESSION['flash_error'] = $res['message'] ?? 'Gagal mendaftar qurban.';
        }
        header('Location: /index.php?page=qurban&tab=mine');
        exit;
    }

    if ($action === 'apply_social') {
        if (!$token) {
            header('Location: /login.php');
            exit;
        }
        $programId = (int) ($_POST['program_id'] ?? 0);
        $res = api_request('POST', "/social-programs/{$programId}/apply", [
            'applicant_name' => trim($_POST['applicant_name'] ?? ($user['name'] ?? '')),
            'phone' => trim($_POST['phone'] ?? ($user['phone'] ?? '')),
            'address' => trim($_POST['address'] ?? ($user['address'] ?? '')),
            'reason' => trim($_POST['reason'] ?? ''),
            'requested_amount' => (float) ($_POST['requested_amount'] ?? 0),
        ], $token);
        if (!empty($res['success'])) {
            $_SESSION['flash_success'] = $res['message'] ?? 'Permohonan bantuan sosial berhasil dikirim.';
        } else {
            $_SESSION['flash_error'] = $res['message'] ?? 'Gagal mengirim permohonan.';
        }
        header('Location: /index.php?page=bansos');
        exit;
    }

    if ($action === 'create_facility_report') {
        if (!$token) {
            header('Location: /login.php');
            exit;
        }
        $photoErr = php_upload_error_message($_FILES['before_photo'] ?? null, 'Foto kondisi awal (Before)');
        if ($photoErr !== null) {
            $_SESSION['flash_error'] = $photoErr;
            header('Location: /index.php?page=reports');
            exit;
        }
        $res = api_request('POST', '/marbot/facility-reports', [
            'title' => trim($_POST['title'] ?? ''),
            'location' => trim($_POST['location'] ?? ''),
            'condition' => $_POST['condition'] ?? 'needs_repair',
            'description' => trim($_POST['description'] ?? ''),
        ], $token);
        if (!empty($res['success'])) {
            $repId = (int) ($res['data']['id'] ?? 0);
            if ($repId > 0 && !empty($_FILES['before_photo']['tmp_name'])) {
                $upRes = api_upload_multipart("/facility-reports/{$repId}/photo", ['kind' => 'before'], ['file' => $_FILES['before_photo']], $token);
                if (empty($upRes['success'])) {
                    $_SESSION['flash_error'] = 'Laporan terkirim, namun foto Before gagal diunggah: ' . ($upRes['message'] ?? 'Format/ukuran tidak didukung.');
                    header('Location: /index.php?page=reports');
                    exit;
                }
            }
            $_SESSION['flash_success'] = $res['message'] ?? 'Laporan kerusakan fasilitas berhasil dikirim.';
        } else {
            $_SESSION['flash_error'] = $res['message'] ?? 'Gagal mengirim laporan fasilitas.';
        }
        header('Location: /index.php?page=reports');
        exit;
    }
}

$announcementsRes = api_request('GET', '/announcements?per_page=30');
$eventsRes = api_request('GET', '/events?per_page=30');
$campaignsRes = api_request('GET', '/donation-campaigns?per_page=30');
$finTypeRaw = $_GET['type'] ?? 'all';
$finType = in_array($finTypeRaw, ['all', 'income', 'expense'], true) ? $finTypeRaw : 'all';
$finDateFrom = trim($_GET['date_from'] ?? '');
$finDateTo = trim($_GET['date_to'] ?? '');
$finSearch = trim($_GET['q'] ?? '');
$finQueryParams = [];
if ($page === 'finance') {
    if ($finType !== 'all') $finQueryParams['type'] = $finType;
    if ($finDateFrom !== '') $finQueryParams['date_from'] = $finDateFrom;
    if ($finDateTo !== '') $finQueryParams['date_to'] = $finDateTo;
    if ($finSearch !== '') $finQueryParams['q'] = $finSearch;
}
$financeEndpoint = '/finance/live' . (!empty($finQueryParams) ? ('?' . http_build_query($finQueryParams)) : '');
$financeRes = api_request('GET', $financeEndpoint);
$socialProgramsRes = api_request('GET', '/social-programs');
$qurbanPackagesRes = api_request('GET', '/qurban/packages');
$qurbanAnimalsRes = api_request('GET', '/qurban/animals');
$qurbanDistRes = api_request('GET', '/qurban/distributions');
$zakatPeriodsRes = api_request('GET', '/zakat/periods');
$zakatDistRes = api_request('GET', '/zakat/distributions');

$qurbanPackages = $qurbanPackagesRes['data']['data'] ?? ($qurbanPackagesRes['data'] ?? []);
if (!is_array($qurbanPackages)) $qurbanPackages = [];

$qurbanAnimals = $qurbanAnimalsRes['data']['data'] ?? ($qurbanAnimalsRes['data'] ?? []);
if (!is_array($qurbanAnimals)) $qurbanAnimals = [];

$qurbanDists = $qurbanDistRes['data']['data'] ?? ($qurbanDistRes['data'] ?? []);
if (!is_array($qurbanDists)) $qurbanDists = [];

$zakatPeriods = $zakatPeriodsRes['data']['data'] ?? ($zakatPeriodsRes['data'] ?? []);
if (!is_array($zakatPeriods)) $zakatPeriods = [];

$zakatDists = $zakatDistRes['data'] ?? [];
if (!is_array($zakatDists)) $zakatDists = [];

$zakatInput = $_SESSION['zakat_input'] ?? [];

$myQurban = [];
$myZakat = [];
$mySocialApps = [];
if ($token && ($page === 'qurban' || $page === 'profile')) {
    $mqRes = api_request('GET', '/qurban/participants', null, $token);
    $mqData = $mqRes['data'] ?? [];
    if (is_array($mqData) && isset($mqData['data']) && is_array($mqData['data'])) {
        $mqData = $mqData['data'];
    }
    $myQurban = is_array($mqData) ? $mqData : [];
}
if ($token && ($page === 'zakat' || $page === 'profile')) {
    $mzRes = api_request('GET', '/zakat/transactions', null, $token);
    $myZakat = $mzRes['data'] ?? [];
    if (!is_array($myZakat)) $myZakat = [];
}
$myRegisteredEventIds = [];
if ($token && $page === 'events') {
    $meRes = api_request('GET', '/my-events', null, $token);
    foreach (($meRes['data'] ?? []) as $me) {
        $eid = (int) ($me['event_id'] ?? ($me['id'] ?? 0));
        if ($eid > 0) $myRegisteredEventIds[] = $eid;
    }
}
if ($token && ($page === 'bansos' || $page === 'services' || $page === 'profile')) {
    $msRes = api_request('GET', '/my-social-applications', null, $token);
    $mySocialApps = $msRes['data'] ?? [];
    if (!is_array($mySocialApps)) $mySocialApps = [];
}

$announcements = $announcementsRes['data']['data'] ?? ($announcementsRes['data'] ?? []);
if (!is_array($announcements)) $announcements = [];

$events = $eventsRes['data']['data'] ?? ($eventsRes['data'] ?? []);
if (!is_array($events)) $events = [];

$campaigns = $campaignsRes['data']['data'] ?? ($campaignsRes['data'] ?? []);
if (!is_array($campaigns)) $campaigns = [];

$finance = $financeRes['data'] ?? [];
$financeTransactions = $finance['transactions'] ?? [];
if (!is_array($financeTransactions)) $financeTransactions = [];

$socialPrograms = $socialProgramsRes['data']['data'] ?? ($socialProgramsRes['data'] ?? []);
if (!is_array($socialPrograms)) $socialPrograms = [];

$myEvents = [];
$myDonations = [];
$myReports = [];
if ($token && ($page === 'profile' || $page === 'reports')) {
    $mrRes = api_request('GET', '/my-facility-reports', null, $token);
    $myReports = $mrRes['data'] ?? [];
    if (!is_array($myReports)) $myReports = [];
}
if ($token && $page === 'profile') {
    $meRes = api_request('GET', '/my-events', null, $token);
    $myEvents = $meRes['data'] ?? [];
    if (!is_array($myEvents)) $myEvents = [];

    $mdRes = api_request('GET', '/donations/my-donations', null, $token);
    $myDonations = $mdRes['data']['data'] ?? ($mdRes['data'] ?? []);
    if (!is_array($myDonations)) $myDonations = [];
}

$navItems = [
    'home' => 'Beranda',
    'announcements' => 'Warta',
    'events' => 'Kegiatan',
    'donations' => 'Donasi',
    'finance' => 'Keuangan',
    'zakat' => 'Zakat',
    'qurban' => 'Qurban',
    'bansos' => 'Bansos',
    'reports' => 'Lapor Kerusakan',
];
if ($user) {
    $navItems['profile'] = 'Profil';
}

$downloadArrowSvg = '<svg class="w-4 h-4 shrink-0" fill="none" stroke="currentColor" stroke-width="2.2" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M4 16v2a2 2 0 002 2h12a2 2 0 002-2v-2M7 10l5 5m0 0l5-5m-5 5V3"/></svg>';
?>
<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Masjid BGC — Website &amp; Portal Digital Masjid</title>
  <link rel="icon" type="image/png" href="/logo.png" />
  <link rel="preconnect" href="https://fonts.googleapis.com" />
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin />
  <link href="https://fonts.googleapis.com/css2?family=Playfair+Display:wght@700&family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap" rel="stylesheet" />
  <script src="https://cdn.tailwindcss.com"></script>
  <script src="https://cdn.jsdelivr.net/npm/chart.js@4.4.1/dist/chart.umd.min.js"></script>
  <script src="https://cdn.jsdelivr.net/npm/lenis@1.1.18/dist/lenis.min.js" defer></script>
  <style>
    @view-transition { navigation: auto; }
    html.lenis, html.lenis body { height: auto; }
    .lenis.lenis-smooth { scroll-behavior: auto !important; }
    .lenis.lenis-stopped { overflow: hidden; }
    .font-prayer-serif { font-family: 'Playfair Display', Georgia, Cambria, serif; }
    @keyframes fadeSlideUp { from { opacity: 0; transform: translateY(12px) scale(0.985); } to { opacity: 1; transform: translateY(0) scale(1); } }
    @keyframes digitRollIn { from { opacity: 0; transform: translateY(65%); } to { opacity: 1; transform: translateY(0); } }
    @keyframes modalSpringIn { 0% { opacity: 0; transform: translateY(18px) scale(0.95); } 70% { opacity: 1; transform: translateY(-2px) scale(1.01); } 100% { opacity: 1; transform: translateY(0) scale(1); } }
    @keyframes modalExitOut { from { opacity: 1; transform: translateY(0) scale(1); } to { opacity: 0; transform: translateY(14px) scale(0.96); } }
    .fade-up { animation: fadeSlideUp 0.48s cubic-bezier(0.22, 1, 0.36, 1) both; }
    .digit-roll { display: inline-block; animation: digitRollIn 0.28s cubic-bezier(0.22, 1.25, 0.36, 1) both; }
    .prayer-modal-enter { animation: modalSpringIn 0.36s cubic-bezier(0.22, 1.2, 0.36, 1) both; }
    .prayer-modal-exit { animation: modalExitOut 0.2s ease-in both; }
    /* Efek taktil tekan tombol & refresh */
    button:not(:disabled), [role="button"], a.rounded-xl, a.rounded-lg {
      transition: transform 130ms cubic-bezier(0.22, 1.35, 0.36, 1), filter 120ms ease, box-shadow 130ms ease;
    }
    button:not(:disabled):active, [role="button"]:active, a.rounded-xl:active, a.rounded-lg:active {
      transform: scale(0.945) translateY(1px) !important;
      filter: brightness(0.93);
    }
    @keyframes spinRefresh { to { transform: rotate(360deg); } }
    .spin-refresh { animation: spinRefresh 0.65s linear infinite; }
    @media (prefers-reduced-motion: reduce) {
      *, *::before, *::after {
        animation-duration: 0.01ms !important;
        animation-iteration-count: 1 !important;
        transition-duration: 0.01ms !important;
        scroll-behavior: auto !important;
      }
    }
  </style>
  <script>
    tailwind.config = {
      theme: {
        extend: {
          fontFamily: {
            sans: ['"Plus Jakarta Sans"', 'ui-sans-serif', 'system-ui', 'sans-serif'],
          },
        },
      },
    };
  </script>
</head>
<body class="bg-white text-slate-800 font-sans antialiased">
  <!-- Navbar -->
  <header class="sticky top-0 z-30 bg-white/95 backdrop-blur border-b border-slate-100">
    <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 h-16 flex items-center justify-between gap-4">
      <a href="/index.php" class="flex items-center gap-2.5 shrink-0">
        <img src="/logo.png" alt="Logo Masjid BGC" class="w-9 h-9 rounded-xl object-contain bg-emerald-50 p-0.5 ring-1 ring-emerald-100" />
        <div class="leading-tight">
          <span class="font-extrabold text-slate-900 text-base tracking-tight">Masjid</span><span class="font-extrabold text-emerald-700 text-base tracking-tight">BGC</span>
          <div class="text-[10px] text-slate-400 font-medium hidden sm:block">Bukit Gading Cisoka</div>
        </div>
      </a>

      <nav class="hidden lg:flex items-center gap-1">
        <?php foreach ($navItems as $key => $label): ?>
          <?php $active = ($page === $key); ?>
          <a href="/index.php?page=<?= e_html($key) ?>"
             class="px-3 py-2 rounded-lg text-sm font-semibold transition <?= $active ? 'text-emerald-700 bg-emerald-50' : 'text-slate-600 hover:text-emerald-700 hover:bg-slate-50' ?>">
            <?= e_html($label) ?>
          </a>
        <?php endforeach; ?>
        <?php if ($role === 'marbot'): ?>
          <a href="/panel.php?tab=tasks"
             class="ml-1 px-3 py-2 rounded-lg text-sm font-bold text-emerald-700 bg-emerald-50 hover:bg-emerald-100 transition">
            Tugas Marbot
          </a>
        <?php endif; ?>
        <?php if ($canAccessPanel): ?>
          <a href="/panel.php"
             class="ml-1 px-3 py-2 rounded-lg text-sm font-bold text-amber-700 bg-amber-50 hover:bg-amber-100 transition">
            Panel Kelola
          </a>
        <?php endif; ?>
      </nav>

      <div class="flex items-center gap-2">
        <button type="button" id="webTactileRefreshBtn"
                onclick="(function(btn){const ic=btn.querySelector('svg');const lb=btn.querySelector('span');if(ic)ic.classList.add('spin-refresh');if(lb)lb.textContent='Sinkron...';btn.classList.add('bg-emerald-50','border-emerald-300','text-emerald-800');setTimeout(()=>window.location.reload(),280);})(this)"
                title="Segarkan Data"
                class="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 hover:border-emerald-200 hover:bg-emerald-50/60 px-2.5 py-2 text-xs font-semibold text-slate-700">
          <svg class="w-3.5 h-3.5 text-emerald-700" fill="none" stroke="currentColor" stroke-width="2.2" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M4 4v5h.582m15.356 2A8.001 8.001 0 004.582 9m0 0H9m11 11v-5h-.581m0 0a8.003 8.003 0 01-15.357-2m15.357 2H15"/></svg>
          <span class="hidden md:inline">Segarkan</span>
        </button>
        <a href="/MasjidBGC.apk" download
           class="hidden sm:inline-flex items-center gap-1.5 rounded-xl border border-emerald-200 bg-emerald-50 hover:bg-emerald-100 px-3.5 py-2 text-xs font-bold text-emerald-700 transition">
          <?= $downloadArrowSvg ?>
          <span>Download APK</span>
        </a>

        <?php if ($user): ?>
          <a href="/index.php?page=profile" class="flex items-center gap-2 rounded-xl border border-slate-200 px-2.5 py-1.5 hover:bg-slate-50 transition">
            <?php if (!empty($user['avatar'])): ?>
              <img src="<?= e_html($user['avatar']) ?>" alt="Avatar" class="w-6 h-6 rounded-full object-cover" />
            <?php else: ?>
              <div class="w-6 h-6 rounded-full bg-emerald-700 text-white flex items-center justify-center text-[11px] font-bold">
                <?= e_html(strtoupper(substr($user['name'] ?? 'U', 0, 1))) ?>
              </div>
            <?php endif; ?>
            <span class="text-xs font-semibold text-slate-800 hidden sm:inline max-w-[110px] truncate"><?= e_html(explode(' ', $user['name'] ?? 'Jamaah')[0]) ?></span>
          </a>
          <a href="/logout.php"
             class="rounded-xl bg-slate-100 hover:bg-slate-200 px-3 py-2 text-xs font-semibold text-slate-700 transition">
            Keluar
          </a>
        <?php else: ?>
          <a href="/login.php"
             class="rounded-xl border border-slate-200 hover:bg-slate-50 px-4 py-2 text-xs sm:text-sm font-semibold text-slate-700 transition">
            Masuk
          </a>
          <a href="/register.php"
             class="rounded-xl bg-emerald-600 hover:bg-emerald-700 px-4 py-2 text-xs sm:text-sm font-semibold text-white shadow-sm shadow-emerald-600/20 transition">
            Daftar Gratis
          </a>
        <?php endif; ?>
      </div>
    </div>

    <!-- Mobile Nav -->
    <div class="lg:hidden border-t border-slate-100 px-3 py-2 flex gap-1.5 overflow-x-auto bg-white">
      <?php foreach ($navItems as $key => $label): ?>
        <?php $active = ($page === $key); ?>
        <a href="/index.php?page=<?= e_html($key) ?>"
           class="shrink-0 px-3 py-1.5 rounded-lg text-xs font-semibold <?= $active ? 'bg-emerald-600 text-white' : 'bg-slate-100 text-slate-600' ?>">
          <?= e_html($label) ?>
        </a>
      <?php endforeach; ?>
      <?php if ($role === 'marbot'): ?>
        <a href="/panel.php?tab=tasks" class="shrink-0 px-3 py-1.5 rounded-lg text-xs font-bold bg-emerald-50 text-emerald-700">
          Tugas Marbot
        </a>
      <?php endif; ?>
      <?php if ($canAccessPanel): ?>
        <a href="/panel.php" class="shrink-0 px-3 py-1.5 rounded-lg text-xs font-bold bg-amber-100 text-amber-800">
          Panel Kelola
        </a>
      <?php endif; ?>
    </div>
  </header>

  <?php
    $flashInvoiceUrl = $_SESSION['flash_invoice_url'] ?? null;
    $flashPaymentUrl = $_SESSION['flash_payment_url'] ?? null;
    unset($_SESSION['flash_invoice_url'], $_SESSION['flash_payment_url']);
  ?>
  <?php if ($flashSuccess || $flashError): ?>
    <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 pt-4">
      <?php if ($flashSuccess): ?>
        <div class="rounded-xl bg-emerald-50 border border-emerald-200 px-4 py-3 text-sm text-emerald-800 flex flex-wrap items-center justify-between gap-2">
          <span><?= e_html($flashSuccess) ?></span>
          <div class="flex flex-wrap items-center gap-2">
            <?php if ($flashPaymentUrl): ?>
              <a href="<?= e_html($flashPaymentUrl) ?>" target="_blank"
                 class="inline-flex items-center gap-1 rounded-lg bg-emerald-600 text-white px-3 py-1.5 text-xs font-bold hover:bg-emerald-700">
                Lanjut Bayar (Midtrans Sandbox)
              </a>
            <?php endif; ?>
            <?php if ($flashInvoiceUrl): ?>
              <a href="<?= e_html($flashInvoiceUrl) ?>" target="_blank"
                 class="inline-flex items-center gap-1 rounded-lg bg-slate-900 text-white px-3 py-1.5 text-xs font-bold hover:bg-slate-800">
                Download Invoice (PDF)
              </a>
            <?php endif; ?>
          </div>
        </div>
      <?php endif; ?>
      <?php if ($flashError): ?>
        <div class="rounded-xl bg-red-50 border border-red-200 px-4 py-3 text-sm text-red-700">
          <?= e_html($flashError) ?>
        </div>
      <?php endif; ?>
    </div>
  <?php endif; ?>

  <?php if ($page === 'home'): ?>
    <!-- Hero Section -->
    <section class="relative overflow-hidden bg-gradient-to-b from-emerald-50/70 via-white to-white pt-10 pb-14 sm:pt-14 sm:pb-20 border-b border-slate-100">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 grid grid-cols-1 lg:grid-cols-12 gap-10 items-center">
        <div class="lg:col-span-7 space-y-6">
          <div class="inline-flex items-center gap-2 rounded-full bg-emerald-100/80 border border-emerald-200 px-3.5 py-1.5 text-xs font-bold text-emerald-800">
            <img src="/logo.png" alt="" class="w-4 h-4 rounded-full object-contain" />
            <span>Platform Digital Masjid BGC • Cisoka</span>
          </div>

          <h1 class="text-3xl sm:text-5xl font-extrabold text-slate-900 tracking-tight leading-[1.15]">
            Dekatkan Masjid,<br />
            <span class="text-emerald-600">Eratkan Jamaah</span>
          </h1>

          <p class="text-base sm:text-lg text-slate-600 max-w-xl leading-relaxed">
            Bantu pengurus memakmurkan Masjid Bukit Gading Cisoka dengan lebih amanah — dari kemudahan infaq digital, jadwal kajian, layanan sosial &amp; zakat, hingga transparansi kas terbuka bagi seluruh jamaah.
          </p>

          <div class="flex flex-wrap items-center gap-3 pt-1">
            <a href="/MasjidBGC.apk" download
               class="inline-flex items-center gap-2 rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white font-bold text-sm px-6 py-3.5 shadow-lg shadow-emerald-600/25 transition">
              <?= $downloadArrowSvg ?>
              <span>Download Aplikasi Android (APK)</span>
            </a>
            <?php if ($canAccessPanel): ?>
              <a href="/panel.php"
                 class="inline-flex items-center gap-2 rounded-xl bg-amber-500 hover:bg-amber-600 text-white font-bold text-sm px-6 py-3.5 shadow-sm transition">
                Buka Panel Kelola →
              </a>
            <?php elseif (!$user): ?>
              <a href="/register.php"
                 class="inline-flex items-center gap-2 rounded-xl bg-white hover:bg-slate-50 text-slate-800 font-bold text-sm px-6 py-3.5 border border-slate-200 shadow-sm transition">
                Daftar Akun Jamaah →
              </a>
            <?php else: ?>
              <a href="/index.php?page=services"
                 class="inline-flex items-center gap-2 rounded-xl bg-white hover:bg-slate-50 text-slate-800 font-bold text-sm px-6 py-3.5 border border-slate-200 shadow-sm transition">
                Layanan Jamaah →
              </a>
            <?php endif; ?>
          </div>

          <div class="flex flex-wrap items-center gap-6 pt-2 text-xs font-semibold text-slate-500">
            <span class="flex items-center gap-1.5"><span class="text-emerald-600">✓</span> Transparansi Kas Real-Time</span>
            <span class="flex items-center gap-1.5"><span class="text-emerald-600">✓</span> Sinkron Web &amp; Aplikasi Android</span>
            <span class="flex items-center gap-1.5"><span class="text-emerald-600">✓</span> Login Mudah dengan Google</span>
          </div>
        </div>

        <div class="lg:col-span-5">
          <div class="bg-white rounded-3xl p-6 shadow-xl shadow-slate-200/70 ring-1 ring-slate-200/80 space-y-5">
            <div class="flex items-center justify-between border-b border-slate-100 pb-4">
              <div class="flex items-center gap-3">
                <img src="/logo.png" alt="Logo Masjid BGC" class="w-12 h-12 rounded-2xl object-contain bg-emerald-50 p-1 ring-1 ring-emerald-100" />
                <div>
                  <div class="font-bold text-slate-900">Masjid Bukit Gading Cisoka</div>
                  <div class="text-xs text-slate-500">Tangerang, Banten</div>
                </div>
              </div>
              <span class="rounded-full bg-emerald-50 px-2.5 py-1 text-[11px] font-bold text-emerald-700">Live</span>
            </div>

            <div class="rounded-2xl bg-gradient-to-br from-emerald-800 to-emerald-600 p-4 text-white">
              <div class="text-xs text-emerald-100 font-medium">Saldo Kas Masjid Terkini</div>
              <div class="text-2xl font-extrabold mt-1">
                <?= format_rupiah($finance['ending_balance'] ?? ($finance['saldo_akhir'] ?? 0)) ?>
              </div>
              <div class="mt-3 grid grid-cols-3 gap-2 pt-3 border-t border-white/15 text-center">
                <div>
                  <div class="text-lg font-bold"><?= count($campaigns) ?></div>
                  <div class="text-[11px] text-emerald-100">Donasi</div>
                </div>
                <div>
                  <div class="text-lg font-bold"><?= count($events) ?></div>
                  <div class="text-[11px] text-emerald-100">Kegiatan</div>
                </div>
                <div>
                  <div class="text-lg font-bold"><?= count($announcements) ?></div>
                  <div class="text-[11px] text-emerald-100">Warta</div>
                </div>
              </div>
            </div>

            <div>
              <!-- Kartu Salat Berikutnya + Countdown Rolling Numbers + Masjid Line-Art -->
              <div id="nextPrayerCard"
                   onclick="window.openPrayerScheduleModal && window.openPrayerScheduleModal()"
                   role="button"
                   tabindex="0"
                   onkeydown="if(event.key==='Enter'||event.key===' '){event.preventDefault();window.openPrayerScheduleModal&&window.openPrayerScheduleModal();}"
                   class="relative overflow-hidden rounded-[22px] bg-gradient-to-br from-[#155D34] to-[#114B29] p-4 sm:p-5 text-white shadow-md ring-1 ring-white/15 cursor-pointer select-none transition-transform duration-200 active:scale-[0.985]">
                <!-- Ilustrasi SVG Line-Art Masjid di sisi kanan -->
                <svg aria-hidden="true" viewBox="0 0 220 155" fill="none" class="pointer-events-none absolute -right-2 bottom-0 h-[148px] w-[210px] text-white">
                  <!-- Halo geometris -->
                  <circle cx="128" cy="68" r="60" stroke="currentColor" stroke-opacity="0.11" stroke-width="0.9"/>
                  <circle cx="128" cy="68" r="50" stroke="currentColor" stroke-opacity="0.11" stroke-width="0.9"/>
                  <g stroke="currentColor" stroke-opacity="0.10" stroke-width="0.8">
                    <line x1="128" y1="8" x2="128" y2="128"/>
                    <line x1="68" y1="68" x2="188" y2="68"/>
                    <line x1="86" y1="26" x2="170" y2="110"/>
                    <line x1="170" y1="26" x2="86" y2="110"/>
                  </g>
                  <!-- Bintang kecil -->
                  <path d="M77 41h7M80.5 37.5v7M173 34h6M176 31v6" stroke="currentColor" stroke-opacity="0.18" stroke-width="1"/>
                  <!-- Kubah utama + rusuk + bulan sabit -->
                  <path d="M128 24v-8" stroke="currentColor" stroke-opacity="0.28" stroke-width="1.2"/>
                  <path d="M130.5 11.5a3.5 3.5 0 1 0 0 5.5 2.8 2.8 0 1 1 0-5.5z" stroke="currentColor" stroke-opacity="0.28" stroke-width="1.1"/>
                  <path d="M93 74C89 56 115 32 128 24c13 8 39 32 35 50H93z" stroke="currentColor" stroke-opacity="0.28" stroke-width="1.25"/>
                  <path d="M104 74c-2-15 15-35 24-46 9 11 26 31 24 46" stroke="currentColor" stroke-opacity="0.14" stroke-width="0.95"/>
                  <path d="M116 74c-1-13 6-30 12-46 6 16 13 33 12 46" stroke="currentColor" stroke-opacity="0.14" stroke-width="0.95"/>
                  <rect x="96" y="74" width="64" height="7" stroke="currentColor" stroke-opacity="0.26" stroke-width="1.15"/>
                  <!-- Badan utama & mihrab -->
                  <rect x="74" y="81" width="108" height="58" stroke="currentColor" stroke-opacity="0.26" stroke-width="1.2"/>
                  <rect x="104" y="78" width="48" height="61" stroke="currentColor" stroke-opacity="0.26" stroke-width="1.2"/>
                  <path d="M115 139v-32c0-9 13-16 13-16s13 7 13 16v32" stroke="currentColor" stroke-opacity="0.28" stroke-width="1.2"/>
                  <line x1="128" y1="92" x2="128" y2="139" stroke="currentColor" stroke-opacity="0.14" stroke-width="0.9"/>
                  <!-- Jendela lengkung kiri & kanan -->
                  <path d="M82 114v-12a4 4 0 0 1 8 0v12h-8zm12 0v-12a4 4 0 0 1 8 0v12h-8zm60 0v-12a4 4 0 0 1 8 0v12h-8zm12 0v-12a4 4 0 0 1 8 0v12h-8z" stroke="currentColor" stroke-opacity="0.24" stroke-width="1.05"/>
                  <!-- Menara kembar -->
                  <rect x="58" y="52" width="12" height="87" stroke="currentColor" stroke-opacity="0.26" stroke-width="1.15"/>
                  <rect x="55.5" y="64" width="17" height="4" stroke="currentColor" stroke-opacity="0.26" stroke-width="1.05"/>
                  <path d="M58 52c0-9 6-15 6-15s6 6 6 15M64 37v-7" stroke="currentColor" stroke-opacity="0.26" stroke-width="1.15"/>
                  <rect x="186" y="52" width="12" height="87" stroke="currentColor" stroke-opacity="0.26" stroke-width="1.15"/>
                  <rect x="183.5" y="64" width="17" height="4" stroke="currentColor" stroke-opacity="0.26" stroke-width="1.05"/>
                  <path d="M186 52c0-9 6-15 6-15s6 6 6 15M192 37v-7" stroke="currentColor" stroke-opacity="0.26" stroke-width="1.15"/>
                  <!-- Garis pelataran -->
                  <line x1="12" y1="139" x2="214" y2="139" stroke="currentColor" stroke-opacity="0.26" stroke-width="1.15"/>
                  <line x1="28" y1="143" x2="204" y2="143" stroke="currentColor" stroke-opacity="0.13" stroke-width="0.9"/>
                </svg>

                <div class="relative z-10 space-y-2.5">
                  <div class="flex items-center gap-1.5 text-xs font-medium text-white/90">
                    <svg class="w-3.5 h-3.5" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"><circle cx="12" cy="12" r="9"/><path stroke-linecap="round" stroke-linejoin="round" d="M12 7v5l3 2"/></svg>
                    <span>Salat berikutnya</span>
                  </div>

                  <div class="flex items-baseline gap-2.5">
                    <span id="npName" class="font-prayer-serif text-3xl font-bold tracking-tight text-white leading-none">Subuh</span>
                    <span id="npTime" class="text-sm font-semibold text-white/95">04:24 WIB</span>
                  </div>

                  <div class="w-3/5 h-px bg-white/20"></div>

                  <div class="flex items-center justify-between gap-2 pt-0.5">
                    <div class="flex items-center gap-1.5">
                      <span id="npHH" class="inline-flex items-center justify-center w-10 h-9 rounded-[9px] bg-white/10 border border-white/30 text-sm font-bold tracking-wider overflow-hidden">00</span>
                      <span class="font-bold text-sm text-white/90">:</span>
                      <span id="npMM" class="inline-flex items-center justify-center w-10 h-9 rounded-[9px] bg-white/10 border border-white/30 text-sm font-bold tracking-wider overflow-hidden">00</span>
                      <span class="font-bold text-sm text-white/90">:</span>
                      <span id="npSS" class="inline-flex items-center justify-center w-10 h-9 rounded-[9px] bg-white/10 border border-white/30 text-sm font-bold tracking-wider overflow-hidden">00</span>
                    </div>

                    <span class="inline-flex items-center gap-1 text-xs sm:text-[13px] font-semibold text-white">
                      <span class="border-b border-white pb-0.5">Jadwal salat</span>
                      <span aria-hidden="true">→</span>
                    </span>
                  </div>
                </div>
              </div>
              <div class="mt-3 bg-white rounded-2xl border border-slate-200 p-5 fade-up">
                <div class="flex items-center justify-between mb-3">
                  <h3 class="font-bold text-slate-900 text-sm">Grafik Kas Masjid (Real-Time)</h3>
                  <a href="/index.php?page=finance" class="text-xs font-bold text-emerald-700 hover:underline">Detail Keuangan →</a>
                </div>
                <div class="h-48 relative"><canvas id="homeFinanceChart"></canvas></div>
              </div>
              <script>
                document.addEventListener('DOMContentLoaded', () => {
                  const ctx = document.getElementById('homeFinanceChart');
                  if (!ctx || !window.Chart) return;
                  const existing = Chart.getChart(ctx);
                  if (existing) existing.destroy();
                  const values = [
                    <?= (float) ($finance['total_income'] ?? 0) ?>,
                    <?= (float) ($finance['total_expense'] ?? 0) ?>,
                    <?= (float) ($finance['ending_balance'] ?? 0) ?>
                  ];
                  new Chart(ctx, {
                    type: 'bar',
                    data: {
                      labels: ['Pemasukan', 'Pengeluaran', 'Saldo Akhir'],
                      datasets: [{
                        label: 'Rupiah (Rp)',
                        data: values,
                        backgroundColor: ['#059669', '#dc2626', '#eab308'],
                        borderRadius: 8,
                        minBarLength: 6
                      }]
                    },
                    options: {
                      responsive: true,
                      maintainAspectRatio: false,
                      plugins: {
                        legend: { display: false },
                        tooltip: {
                          callbacks: {
                            label: (item) => 'Rp ' + Number(item.raw || 0).toLocaleString('id-ID')
                          }
                        }
                      },
                      scales: {
                        y: {
                          beginAtZero: true,
                          suggestedMax: 100000,
                          ticks: {
                            font: { size: 10 },
                            callback: (val) => 'Rp ' + Number(val).toLocaleString('id-ID')
                          }
                        },
                        x: {
                          ticks: { font: { size: 11, weight: '600' } }
                        }
                      }
                    }
                  });
                });
              </script>
            </div>
          </div>
        </div>
      </div>
    </section>

    <!-- Feature Grid & Live Previews -->
    <section class="py-14 bg-white">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 space-y-10">
        <div class="text-center max-w-2xl mx-auto space-y-2">
          <h2 class="text-2xl sm:text-3xl font-extrabold text-slate-900">Sarana Amanah, Mudah Digunakan</h2>
          <p class="text-sm sm:text-base text-slate-500">Seluruh layanan jamaah dan manajemen masjid tersedia dalam satu ekosistem terpadu.</p>
        </div>

        <div class="grid grid-cols-2 sm:grid-cols-4 gap-4">
          <a href="/index.php?page=announcements" class="group rounded-2xl border border-slate-200 p-4 hover:border-emerald-300 hover:shadow-sm transition flex flex-col items-start">
            <div class="w-10 h-10 rounded-xl bg-teal-50 text-teal-700 flex items-center justify-center mb-2.5">
              <svg class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="1.75" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M10.34 15.84c-.688-.06-1.386-.09-2.09-.09H7.5a4.5 4.5 0 110-9h.75c.704 0 1.402-.03 2.09-.09m0 9.18c.253.962.584 1.892.985 2.783.247.55.06 1.21-.463 1.511l-.657.38c-.551.318-1.26.117-1.527-.461a20.845 20.845 0 01-1.44-4.282m3.102.069a18.03 18.03 0 01-.59-4.59c0-1.586.205-3.124.59-4.59"/></svg>
            </div>
            <h3 class="font-bold text-sm text-slate-900 group-hover:text-emerald-700">Pengumuman</h3>
            <p class="text-xs text-slate-500 mt-0.5">Warta &amp; jadwal DKM</p>
          </a>
          <a href="/index.php?page=events" class="group rounded-2xl border border-slate-200 p-4 hover:border-emerald-300 hover:shadow-sm transition flex flex-col items-start">
            <div class="w-10 h-10 rounded-xl bg-indigo-50 text-indigo-700 flex items-center justify-center mb-2.5">
              <svg class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="1.75" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M6.75 3v2.25M17.25 3v2.25M3 18.75V7.5a2.25 2.25 0 012.25-2.25h13.5A2.25 2.25 0 0121 7.5v11.25m-18 0A2.25 2.25 0 005.25 21h13.5A2.25 2.25 0 0021 18.75"/></svg>
            </div>
            <h3 class="font-bold text-sm text-slate-900 group-hover:text-emerald-700">Kegiatan</h3>
            <p class="text-xs text-slate-500 mt-0.5">Agenda &amp; daftar kajian</p>
          </a>
          <a href="/index.php?page=donations" class="group rounded-2xl border border-slate-200 p-4 hover:border-emerald-300 hover:shadow-sm transition flex flex-col items-start">
            <div class="w-10 h-10 rounded-xl bg-rose-50 text-rose-600 flex items-center justify-center mb-2.5">
              <svg class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="1.75" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M21 8.25c0-2.485-2.099-4.5-4.688-4.5-1.935 0-3.597 1.126-4.312 2.733-.715-1.607-2.377-2.733-4.313-2.733C5.1 3.75 3 5.765 3 8.25c0 7.22 9 12 9 12s9-4.78 9-12z"/></svg>
            </div>
            <h3 class="font-bold text-sm text-slate-900 group-hover:text-emerald-700">Donasi</h3>
            <p class="text-xs text-slate-500 mt-0.5">Infaq &amp; kampanye aktif</p>
          </a>
          <a href="/index.php?page=finance" class="group rounded-2xl border border-slate-200 p-4 hover:border-emerald-300 hover:shadow-sm transition flex flex-col items-start">
            <div class="w-10 h-10 rounded-xl bg-teal-50 text-teal-800 flex items-center justify-center mb-2.5">
              <svg class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="1.75" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M21 12a2.25 2.25 0 00-2.25-2.25H5.25A2.25 2.25 0 003 12m18 0v6a2.25 2.25 0 01-2.25 2.25H5.25A2.25 2.25 0 013 18v-6m18 0V9M3 12V9m18 0a2.25 2.25 0 00-2.25-2.25H5.25A2.25 2.25 0 003 9"/></svg>
            </div>
            <h3 class="font-bold text-sm text-slate-900 group-hover:text-emerald-700">Keuangan</h3>
            <p class="text-xs text-slate-500 mt-0.5">Ringkasan kas masjid</p>
          </a>
          <a href="/index.php?page=reports" class="group rounded-2xl border border-slate-200 p-4 hover:border-emerald-300 hover:shadow-sm transition flex flex-col items-start">
            <div class="w-10 h-10 rounded-xl bg-amber-50 text-amber-700 flex items-center justify-center mb-2.5">
              <svg class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="1.75" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M11.42 15.17L17.25 21A2.652 2.652 0 0021 17.25l-5.877-5.877M11.42 15.17l2.496-3.03c.317-.384.74-.626 1.208-.766M11.42 15.17l-4.655 5.653a2.548 2.548 0 11-3.586-3.586l6.837-5.63m5.108-.233c.55-.164 1.163-.188 1.743-.14a4.5 4.5 0 004.486-6.336l-3.276 3.277a3.004 3.004 0 01-2.25-2.25l3.276-3.276a4.5 4.5 0 00-6.336 4.486c.091 1.076-.071 2.264-.904 2.95l-.102.085"/></svg>
            </div>
            <h3 class="font-bold text-sm text-slate-900 group-hover:text-emerald-700">Lapor Kerusakan</h3>
            <p class="text-xs text-slate-500 mt-0.5">Fasilitas &amp; progres perbaikan</p>
          </a>
          <a href="/index.php?page=zakat" class="group rounded-2xl border border-slate-200 p-4 hover:border-emerald-300 hover:shadow-sm transition flex flex-col items-start">
            <div class="w-10 h-10 rounded-xl bg-amber-50 text-amber-700 flex items-center justify-center mb-2.5">
              <svg class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="1.75" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M12 6v12m-3-2.818l.879.659c1.171.879 3.07.879 4.242 0 1.172-.879 1.172-2.303 0-3.182C13.536 12.219 12.768 12 12 12c-.725 0-1.45-.22-2.003-.659-1.106-.879-1.106-2.303 0-3.182s2.9-.879 4.006 0l.415.33M21 12a9 9 0 11-18 0 9 9 0 0118 0z"/></svg>
            </div>
            <h3 class="font-bold text-sm text-slate-900 group-hover:text-emerald-700">Zakat</h3>
            <p class="text-xs text-slate-500 mt-0.5">Kalkulator &amp; periode</p>
          </a>
          <a href="/index.php?page=qurban" class="group rounded-2xl border border-slate-200 p-4 hover:border-emerald-300 hover:shadow-sm transition flex flex-col items-start">
            <div class="w-10 h-10 rounded-xl bg-stone-100 text-stone-700 flex items-center justify-center mb-2.5">
              <svg class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="1.75" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M21 11.25v8.25a1.5 1.5 0 01-1.5 1.5H5.25a1.5 1.5 0 01-1.5-1.5v-8.25M12 4.875A2.625 2.625 0 109.375 7.5H12m0-2.625V7.5m0-2.625A2.625 2.625 0 1114.625 7.5H12m0 0V21m-8.625-9.75h18c.621 0 1.125-.504 1.125-1.125v-1.5c0-.621-.504-1.125-1.125-1.125h-18c-.621 0-1.125.504-1.125 1.125v1.5c0 .621.504 1.125 1.125 1.125z"/></svg>
            </div>
            <h3 class="font-bold text-sm text-slate-900 group-hover:text-emerald-700">Qurban</h3>
            <p class="text-xs text-slate-500 mt-0.5">Paket hewan qurban</p>
          </a>
          <a href="/index.php?page=bansos" class="group rounded-2xl border border-slate-200 p-4 hover:border-emerald-300 hover:shadow-sm transition flex flex-col items-start">
            <div class="w-10 h-10 rounded-xl bg-green-50 text-green-700 flex items-center justify-center mb-2.5">
              <svg class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="1.75" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M18 18.72a9.094 9.094 0 003.741-.479 3 3 0 00-4.682-2.72m.94 3.198l.001.031c0 .225-.012.447-.037.666A11.944 11.944 0 0112 21c-2.17 0-4.207-.576-5.963-1.584A6.062 6.062 0 016 18.719m12 0a5.971 5.971 0 00-.941-3.197m0 0A5.995 5.995 0 0012 12.75a5.995 5.995 0 00-5.058 2.772"/></svg>
            </div>
            <h3 class="font-bold text-sm text-slate-900 group-hover:text-emerald-700">Bansos</h3>
            <p class="text-xs text-slate-500 mt-0.5">Bantuan &amp; laporan</p>
          </a>
        </div>

        <div class="grid grid-cols-1 lg:grid-cols-2 gap-6 pt-2">
          <div class="bg-slate-50/70 rounded-2xl border border-slate-200 overflow-hidden">
            <div class="px-5 py-4 bg-white border-b border-slate-200 flex items-center justify-between">
              <h3 class="font-bold text-slate-900">Warta Terbaru</h3>
              <a href="/index.php?page=announcements" class="text-xs font-bold text-emerald-700 hover:underline">Lihat semua →</a>
            </div>
            <div class="divide-y divide-slate-200/70 bg-white">
              <?php foreach (array_slice($announcements, 0, 4) as $ann): ?>
                <div class="p-4 hover:bg-slate-50 transition">
                  <div class="font-semibold text-sm text-slate-900 flex items-center gap-1.5">
                    <?php if (!empty($ann['is_pinned'])): ?><span class="rounded-full bg-amber-100 text-amber-800 px-2 py-0.5 text-[10px] font-bold">PIN</span><?php endif; ?>
                    <span><?= e_html($ann['title'] ?? '-') ?></span>
                  </div>
                  <p class="text-xs text-slate-500 mt-1 line-clamp-2"><?= e_html(strip_tags($ann['content'] ?? '')) ?></p>
                </div>
              <?php endforeach; ?>
              <?php if (empty($announcements)): ?>
                <div class="p-6 text-center text-sm text-slate-400">Belum ada pengumuman.</div>
              <?php endif; ?>
            </div>
          </div>

          <div class="bg-slate-50/70 rounded-2xl border border-slate-200 overflow-hidden">
            <div class="px-5 py-4 bg-white border-b border-slate-200 flex items-center justify-between">
              <h3 class="font-bold text-slate-900">Kampanye Donasi Aktif</h3>
              <a href="/index.php?page=donations" class="text-xs font-bold text-emerald-700 hover:underline">Lihat semua →</a>
            </div>
            <div class="divide-y divide-slate-200/70 bg-white">
              <?php foreach (array_slice($campaigns, 0, 3) as $camp): ?>
                <?php
                  $target = max(1, (float) ($camp['target_amount'] ?? 1));
                  $collected = (float) ($camp['collected_amount'] ?? 0);
                  $pct = min(100, round(($collected / $target) * 100));
                ?>
                <div class="p-4 space-y-2">
                  <div class="flex justify-between items-start gap-2">
                    <div class="font-semibold text-sm text-slate-900"><?= e_html($camp['title'] ?? '-') ?></div>
                    <span class="text-xs font-bold text-emerald-700"><?= $pct ?>%</span>
                  </div>
                  <div class="w-full h-2 bg-slate-100 rounded-full overflow-hidden">
                    <div class="h-full bg-emerald-600 rounded-full" style="width: <?= $pct ?>%"></div>
                  </div>
                  <div class="flex justify-between text-xs text-slate-500">
                    <span>Terkumpul: <?= format_rupiah($collected) ?></span>
                    <span>Target: <?= format_rupiah($target) ?></span>
                  </div>
                </div>
              <?php endforeach; ?>
              <?php if (empty($campaigns)): ?>
                <div class="p-6 text-center text-sm text-slate-400">Belum ada kampanye donasi.</div>
              <?php endif; ?>
            </div>
          </div>
        </div>
      </div>
    </section>

  <?php else: ?>
    <!-- Subpages -->
    <main class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-8 space-y-6 min-h-[70vh]">
      <div class="flex flex-wrap items-center justify-between gap-3 border-b border-slate-200 pb-4">
        <h1 class="text-2xl font-extrabold text-slate-900"><?= e_html($navItems[$page] ?? 'Halaman') ?></h1>
        <a href="/index.php" class="text-xs font-bold text-emerald-700 hover:underline">← Kembali ke Beranda</a>
      </div>

      <?php if ($page === 'announcements'): ?>
        <div class="bg-white rounded-2xl border border-slate-200 shadow-sm divide-y divide-slate-100">
          <?php foreach ($announcements as $ann): ?>
            <div class="p-6 space-y-2">
              <div class="flex flex-wrap items-center justify-between gap-2">
                <h3 class="text-base font-bold text-slate-900 flex items-center gap-2">
                  <?php if (!empty($ann['is_pinned'])): ?><span class="rounded-full bg-amber-100 text-amber-800 px-2 py-0.5 text-[10px] font-bold">PIN</span><?php endif; ?>
                  <span><?= e_html($ann['title'] ?? '-') ?></span>
                </h3>
                <span class="text-xs text-slate-500"><?= e_html($ann['published_at'] ?? ($ann['created_at'] ?? '')) ?></span>
              </div>
              <p class="text-sm text-slate-600 leading-relaxed"><?= nl2br(e_html(strip_tags($ann['content'] ?? ''))) ?></p>
            </div>
          <?php endforeach; ?>
          <?php if (empty($announcements)): ?>
            <div class="p-8 text-center text-sm text-slate-400">Belum ada warta masjid.</div>
          <?php endif; ?>
        </div>

      <?php elseif ($page === 'events'): ?>
        <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-5">
          <?php foreach ($events as $ev): ?>
            <?php
              $eid = (int) ($ev['id'] ?? 0);
              $regCount = (int) ($ev['active_registrations_count'] ?? 0);
              $cap = isset($ev['capacity']) && $ev['capacity'] !== null ? (int) $ev['capacity'] : null;
              $isRegistered = in_array($eid, $myRegisteredEventIds, true);
              $isFull = ($cap !== null && $regCount >= $cap);
            ?>
            <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-5 flex flex-col justify-between space-y-4">
              <div class="space-y-2">
                <div class="flex items-center justify-between gap-2">
                  <span class="inline-flex items-center rounded-lg bg-emerald-50 px-2.5 py-1 text-xs font-semibold text-emerald-700">
                    <?= e_html($ev['organizer'] ?? 'DKM Masjid BGC') ?>
                  </span>
                  <span class="text-xs font-semibold <?= $isFull ? 'text-red-600' : 'text-slate-600' ?>">
                    Terdaftar: <?= $regCount ?><?= $cap !== null ? " / {$cap}" : ' peserta' ?>
                  </span>
                </div>
                <h3 class="font-bold text-slate-900"><?= e_html($ev['title'] ?? '-') ?></h3>
                <p class="text-xs text-slate-500 line-clamp-3"><?= e_html(strip_tags($ev['description'] ?? '')) ?></p>
                <div class="text-xs text-slate-600 pt-1">
                  <?= e_html($ev['location'] ?? 'Masjid BGC') ?> • <?= e_html($ev['event_date'] ?? '-') ?>
                </div>
                <?php if (!empty($ev['before_image_path']) || !empty($ev['after_image_path'])): ?>
                  <div class="grid grid-cols-2 gap-2 pt-2">
                    <?php if (!empty($ev['before_image_path'])): ?>
                      <a href="<?= e_html(storage_url($ev['before_image_path'])) ?>" target="_blank" class="block">
                        <div class="text-[10px] font-bold text-slate-500 uppercase mb-1">Foto Before</div>
                        <img src="<?= e_html(storage_url($ev['before_image_path'])) ?>" alt="Before" class="w-full h-24 object-cover rounded-lg border border-slate-200" />
                      </a>
                    <?php endif; ?>
                    <?php if (!empty($ev['after_image_path'])): ?>
                      <a href="<?= e_html(storage_url($ev['after_image_path'])) ?>" target="_blank" class="block">
                        <div class="text-[10px] font-bold text-emerald-700 uppercase mb-1">Foto After</div>
                        <img src="<?= e_html(storage_url($ev['after_image_path'])) ?>" alt="After" class="w-full h-24 object-cover rounded-lg border border-emerald-200" />
                      </a>
                    <?php endif; ?>
                  </div>
                <?php endif; ?>
              </div>
              <?php if ($isRegistered): ?>
                <button type="button" disabled
                        class="w-full rounded-xl bg-emerald-50 border border-emerald-200 text-emerald-700 text-xs font-bold py-2.5 cursor-not-allowed">
                  Sudah Terdaftar ✓
                </button>
              <?php elseif ($isFull): ?>
                <button type="button" disabled
                        class="w-full rounded-xl bg-slate-100 text-slate-500 text-xs font-bold py-2.5 cursor-not-allowed">
                  Kuota Penuh
                </button>
              <?php else: ?>
                <form method="POST">
                  <input type="hidden" name="action" value="register_event" />
                  <input type="hidden" name="event_id" value="<?= $eid ?>" />
                  <button type="submit"
                          class="w-full rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white text-xs font-bold py-2.5 transition">
                    <?= $user ? 'Daftar Kegiatan' : 'Masuk untuk Daftar' ?>
                  </button>
                </form>
              <?php endif; ?>
            </div>
          <?php endforeach; ?>
        </div>

      <?php elseif ($page === 'donations'): ?>
        <div class="grid grid-cols-1 md:grid-cols-2 gap-6">
          <?php foreach ($campaigns as $camp): ?>
            <?php
              $target = max(1, (float) ($camp['target_amount'] ?? 1));
              $collected = (float) ($camp['collected_amount'] ?? 0);
              $pct = min(100, round(($collected / $target) * 100));
              $campStatus = strtolower($camp['status'] ?? 'active');
              $isCampActive = ($campStatus === 'active');
            ?>
            <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-6 space-y-4 <?= !$isCampActive ? 'opacity-65 bg-slate-50' : '' ?>">
              <div class="space-y-2">
                <div class="flex items-center justify-between gap-2">
                  <h3 class="font-bold text-slate-900 text-base"><?= e_html($camp['title'] ?? '-') ?></h3>
                  <span class="rounded-full px-2.5 py-0.5 text-[11px] font-bold <?= $isCampActive ? 'bg-emerald-50 text-emerald-700' : 'bg-slate-200 text-slate-600' ?>">
                    <?= $isCampActive ? 'Aktif' : 'Selesai' ?>
                  </span>
                </div>
                <p class="text-sm text-slate-600"><?= e_html(strip_tags($camp['description'] ?? '')) ?></p>
                <div class="w-full h-2.5 bg-slate-100 rounded-full overflow-hidden">
                  <div class="h-full bg-emerald-600 rounded-full" style="width: <?= $pct ?>%"></div>
                </div>
                <div class="flex justify-between text-xs font-medium text-slate-600">
                  <span>Terkumpul: <strong class="text-emerald-700"><?= format_rupiah($collected) ?></strong></span>
                  <span>Target: <?= format_rupiah($target) ?> (<?= $pct ?>%)</span>
                </div>
                <?php if ((float) ($camp['disbursed_amount'] ?? 0) > 0): ?>
                  <div class="flex justify-between text-[11px] text-slate-500">
                    <span>Tersalurkan: <strong class="text-emerald-700"><?= format_rupiah($camp['disbursed_amount'] ?? 0) ?></strong></span>
                    <span>Sisa Dana: <strong class="text-amber-700"><?= format_rupiah($camp['remaining_amount'] ?? max(0, $collected - (float) ($camp['disbursed_amount'] ?? 0))) ?></strong></span>
                  </div>
                <?php endif; ?>
              </div>
              <form method="POST" class="pt-3 border-t border-slate-100 space-y-2.5">
                <input type="hidden" name="action" value="donate_midtrans" />
                <input type="hidden" name="campaign_id" value="<?= (int) ($camp['id'] ?? 0) ?>" />
                <div class="grid grid-cols-1 sm:grid-cols-2 gap-2">
                  <input type="number" name="amount" min="10000" required value="50000" placeholder="Nominal (min. 10.000)"
                         <?= !$isCampActive ? 'disabled' : '' ?>
                         class="w-full rounded-xl border border-slate-300 px-3 py-2 text-xs disabled:bg-slate-100" />
                  <input type="text" name="notes" placeholder="Doa / catatan (opsional)"
                         <?= !$isCampActive ? 'disabled' : '' ?>
                         class="w-full rounded-xl border border-slate-300 px-3 py-2 text-xs disabled:bg-slate-100" />
                </div>
                <button type="submit" <?= !$isCampActive ? 'disabled' : '' ?>
                        class="w-full rounded-xl <?= $isCampActive ? 'bg-emerald-600 hover:bg-emerald-700 text-white' : 'bg-slate-200 text-slate-500 cursor-not-allowed' ?> text-xs font-bold py-2.5 transition">
                  <?= !$isCampActive ? 'Kampanye Selesai' : ($user ? 'Donasi Sekarang' : 'Masuk untuk Berdonasi') ?>
                </button>
              </form>
            </div>
          <?php endforeach; ?>
        </div>

      <?php elseif ($page === 'finance'): ?>
        <?php
          $finPdfUrl = '/export.php?' . http_build_query(array_merge(['scope' => 'finance', 'format' => 'pdf'], $finQueryParams));
          $finExcelUrl = '/export.php?' . http_build_query(array_merge(['scope' => 'finance', 'format' => 'excel'], $finQueryParams));
          $thisMonthStart = date('Y-m-01');
          $thisMonthEnd = date('Y-m-t');
          $lastMonthStart = date('Y-m-01', strtotime('first day of last month'));
          $lastMonthEnd = date('Y-m-t', strtotime('last day of last month'));
          $thisYearStart = date('Y-01-01');
          $thisYearEnd = date('Y-12-31');
          $restrictedFunds = $finance['restricted_funds'] ?? [];
          $rfDon = $restrictedFunds['donations'] ?? [];
          $rfZakat = $restrictedFunds['zakat'] ?? [];
          $rfQurban = $restrictedFunds['qurban'] ?? [];
          $periodLabel = $finance['period_label'] ?? 'Semua Periode';
        ?>
        <div class="bg-white rounded-2xl border border-slate-200 p-4 space-y-3">
          <div class="flex flex-wrap items-center justify-between gap-3">
            <div>
              <div class="text-sm font-bold text-slate-900">Laporan Keuangan Resmi Masjid BGC</div>
              <div class="text-xs text-slate-500 mt-0.5">Periode aktif: <span class="font-semibold text-emerald-700"><?= e_html($periodLabel) ?></span> • PDF resmi (kop &amp; tanda tangan DKM) &amp; Excel tersinkronisasi dengan filter</div>
            </div>
            <div class="flex flex-wrap gap-2">
              <a href="<?= e_html($finPdfUrl) ?>" target="_blank"
                 class="inline-flex items-center gap-1.5 rounded-xl bg-slate-900 hover:bg-black text-white text-xs font-bold px-4 py-2 transition">
                <?= $downloadArrowSvg ?> <span>Download PDF</span>
              </a>
              <a href="<?= e_html($finExcelUrl) ?>" target="_blank"
                 class="inline-flex items-center gap-1.5 rounded-xl bg-emerald-700 hover:bg-emerald-800 text-white text-xs font-bold px-4 py-2 transition">
                <?= $downloadArrowSvg ?> <span>Download Excel</span>
              </a>
            </div>
          </div>

          <div class="flex flex-wrap items-center gap-1.5 pt-2 border-t border-slate-100 text-xs">
            <span class="text-slate-500 font-medium mr-1">Shortcut Periode:</span>
            <a href="/index.php?page=finance" class="px-2.5 py-1 rounded-lg font-semibold <?= ($finDateFrom === '' && $finDateTo === '') ? 'bg-emerald-600 text-white' : 'bg-slate-100 text-slate-700 hover:bg-slate-200' ?>">Semua</a>
            <a href="/index.php?page=finance&date_from=<?= $thisMonthStart ?>&date_to=<?= $thisMonthEnd ?>&type=<?= urlencode($finType) ?>" class="px-2.5 py-1 rounded-lg font-semibold <?= ($finDateFrom === $thisMonthStart && $finDateTo === $thisMonthEnd) ? 'bg-emerald-600 text-white' : 'bg-slate-100 text-slate-700 hover:bg-slate-200' ?>">Bulan Ini</a>
            <a href="/index.php?page=finance&date_from=<?= $lastMonthStart ?>&date_to=<?= $lastMonthEnd ?>&type=<?= urlencode($finType) ?>" class="px-2.5 py-1 rounded-lg font-semibold <?= ($finDateFrom === $lastMonthStart && $finDateTo === $lastMonthEnd) ? 'bg-emerald-600 text-white' : 'bg-slate-100 text-slate-700 hover:bg-slate-200' ?>">Bulan Lalu</a>
            <a href="/index.php?page=finance&date_from=<?= $thisYearStart ?>&date_to=<?= $thisYearEnd ?>&type=<?= urlencode($finType) ?>" class="px-2.5 py-1 rounded-lg font-semibold <?= ($finDateFrom === $thisYearStart && $finDateTo === $thisYearEnd) ? 'bg-emerald-600 text-white' : 'bg-slate-100 text-slate-700 hover:bg-slate-200' ?>">Tahun Ini</a>
          </div>

          <form method="GET" action="/index.php" class="flex flex-wrap items-center gap-2 text-xs">
            <input type="hidden" name="page" value="finance" />
            <select name="type" class="rounded-lg border border-slate-300 px-2.5 py-1.5 text-xs">
              <option value="all" <?= $finType === 'all' ? 'selected' : '' ?>>Semua Jenis</option>
              <option value="income" <?= $finType === 'income' ? 'selected' : '' ?>>Pemasukan</option>
              <option value="expense" <?= $finType === 'expense' ? 'selected' : '' ?>>Pengeluaran</option>
            </select>
            <input type="date" name="date_from" value="<?= e_html($finDateFrom) ?>" class="rounded-lg border border-slate-300 px-2.5 py-1.5 text-xs" />
            <span class="text-slate-400">s/d</span>
            <input type="date" name="date_to" value="<?= e_html($finDateTo) ?>" class="rounded-lg border border-slate-300 px-2.5 py-1.5 text-xs" />
            <input type="text" name="q" value="<?= e_html($finSearch) ?>" placeholder="Cari keterangan / kategori..." class="flex-1 min-w-[150px] rounded-lg border border-slate-300 px-2.5 py-1.5 text-xs" />
            <button type="submit" class="rounded-lg bg-emerald-600 hover:bg-emerald-700 text-white font-semibold px-3.5 py-1.5">Terapkan</button>
            <?php if (!empty($finQueryParams)): ?>
              <a href="/index.php?page=finance" class="text-slate-500 hover:underline px-1">Reset</a>
            <?php endif; ?>
          </form>
        </div>

        <div class="grid grid-cols-1 sm:grid-cols-3 gap-4">
          <div class="bg-white rounded-2xl border border-slate-200 p-5">
            <div class="text-xs text-slate-500 font-medium">Total Pemasukan</div>
            <div class="text-xl font-extrabold text-emerald-700 mt-1"><?= format_rupiah($finance['total_income'] ?? 0) ?></div>
          </div>
          <div class="bg-white rounded-2xl border border-slate-200 p-5">
            <div class="text-xs text-slate-500 font-medium">Total Pengeluaran</div>
            <div class="text-xl font-extrabold text-red-600 mt-1"><?= format_rupiah($finance['total_expense'] ?? 0) ?></div>
          </div>
          <div class="bg-white rounded-2xl border border-emerald-200 bg-emerald-50/40 p-5">
            <div class="text-xs text-emerald-800 font-semibold">Saldo Akhir Kas</div>
            <div class="text-xl font-extrabold text-slate-900 mt-1"><?= format_rupiah($finance['ending_balance'] ?? 0) ?></div>
            <div class="text-[11px] text-emerald-700/80 mt-0.5">Pemasukan − Pengeluaran</div>
          </div>
        </div>

        <div class="bg-white rounded-2xl border border-slate-200 p-5">
          <h3 class="font-bold text-slate-900 text-sm mb-3">Grafik Keuangan Kas Operasional</h3>
          <div class="h-56"><canvas id="financePageChart"></canvas></div>
        </div>
        <script>
          document.addEventListener('DOMContentLoaded', () => {
            const ctx = document.getElementById('financePageChart');
            if (ctx && window.Chart) {
              new Chart(ctx, {
                type: 'bar',
                data: {
                  labels: ['Pemasukan', 'Pengeluaran', 'Saldo Akhir'],
                  datasets: [{
                    label: 'Rupiah (Rp)',
                    data: [<?= (float) ($finance['total_income'] ?? 0) ?>, <?= (float) ($finance['total_expense'] ?? 0) ?>, <?= (float) ($finance['ending_balance'] ?? 0) ?>],
                    backgroundColor: ['#059669', '#dc2626', '#eab308'],
                    borderRadius: 8
                  }]
                },
                options: { responsive: true, maintainAspectRatio: false, plugins: { legend: { display: false } } }
              });
            }
          });
        </script>

        <div class="bg-white rounded-2xl border border-slate-200 p-5 space-y-3">
          <div>
            <h3 class="font-bold text-slate-900 text-sm">Rekapitulasi Dana Terikat / Amanah (Terpisah dari Kas Operasional)</h3>
            <p class="text-xs text-slate-500 mt-0.5">Sesuai standar akuntansi masjid (ISAK 35), dana Zakat, Qurban, dan Kampanye Donasi dicatat terpisah dari kas operasional masjid.</p>
          </div>
          <div class="grid grid-cols-1 md:grid-cols-3 gap-3">
            <div class="rounded-xl border border-slate-200 p-4">
              <div class="text-xs font-semibold text-slate-500">Kampanye Donasi</div>
              <div class="text-lg font-extrabold text-emerald-700 mt-1"><?= format_rupiah($rfDon['total_collected'] ?? 0) ?></div>
              <div class="text-[11px] text-slate-500 mt-1">Tersalurkan: <?= format_rupiah($rfDon['total_distributed'] ?? 0) ?> • Sisa: <?= format_rupiah($rfDon['remaining_amount'] ?? ($rfDon['total_collected'] ?? 0)) ?></div>
            </div>
            <div class="rounded-xl border border-slate-200 p-4">
              <div class="text-xs font-semibold text-slate-500">Dana Zakat (Uang &amp; Beras)</div>
              <div class="text-lg font-extrabold text-emerald-700 mt-1"><?= format_rupiah($rfZakat['total_collected'] ?? 0) ?></div>
              <div class="text-[11px] text-slate-500 mt-1">Tersalurkan: <?= format_rupiah($rfZakat['total_distributed'] ?? 0) ?> • Beras sisa: <?= number_format((float) ($rfZakat['rice_remaining_kg'] ?? 0), 1) ?> kg / <?= number_format((float) ($rfZakat['rice_collected_kg'] ?? 0), 1) ?> kg</div>
            </div>
            <div class="rounded-xl border border-slate-200 p-4">
              <div class="text-xs font-semibold text-slate-500">Dana &amp; Daging Qurban</div>
              <div class="text-lg font-extrabold text-emerald-700 mt-1"><?= format_rupiah($rfQurban['total_collected'] ?? 0) ?></div>
              <div class="text-[11px] text-slate-500 mt-1">Daging: <?= number_format((float) ($rfQurban['total_meat_kg'] ?? 0), 1) ?> kg • Tersalurkan: <?= number_format((float) ($rfQurban['total_distributed_kg'] ?? 0), 1) ?> kg • Sisa: <strong class="text-amber-700"><?= number_format((float) ($rfQurban['remaining_meat_kg'] ?? 0), 1) ?> kg</strong></div>
            </div>
          </div>
        </div>

        <div class="bg-white rounded-2xl border border-slate-200 overflow-hidden">
          <div class="px-6 py-4 border-b border-slate-200 flex items-center justify-between">
            <div class="font-bold text-slate-900 text-sm">Riwayat Transaksi Kas Terverifikasi</div>
            <div class="text-xs text-slate-500"><?= count($financeTransactions) ?> transaksi</div>
          </div>
          <div class="divide-y divide-slate-100">
            <?php foreach ($financeTransactions as $ft): ?>
              <div class="px-6 py-3.5 flex justify-between items-center text-sm">
                <div>
                  <div class="font-semibold text-slate-900"><?= e_html($ft['description'] ?? '-') ?></div>
                  <div class="text-xs text-slate-500"><?= e_html($ft['category_name'] ?? ($ft['category'] ?? '-')) ?> • <?= e_html($ft['transaction_date'] ?? '') ?></div>
                </div>
                <div class="font-bold <?= ($ft['type'] ?? '') === 'income' ? 'text-emerald-700' : 'text-red-600' ?>">
                  <?= ($ft['type'] ?? '') === 'income' ? '+' : '-' ?><?= format_rupiah($ft['amount'] ?? 0) ?>
                </div>
              </div>
            <?php endforeach; ?>
            <?php if (empty($financeTransactions)): ?>
              <div class="p-6 text-center text-sm text-slate-400">Belum ada transaksi kas tercatat pada periode/filter ini.</div>
            <?php endif; ?>
          </div>
        </div>

      <?php elseif ($page === 'qurban'): ?>
        <?php $qtab = $_GET['tab'] ?? 'packages'; ?>
        <div class="flex flex-wrap gap-2 border-b border-slate-200 pb-3">
          <?php foreach (['packages' => 'Paket Qurban', 'animals' => 'Fisik Hewan', 'distributions' => 'Distribusi Daging', 'mine' => 'Pendaftaran Saya'] as $qtKey => $qtLabel): ?>
            <a href="/index.php?page=qurban&tab=<?= $qtKey ?>"
               class="px-4 py-2 rounded-xl text-xs font-bold transition <?= $qtab === $qtKey ? 'bg-emerald-600 text-white' : 'bg-slate-100 text-slate-600 hover:bg-slate-200' ?>">
              <?= $qtLabel ?>
            </a>
          <?php endforeach; ?>
        </div>

        <?php if ($qtab === 'packages'): ?>
          <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-5">
            <?php foreach ($qurbanPackages as $qp): ?>
              <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-6 space-y-3 flex flex-col justify-between">
                <div class="space-y-2">
                  <div class="flex items-center justify-between">
                    <span class="rounded-full bg-emerald-50 px-2.5 py-0.5 text-[11px] font-bold text-emerald-700 uppercase"><?= e_html($qp['animal_type'] ?? 'Qurban') ?></span>
                    <span class="rounded-full border border-emerald-200 px-2.5 py-0.5 text-[11px] font-semibold text-emerald-700">Sisa Kuota: <?= (int) ($qp['remaining_quota'] ?? $qp['quota'] ?? 0) ?>/<?= (int) ($qp['quota'] ?? 0) ?></span>
                  </div>
                  <h3 class="font-bold text-slate-900 text-base"><?= e_html($qp['name'] ?? 'Paket Qurban') ?></h3>
                  <div class="text-xl font-extrabold text-emerald-700"><?= format_rupiah($qp['price'] ?? 0) ?></div>
                  <p class="text-xs text-slate-500"><?= e_html($qp['description'] ?? '') ?></p>
                </div>
                <form method="POST" class="pt-3 border-t border-slate-100 space-y-2">
                  <input type="hidden" name="action" value="register_qurban" />
                  <input type="hidden" name="qurban_package_id" value="<?= (int) ($qp['id'] ?? 0) ?>" />
                  <input type="text" name="participant_name" required value="<?= e_html($user['name'] ?? '') ?>" placeholder="Nama Shohibul Qurban"
                         class="w-full rounded-xl border border-slate-300 px-3 py-2 text-xs" />
                  <div class="grid grid-cols-2 gap-2">
                    <input type="number" name="shares_count" min="1" max="<?= (int) ($qp['max_shares'] ?? 7) ?>" value="1"
                           class="w-full rounded-xl border border-slate-300 px-3 py-2 text-xs" title="Jumlah Bagian" />
                    <select name="payment_method" class="w-full rounded-xl border border-slate-300 px-3 py-2 text-xs">
                      <option value="midtrans">Midtrans (Online)</option>
                      <option value="manual_cash">Tunai di Masjid</option>
                    </select>
                  </div>
                  <button type="submit" class="w-full rounded-xl bg-emerald-700 hover:bg-emerald-800 text-white text-xs font-bold py-2.5 transition">
                    <?= $user ? 'Daftar & Bayar Qurban' : 'Masuk untuk Daftar' ?>
                  </button>
                </form>
              </div>
            <?php endforeach; ?>
            <?php if (empty($qurbanPackages)): ?>
              <div class="col-span-full bg-white rounded-2xl border border-slate-200 p-8 text-center text-sm text-slate-400">Belum ada paket qurban aktif.</div>
            <?php endif; ?>
          </div>
        <?php elseif ($qtab === 'animals'): ?>
          <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-5">
            <?php foreach ($qurbanAnimals as $qa): ?>
              <div class="bg-white rounded-2xl border border-slate-200 p-5 space-y-2">
                <div class="flex justify-between items-center">
                  <span class="font-mono text-xs font-bold text-emerald-700 bg-emerald-50 px-2 py-0.5 rounded"><?= e_html($qa['tag_number'] ?? '-') ?></span>
                  <span class="text-xs font-semibold text-slate-600 uppercase"><?= e_html($qa['animal_type'] ?? '') ?></span>
                </div>
                <div class="text-sm font-bold text-slate-900">Bobot: <?= e_html($qa['weight_kg'] ?? '0') ?> kg</div>
                <div class="text-xs text-slate-500">Kesehatan: <?= e_html($qa['health_status'] ?? 'sehat') ?> • Status: <?= e_html($qa['status'] ?? 'tersedia') ?></div>
              </div>
            <?php endforeach; ?>
            <?php if (empty($qurbanAnimals)): ?>
              <div class="col-span-full bg-white rounded-2xl border border-slate-200 p-8 text-center text-sm text-slate-400">Belum ada data fisik hewan.</div>
            <?php endif; ?>
          </div>
        <?php elseif ($qtab === 'distributions'): ?>
          <div class="bg-white rounded-2xl border border-slate-200 overflow-hidden">
            <table class="w-full text-sm text-left">
              <thead class="bg-slate-50 text-xs uppercase text-slate-500 border-b border-slate-200">
                <tr>
                  <th class="px-6 py-3">Penerima</th>
                  <th class="px-6 py-3">Alamat</th>
                  <th class="px-6 py-3">Jumlah</th>
                  <th class="px-6 py-3">Petugas</th>
                </tr>
              </thead>
              <tbody class="divide-y divide-slate-100">
                <?php foreach ($qurbanDists as $qd): ?>
                  <tr>
                    <td class="px-6 py-4">
                      <div class="font-semibold text-slate-900"><?= e_html($qd['recipient_name'] ?? '-') ?></div>
                      <?php if (!empty($qd['animal_tag_number'])): ?>
                        <div class="text-[11px] text-emerald-700 font-semibold mt-0.5">
                          Hewan: <?= e_html($qd['animal_tag_number']) ?> (<?= e_html(strtoupper($qd['animal_type'] ?? '')) ?>)
                        </div>
                      <?php endif; ?>
                      <?php if (!empty($qd['participants'])): ?>
                        <div class="text-[11px] text-slate-500 mt-1">
                          Peserta: <?= e_html(implode(', ', array_map(fn($p) => $p['participant_name'] ?? '-', $qd['participants']))) ?>
                        </div>
                      <?php endif; ?>
                    </td>
                    <td class="px-6 py-4 text-xs text-slate-500"><?= e_html($qd['recipient_address'] ?? '-') ?></td>
                    <td class="px-6 py-4 text-xs font-semibold"><?= (int) ($qd['package_count'] ?? 1) ?> paket (<?= e_html($qd['weight_kg'] ?? '1.5') ?> kg)</td>
                    <td class="px-6 py-4 text-xs text-slate-600"><?= e_html($qd['officer_name'] ?? '-') ?></td>
                  </tr>
                <?php endforeach; ?>
                <?php if (empty($qurbanDists)): ?>
                  <tr><td colspan="4" class="px-6 py-8 text-center text-slate-400">Belum ada data distribusi daging.</td></tr>
                <?php endif; ?>
              </tbody>
            </table>
          </div>
        <?php else: ?>
          <div class="bg-white rounded-2xl border border-slate-200 p-6">
            <?php if (!$user): ?>
              <p class="text-sm text-slate-500">Silakan <a href="/login.php" class="text-emerald-700 font-bold underline">masuk</a> untuk melihat pendaftaran qurban Anda.</p>
            <?php elseif (empty($myQurban)): ?>
              <p class="text-sm text-slate-400">Anda belum memiliki pendaftaran qurban.</p>
            <?php else: ?>
              <div class="divide-y divide-slate-100">
                <?php foreach ($myQurban as $mq): ?>
                  <div class="py-3 flex flex-wrap justify-between items-center gap-2 text-sm">
                    <div>
                      <div class="font-bold text-slate-900"><?= e_html($mq['participant_name'] ?? 'Peserta Qurban') ?> • Paket: <?= e_html($mq['package_name'] ?? '-') ?></div>
                      <div class="text-xs text-slate-500">
                        <?= e_html($mq['order_id'] ?? '') ?> • <?= format_rupiah($mq['total_amount'] ?? 0) ?>
                      </div>
                      <div class="text-xs mt-1">
                        <?php if (!empty($mq['animal_tag_number'])): ?>
                          <span class="inline-flex items-center rounded-md bg-emerald-50 px-2 py-0.5 font-semibold text-emerald-700">
                            Hewan: <?= e_html($mq['animal_tag_number']) ?><?= !empty($mq['animal_type']) ? ' (' . e_html(strtolower($mq['animal_type'])) . ' • ditetapkan panitia)' : ' (ditetapkan panitia)' ?>
                          </span>
                        <?php else: ?>
                          <span class="inline-flex items-center rounded-md bg-amber-50 px-2 py-0.5 font-medium text-amber-700">
                            Hewan: Menunggu penetapan panitia
                          </span>
                        <?php endif; ?>
                      </div>
                    </div>
                    <div class="flex flex-wrap items-center gap-2">
                      <span class="rounded-full bg-emerald-50 px-2.5 py-1 text-xs font-semibold text-emerald-700"><?= e_html(strtoupper($mq['payment_status'] ?? 'pending')) ?></span>
                      <?php if (($mq['payment_status'] ?? '') === 'pending' && !empty($mq['snap_token'])): ?>
                        <a href="https://app.sandbox.midtrans.com/snap/v2/vtweb/<?= urlencode($mq['snap_token']) ?>"
                           class="rounded-lg bg-emerald-600 px-2.5 py-1 text-xs font-bold text-white hover:bg-emerald-700">
                          Lanjutkan Pembayaran
                        </a>
                      <?php endif; ?>
                      <?php if (($mq['payment_status'] ?? '') === 'pending' && !empty($mq['order_id'])): ?>
                        <form method="POST" class="inline">
                          <input type="hidden" name="action" value="sync_payment">
                          <input type="hidden" name="kind" value="qurban">
                          <input type="hidden" name="order_id" value="<?= e_html($mq['order_id']) ?>">
                          <input type="hidden" name="redirect" value="/index.php?page=qurban&amp;tab=mine">
                          <button type="submit" class="rounded-lg border border-emerald-600 px-2.5 py-1 text-xs font-semibold text-emerald-700 hover:bg-emerald-50">
                            Cek Status
                          </button>
                        </form>
                        <form method="POST" class="inline" onsubmit="return confirm('Batalkan pendaftaran qurban ini?');">
                          <input type="hidden" name="action" value="cancel_payment">
                          <input type="hidden" name="kind" value="qurban">
                          <input type="hidden" name="order_id" value="<?= e_html($mq['order_id']) ?>">
                          <input type="hidden" name="redirect" value="/index.php?page=qurban&amp;tab=mine">
                          <button type="submit" class="rounded-lg border border-red-300 px-2.5 py-1 text-xs font-semibold text-red-700 hover:bg-red-50">
                            Batalkan
                          </button>
                        </form>
                      <?php endif; ?>
                      <?php if (!empty($mq['order_id'])): ?>
                        <a href="/invoice.php?type=qurban&amp;order_id=<?= urlencode($mq['order_id']) ?>" target="_blank"
                           class="rounded-lg border border-slate-300 px-2.5 py-1 text-xs font-semibold text-slate-700 hover:bg-slate-50">
                          Invoice PDF
                        </a>
                      <?php endif; ?>
                    </div>
                  </div>
                <?php endforeach; ?>
              </div>
            <?php endif; ?>
          </div>
        <?php endif; ?>

      <?php elseif ($page === 'zakat'): ?>
        <?php $ztab = $_GET['tab'] ?? 'calc'; ?>
        <div class="flex flex-wrap gap-2 border-b border-slate-200 pb-3">
          <?php foreach (['fitrah' => 'Zakat Fitrah', 'calc' => 'Kalkulator Maal', 'asnaf' => '8 Asnaf & Salur', 'mine' => 'Riwayat Saya'] as $ztKey => $ztLabel): ?>
            <a href="/index.php?page=zakat&tab=<?= $ztKey ?>"
               class="px-4 py-2 rounded-xl text-xs font-bold transition <?= $ztab === $ztKey ? 'bg-emerald-600 text-white' : 'bg-slate-100 text-slate-600 hover:bg-slate-200' ?>">
              <?= $ztLabel ?>
            </a>
          <?php endforeach; ?>
        </div>

        <?php if ($ztab === 'fitrah'): ?>
          <div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
            <div class="lg:col-span-6 space-y-4">
              <?php foreach ($zakatPeriods as $zp): ?>
                <div class="bg-white rounded-2xl border border-slate-200 p-6 space-y-2">
                  <h3 class="font-bold text-slate-900"><?= e_html($zp['notes'] ?? ($zp['hijri_year'] ?? ($zp['year'] ?? 'Periode Zakat'))) ?></h3>
                  <div class="text-sm text-emerald-700 font-bold">Nominal Fitrah: <?= format_rupiah($zp['fitrah_cash'] ?? 45000) ?> / jiwa</div>
                  <p class="text-xs text-slate-500">Tahun <?= e_html($zp['year'] ?? '') ?> (<?= e_html($zp['hijri_year'] ?? '') ?>) • Beras: <?= e_html($zp['fitrah_rice_kg'] ?? '2.5') ?> kg / jiwa (standar BAZNAS)</p>
                </div>
              <?php endforeach; ?>
              <?php if (empty($zakatPeriods)): ?>
                <div class="bg-white rounded-2xl border border-slate-200 p-8 text-center text-sm text-slate-400">Belum ada periode zakat aktif.</div>
              <?php endif; ?>
            </div>
            <div class="lg:col-span-6 bg-white rounded-2xl border border-slate-200 shadow-sm p-6 space-y-4">
              <h3 class="font-bold text-slate-900 text-base">Bayar Zakat Fitrah</h3>
              <?php $activeZp = $zakatPeriods[0] ?? ['id' => null, 'fitrah_cash' => 45000, 'fitrah_rice_kg' => 2.5]; ?>
              <form method="POST" class="space-y-3">
                <input type="hidden" name="action" value="pay_zakat" />
                <input type="hidden" name="type" value="fitrah" />
                <input type="hidden" name="zakat_period_id" value="<?= (int) ($activeZp['id'] ?? 0) ?>" />
                <div class="grid grid-cols-2 gap-3">
                  <div>
                    <label class="block text-xs font-semibold text-slate-700 mb-1">Jumlah Jiwa</label>
                    <input type="number" name="number_of_souls" id="fitrah_souls" min="1" value="1"
                           oninput="document.getElementById('fitrah_amt').value = (this.value || 1) * <?= (float) ($activeZp['fitrah_cash'] ?? 45000) ?>;"
                           class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm" />
                  </div>
                  <div>
                    <label class="block text-xs font-semibold text-slate-700 mb-1">Metode</label>
                    <select name="payment_method" class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm">
                      <option value="midtrans">Midtrans (Online)</option>
                      <option value="manual_cash">Tunai di Masjid</option>
                      <option value="manual_rice">Beras di Masjid</option>
                    </select>
                  </div>
                </div>
                <div>
                  <label class="block text-xs font-semibold text-slate-700 mb-1">Total Nominal (Rp)</label>
                  <input type="number" name="total_amount" id="fitrah_amt" value="<?= (float) ($activeZp['fitrah_cash'] ?? 45000) ?>" min="0"
                         class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm" />
                </div>
                <div>
                  <label class="block text-xs font-semibold text-slate-700 mb-1">Catatan / Nama Anggota Keluarga</label>
                  <input type="text" name="notes" placeholder="Contoh: Zakat fitrah keluarga" class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm" />
                </div>
                <button type="submit" class="w-full rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white text-xs font-bold py-2.5">
                  <?= $user ? 'Bayar Zakat Fitrah' : 'Masuk untuk Membayar' ?>
                </button>
              </form>
            </div>
          </div>
        <?php elseif ($ztab === 'asnaf'): ?>
          <div class="space-y-6">
            <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
              <?php
                $asnafs = [
                  'Fakir' => 'Orang yang tidak memiliki harta dan penghasilan.',
                  'Miskin' => 'Memiliki penghasilan namun tidak mencukupi kebutuhan dasar.',
                  'Amil' => 'Pengurus dan pengelola pengumpulan serta distribusi zakat.',
                  'Muallaf' => 'Orang yang baru memeluk Islam dan perlu penguatan.',
                  'Riqab' => 'Hamba sahaya atau korban perbudakan yang perlu dibebaskan.',
                  'Gharimin' => 'Orang yang terlilit utang untuk kebutuhan mendesak halal.',
                  'Fisabilillah' => 'Pejuang di jalan Allah, dakwah, dan pendidikan Islam.',
                  'Ibnu Sabil' => 'Musafir yang kehabisan bekal dalam perjalanan ketaatan.',
                ];
                foreach ($asnafs as $aName => $aDesc):
              ?>
                <div class="bg-white rounded-2xl border border-slate-200 p-5 space-y-1.5">
                  <div class="font-bold text-emerald-700 text-sm"><?= $aName ?></div>
                  <p class="text-xs text-slate-500 leading-relaxed"><?= $aDesc ?></p>
                </div>
              <?php endforeach; ?>
            </div>

            <div class="bg-white rounded-2xl border border-slate-200 p-6 space-y-4">
              <h3 class="font-bold text-slate-900 text-base">Bukti Penyaluran Zakat ke Mustahik</h3>
              <?php if (empty($zakatDists)): ?>
                <p class="text-sm text-slate-400">Belum ada data penyaluran zakat tercatat.</p>
              <?php else: ?>
                <div class="grid grid-cols-1 md:grid-cols-2 gap-4">
                  <?php foreach ($zakatDists as $zd): ?>
                    <div class="rounded-xl border border-slate-200 p-4 space-y-2">
                      <div class="flex justify-between items-start gap-2">
                        <div>
                          <div class="font-bold text-sm text-slate-900"><?= e_html($zd['recipient_name'] ?? ($zd['mustahik_name'] ?? '-')) ?></div>
                          <div class="text-xs text-slate-500">Asnaf: <span class="font-semibold uppercase"><?= e_html($zd['asnaf_category'] ?? '-') ?></span> • <?= e_html($zd['distributed_at'] ?? '-') ?></div>
                        </div>
                        <span class="rounded-full bg-emerald-50 px-2.5 py-0.5 text-xs font-bold text-emerald-700"><?= format_rupiah($zd['amount'] ?? 0) ?></span>
                      </div>
                      <?php if (!empty($zd['notes'])): ?>
                        <p class="text-xs text-slate-600"><?= e_html($zd['notes']) ?></p>
                      <?php endif; ?>
                      <?php if (!empty($zd['documentation_url'])): ?>
                        <?php $zDocUrl = storage_url($zd['documentation_url']); ?>
                        <a href="<?= e_html($zDocUrl) ?>" target="_blank" class="block pt-1">
                          <img src="<?= e_html($zDocUrl) ?>" alt="Bukti Penyaluran Zakat" class="w-full h-44 object-cover rounded-lg border border-slate-200 hover:opacity-95 transition" />
                        </a>
                      <?php endif; ?>
                    </div>
                  <?php endforeach; ?>
                </div>
              <?php endif; ?>
            </div>
          </div>
        <?php elseif ($ztab === 'mine'): ?>
          <div class="bg-white rounded-2xl border border-slate-200 p-6">
            <?php if (!$user): ?>
              <p class="text-sm text-slate-500">Silakan <a href="/login.php" class="text-emerald-700 font-bold underline">masuk</a> untuk melihat riwayat zakat Anda.</p>
            <?php elseif (empty($myZakat)): ?>
              <p class="text-sm text-slate-400">Belum ada riwayat transaksi zakat.</p>
            <?php else: ?>
              <div class="divide-y divide-slate-100">
                <?php foreach ($myZakat as $mz): ?>
                  <div class="py-3 flex flex-wrap justify-between items-center gap-2 text-sm">
                    <div>
                      <div class="font-semibold text-slate-800">
                        Zakat <?= e_html(strtoupper($mz['type'] ?? 'ZAKAT')) ?>
                        <span class="text-xs text-slate-400 ml-1">(<?= e_html($mz['order_id'] ?? '-') ?>)</span>
                      </div>
                      <div class="text-xs text-slate-500">
                        Metode: <?= e_html(strtoupper($mz['payment_method'] ?? 'midtrans')) ?> • Status: <?= e_html(strtoupper($mz['payment_status'] ?? 'pending')) ?>
                      </div>
                    </div>
                    <div class="flex flex-wrap items-center gap-2">
                      <span class="font-bold text-emerald-700"><?= format_rupiah($mz['total_amount'] ?? ($mz['amount'] ?? 0)) ?></span>
                      <?php if (($mz['payment_status'] ?? '') === 'pending' && !empty($mz['snap_token'])): ?>
                        <a href="https://app.sandbox.midtrans.com/snap/v2/vtweb/<?= urlencode($mz['snap_token']) ?>"
                           class="rounded-lg bg-emerald-600 px-2.5 py-1 text-xs font-bold text-white hover:bg-emerald-700">
                          Lanjutkan Pembayaran
                        </a>
                      <?php endif; ?>
                      <?php if (($mz['payment_status'] ?? '') === 'pending' && !empty($mz['order_id'])): ?>
                        <form method="POST" class="inline">
                          <input type="hidden" name="action" value="sync_payment">
                          <input type="hidden" name="kind" value="zakat">
                          <input type="hidden" name="order_id" value="<?= e_html($mz['order_id']) ?>">
                          <input type="hidden" name="redirect" value="/index.php?page=zakat&amp;tab=mine">
                          <button type="submit" class="rounded-lg border border-emerald-600 px-2.5 py-1 text-xs font-semibold text-emerald-700 hover:bg-emerald-50">
                            Cek Status
                          </button>
                        </form>
                        <form method="POST" class="inline" onsubmit="return confirm('Batalkan transaksi zakat ini?');">
                          <input type="hidden" name="action" value="cancel_payment">
                          <input type="hidden" name="kind" value="zakat">
                          <input type="hidden" name="order_id" value="<?= e_html($mz['order_id']) ?>">
                          <input type="hidden" name="redirect" value="/index.php?page=zakat&amp;tab=mine">
                          <button type="submit" class="rounded-lg border border-red-300 px-2.5 py-1 text-xs font-semibold text-red-700 hover:bg-red-50">
                            Batalkan
                          </button>
                        </form>
                      <?php endif; ?>
                      <?php if (!empty($mz['order_id'])): ?>
                        <a href="/invoice.php?type=zakat&amp;order_id=<?= urlencode($mz['order_id']) ?>" target="_blank"
                           class="rounded-lg border border-slate-300 px-2.5 py-1 text-xs font-semibold text-slate-700 hover:bg-slate-50">
                          Invoice PDF
                        </a>
                      <?php endif; ?>
                    </div>
                  </div>
                <?php endforeach; ?>
              </div>
            <?php endif; ?>
          </div>
        <?php else: ?>
          <div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
            <div class="lg:col-span-6 bg-white rounded-2xl border border-slate-200 shadow-sm p-6 space-y-4">
              <h3 class="font-bold text-slate-900 text-base">Kalkulator Zakat Maal (Syariat Islam / BAZNAS)</h3>
              <p class="text-xs text-slate-500">
                <strong>Nisab</strong> adalah batas minimal harta wajib zakat setara <strong>85 gram emas</strong> (kadar zakat 2,5%). Untuk zakat profesi, nisab dihitung per bulan (85 gr emas / 12).
              </p>
              <form method="POST" class="space-y-3">
                <input type="hidden" name="action" value="calc_zakat" />
                <div>
                  <label class="block text-xs font-semibold text-slate-700 mb-1">Jenis Zakat Maal</label>
                  <?php $curMtype = $zakatInput['maal_type'] ?? 'harta'; ?>
                  <select name="maal_type" class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm">
                    <option value="harta" <?= $curMtype === 'harta' ? 'selected' : '' ?>>Harta / Tabungan / Emas (Nisab Tahunan)</option>
                    <option value="perdagangan" <?= $curMtype === 'perdagangan' ? 'selected' : '' ?>>Perdagangan / Niaga (Nisab Tahunan)</option>
                    <option value="profesi" <?= $curMtype === 'profesi' ? 'selected' : '' ?>>Profesi / Penghasilan (Nisab Bulanan)</option>
                  </select>
                </div>
                <div>
                  <label class="block text-xs font-semibold text-slate-700 mb-1">Total Harta / Penghasilan (Rp)</label>
                  <input type="number" name="total_wealth" required min="0"
                         value="<?= e_html($zakatInput['total_wealth'] ?? '') ?>" placeholder="150000000"
                         class="w-full rounded-xl border border-slate-300 px-3.5 py-2.5 text-sm" />
                </div>
                <div class="grid grid-cols-2 gap-3">
                  <div>
                    <label class="block text-xs font-semibold text-slate-700 mb-1">Hutang Jatuh Tempo (Rp)</label>
                    <input type="number" name="debt" min="0" value="<?= e_html($zakatInput['debt'] ?? 0) ?>"
                           class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm" />
                  </div>
                  <div>
                    <label class="block text-xs font-semibold text-slate-700 mb-1">Harga Emas / Gram (Rp)</label>
                    <input type="number" name="gold_price_per_gram" min="100000" value="<?= e_html($zakatInput['gold_price_per_gram'] ?? 1500000) ?>"
                           class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm" />
                  </div>
                </div>
                <label class="flex items-center gap-2 text-xs text-slate-700">
                  <input type="checkbox" name="haul_fulfilled" value="1" <?= !isset($zakatInput['haul_fulfilled']) || !empty($zakatInput['haul_fulfilled']) ? 'checked' : '' ?> class="rounded border-slate-300 text-emerald-600" />
                  Sudah memenuhi Haul (dimiliki genap 1 tahun hijriah)
                </label>
                <button type="submit" class="w-full rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white text-xs font-bold py-2.5">
                  Hitung Zakat
                </button>
              </form>
              <?php if ($zakatResult): ?>
                <div class="rounded-xl bg-emerald-50 border border-emerald-200 p-4 text-xs space-y-1.5">
                  <div class="font-bold text-sm <?= !empty($zakatResult['is_wajib']) ? 'text-emerald-800' : 'text-amber-800' ?>">
                    <?= !empty($zakatResult['is_wajib']) ? 'Wajib Zakat (2,5%)' : 'Belum Wajib Zakat' ?>
                  </div>
                  <div>Harta Bersih: <strong><?= format_rupiah($zakatResult['net_wealth'] ?? 0) ?></strong></div>
                  <div>Nisab (85 gr emas): <strong><?= format_rupiah($zakatResult['nisab'] ?? 0) ?></strong></div>
                  <div class="font-bold text-base text-emerald-700 pt-1">Zakat yang Harus Dibayar: <?= format_rupiah($zakatResult['zakat_amount'] ?? 0) ?></div>
                  <?php if (!empty($zakatResult['explanation'])): ?>
                    <p class="text-[11px] text-slate-600 pt-1"><?= e_html($zakatResult['explanation']) ?></p>
                  <?php endif; ?>
                </div>
              <?php endif; ?>
            </div>

            <div class="lg:col-span-6 bg-white rounded-2xl border border-slate-200 shadow-sm p-6 space-y-4">
              <h3 class="font-bold text-slate-900 text-base">Bayar Zakat Maal</h3>
              <p class="text-xs text-slate-500">Salurkan zakat maal melalui Midtrans (Payment Gateway) atau tunai di masjid dan dapatkan invoice resmi.</p>
              <form method="POST" class="space-y-3">
                <input type="hidden" name="action" value="pay_zakat" />
                <input type="hidden" name="type" value="maal" />
                <input type="hidden" name="wealth_amount" value="<?= e_html($zakatResult['net_wealth'] ?? ($zakatInput['total_wealth'] ?? 0)) ?>" />
                <input type="hidden" name="nisab_amount" value="<?= e_html($zakatResult['nisab'] ?? 0) ?>" />
                <div>
                  <label class="block text-xs font-semibold text-slate-700 mb-1">Kategori Maal</label>
                  <select name="maal_category" class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm">
                    <option value="tabungan_kas">Tabungan &amp; Kas</option>
                    <option value="emas_perak">Emas &amp; Perak</option>
                    <option value="perdagangan">Perdagangan</option>
                    <option value="profesi">Profesi / Penghasilan</option>
                  </select>
                </div>
                <div>
                  <label class="block text-xs font-semibold text-slate-700 mb-1">Nominal Zakat (Rp)</label>
                  <input type="number" name="total_amount" required min="1000"
                         value="<?= e_html(!empty($zakatResult['zakat_amount']) ? $zakatResult['zakat_amount'] : '') ?>" placeholder="3750000"
                         class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm" />
                </div>
                <div>
                  <label class="block text-xs font-semibold text-slate-700 mb-1">Metode Pembayaran</label>
                  <select name="payment_method" class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm">
                    <option value="midtrans">Midtrans (Online)</option>
                    <option value="manual_cash">Tunai di Masjid</option>
                  </select>
                </div>
                <button type="submit" class="w-full rounded-xl bg-emerald-700 hover:bg-emerald-800 text-white text-xs font-bold py-2.5">
                  <?= $user ? 'Bayar Zakat Maal & Buat Invoice' : 'Masuk untuk Membayar' ?>
                </button>
              </form>
            </div>
          </div>
        <?php endif; ?>

        <?php if ($ztab !== 'asnaf' && !empty($zakatDists)): ?>
          <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-6 space-y-4">
            <div class="flex items-center justify-between gap-2">
              <h3 class="font-bold text-slate-900 text-base">Bukti Penyaluran Zakat ke Mustahik</h3>
              <a href="/index.php?page=zakat&tab=asnaf" class="text-xs font-bold text-emerald-700 hover:underline">Lihat 8 Asnaf &amp; Detail →</a>
            </div>
            <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4">
              <?php foreach (array_slice($zakatDists, 0, 6) as $zd): ?>
                <div class="rounded-xl border border-slate-200 p-4 space-y-2">
                  <div class="flex justify-between items-start gap-2">
                    <div>
                      <div class="font-bold text-sm text-slate-900"><?= e_html($zd['recipient_name'] ?? ($zd['mustahik_name'] ?? '-')) ?></div>
                      <div class="text-xs text-slate-500">Asnaf: <span class="font-semibold uppercase"><?= e_html($zd['asnaf_category'] ?? '-') ?></span> • <?= e_html($zd['distributed_at'] ?? '-') ?></div>
                    </div>
                    <span class="rounded-full bg-emerald-50 px-2.5 py-0.5 text-xs font-bold text-emerald-700"><?= format_rupiah($zd['amount'] ?? 0) ?></span>
                  </div>
                  <?php if (!empty($zd['notes'])): ?>
                    <p class="text-xs text-slate-600"><?= e_html($zd['notes']) ?></p>
                  <?php endif; ?>
                  <?php if (!empty($zd['documentation_url'])): ?>
                    <?php $zDocUrlCard = storage_url($zd['documentation_url']); ?>
                    <a href="<?= e_html($zDocUrlCard) ?>" target="_blank" class="block pt-1">
                      <img src="<?= e_html($zDocUrlCard) ?>" alt="Bukti Penyaluran Zakat" class="w-full h-40 object-cover rounded-lg border border-slate-200 hover:opacity-95 transition" />
                    </a>
                  <?php endif; ?>
                </div>
              <?php endforeach; ?>
            </div>
          </div>
        <?php endif; ?>

      <?php elseif ($page === 'services' || $page === 'bansos'): ?>
        <?php if (!empty($socialPrograms)): ?>
          <?php
            $spBadges = [
              'active' => ['label' => 'Aktif', 'cls' => 'bg-emerald-50 text-emerald-700', 'card' => 'bg-white'],
              'in_progress' => ['label' => 'Diproses', 'cls' => 'bg-amber-50 text-amber-700', 'card' => 'bg-white'],
              'pending' => ['label' => 'Menunggu', 'cls' => 'bg-blue-50 text-blue-700', 'card' => 'bg-white'],
              'completed' => ['label' => 'Selesai', 'cls' => 'bg-slate-200 text-slate-700', 'card' => 'bg-slate-50 opacity-60'],
              'cancelled' => ['label' => 'Dibatalkan', 'cls' => 'bg-red-50 text-red-700', 'card' => 'bg-slate-50 opacity-60'],
            ];
          ?>
          <div class="grid grid-cols-1 md:grid-cols-3 gap-4 mb-6">
            <?php foreach ($socialPrograms as $sp): ?>
              <?php
                $st = strtolower($sp['status'] ?? 'active');
                $sb = $spBadges[$st] ?? ['label' => $st, 'cls' => 'bg-slate-100 text-slate-700', 'card' => 'bg-white'];
              ?>
              <div class="rounded-2xl border border-slate-200 p-5 space-y-1.5 <?= $sb['card'] ?>">
                <span class="rounded-full px-2.5 py-0.5 text-[11px] font-bold <?= $sb['cls'] ?>"><?= e_html($sb['label']) ?></span>
                <h3 class="font-bold text-slate-900 text-sm"><?= e_html($sp['title'] ?? ($sp['name'] ?? 'Program Sosial')) ?></h3>
                <p class="text-xs text-slate-500"><?= e_html($sp['description'] ?? '') ?></p>
              </div>
            <?php endforeach; ?>
          </div>
        <?php endif; ?>
        <?php if ($user && !empty($mySocialApps)): ?>
          <?php
            $appBadges = [
              'pending' => ['label' => 'Menunggu', 'cls' => 'bg-amber-50 text-amber-700', 'row' => ''],
              'in_progress' => ['label' => 'Diproses', 'cls' => 'bg-blue-50 text-blue-700', 'row' => ''],
              'approved' => ['label' => 'Disetujui', 'cls' => 'bg-emerald-50 text-emerald-700', 'row' => ''],
              'completed' => ['label' => 'Selesai', 'cls' => 'bg-slate-200 text-slate-700', 'row' => 'opacity-60'],
              'rejected' => ['label' => 'Ditolak', 'cls' => 'bg-red-50 text-red-600', 'row' => 'opacity-60'],
            ];
          ?>
          <div class="bg-white rounded-2xl border border-slate-200 p-5 mb-6">
            <h3 class="font-bold text-slate-900 text-sm mb-3">Pengajuan Bantuan Saya</h3>
            <div class="divide-y divide-slate-100 text-xs">
              <?php foreach ($mySocialApps as $msa): ?>
                <?php
                  $ast = strtolower($msa['status'] ?? 'pending');
                  $ab = $appBadges[$ast] ?? ['label' => $ast, 'cls' => 'bg-slate-100 text-slate-700', 'row' => ''];
                ?>
                <div class="py-2.5 flex flex-wrap justify-between items-start gap-2 <?= $ab['row'] ?>">
                  <div>
                    <div class="font-semibold text-slate-800"><?= e_html($msa['reason'] ?? 'Pengajuan') ?> (<?= format_rupiah($msa['requested_amount'] ?? 0) ?>)</div>
                    <?php if (!empty($msa['notes'])): ?>
                      <div class="mt-1 rounded bg-emerald-50 border border-emerald-200 px-2 py-1 text-[11px] text-emerald-800">
                        <strong>Pesan Admin:</strong> <?= e_html($msa['notes']) ?>
                      </div>
                    <?php endif; ?>
                  </div>
                  <span class="rounded-full px-2.5 py-0.5 font-bold <?= $ab['cls'] ?>">
                    <?= e_html($ab['label']) ?>
                  </span>
                </div>
              <?php endforeach; ?>
            </div>
          </div>
        <?php endif; ?>
        <div class="max-w-xl bg-white rounded-2xl border border-slate-200 shadow-sm p-6 space-y-4">
          <h3 class="font-bold text-slate-900 text-base">Ajukan Bantuan Sosial</h3>
          <form method="POST" class="space-y-3">
            <input type="hidden" name="action" value="apply_social" />
            <div>
              <label class="block text-xs font-semibold text-slate-700 mb-1">Program Sosial</label>
              <select name="program_id" required class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm">
                <?php foreach ($socialPrograms as $sp): ?>
                  <option value="<?= (int) ($sp['id'] ?? 0) ?>"><?= e_html($sp['title'] ?? ($sp['name'] ?? 'Program')) ?></option>
                <?php endforeach; ?>
              </select>
            </div>
            <div>
              <label class="block text-xs font-semibold text-slate-700 mb-1">Alasan / Kebutuhan</label>
              <textarea name="reason" rows="2" required class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm"></textarea>
            </div>
            <div>
              <label class="block text-xs font-semibold text-slate-700 mb-1">Nominal Diajukan (Rp)</label>
              <input type="number" name="requested_amount" min="0" value="0" class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm" />
            </div>
            <button type="submit" class="w-full rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white text-xs font-bold py-2.5">
              <?= $user ? 'Kirim Pengajuan' : 'Masuk untuk Mengajukan' ?>
            </button>
          </form>
        </div>

      <?php elseif ($page === 'reports'): ?>
        <div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
          <div class="lg:col-span-5 bg-white rounded-2xl border border-slate-200 shadow-sm p-6 space-y-4 h-fit">
            <h3 class="font-bold text-slate-900 text-base">Lapor Kerusakan Fasilitas</h3>
            <p class="text-xs text-slate-500">Laporkan kerusakan fasilitas masjid beserta foto kondisi awal (Before) agar segera ditindaklanjuti.</p>
            <form method="POST" enctype="multipart/form-data" class="space-y-3">
              <input type="hidden" name="action" value="create_facility_report" />
              <div>
                <label class="block text-xs font-semibold text-slate-700 mb-1">Judul Masalah</label>
                <input type="text" name="title" required placeholder="Contoh: AC Ruang Utama Mati" class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm" />
              </div>
              <div class="grid grid-cols-2 gap-2">
                <div>
                  <label class="block text-xs font-semibold text-slate-700 mb-1">Lokasi</label>
                  <input type="text" name="location" required placeholder="Lantai 1" class="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
                </div>
                <div>
                  <label class="block text-xs font-semibold text-slate-700 mb-1">Kondisi</label>
                  <select name="condition" class="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm">
                    <option value="needs_repair">Perlu Perbaikan</option>
                    <option value="damaged">Rusak Berat</option>
                    <option value="fair">Kurang Baik</option>
                  </select>
                </div>
              </div>
              <div>
                <label class="block text-xs font-semibold text-slate-700 mb-1">Detail Kerusakan</label>
                <textarea name="description" rows="3" required class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm"></textarea>
              </div>
              <div>
                <label class="block text-xs font-semibold text-slate-700 mb-1">Foto Kondisi Awal (Before)</label>
                <input type="file" name="before_photo" accept="image/*" class="w-full text-xs text-slate-500" />
              </div>
              <button type="submit" class="w-full rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white text-xs font-bold py-2.5">
                <?= $user ? 'Kirim Laporan' : 'Masuk untuk Melapor' ?>
              </button>
            </form>
          </div>

          <div class="lg:col-span-7 bg-white rounded-2xl border border-slate-200 shadow-sm p-6 space-y-4">
            <h3 class="font-bold text-slate-900 text-base">Riwayat Laporan &amp; Pesan Super Admin</h3>
            <?php if (!$user): ?>
              <p class="text-sm text-slate-500">Silakan <a href="/login.php" class="text-emerald-700 font-bold underline">masuk</a> untuk memantau status laporan Anda.</p>
            <?php elseif (empty($myReports)): ?>
              <p class="text-sm text-slate-400">Belum ada laporan fasilitas yang Anda kirim.</p>
            <?php else: ?>
              <?php
                $repLabels = [
                  'open' => ['label' => 'Menunggu', 'cls' => 'bg-slate-100 text-slate-700', 'card' => ''],
                  'acknowledged' => ['label' => 'Diterima', 'cls' => 'bg-blue-50 text-blue-700', 'card' => ''],
                  'in_progress' => ['label' => 'Dikerjakan', 'cls' => 'bg-amber-50 text-amber-700', 'card' => ''],
                  'resolved' => ['label' => 'Selesai', 'cls' => 'bg-emerald-50 text-emerald-700', 'card' => 'opacity-65 bg-slate-50'],
                ];
              ?>
              <div class="space-y-3">
                <?php foreach ($myReports as $rep): ?>
                  <?php $rm = $repLabels[$rep['status'] ?? 'open'] ?? $repLabels['open']; ?>
                  <div class="rounded-xl border border-slate-200 p-4 space-y-2 <?= $rm['card'] ?>">
                    <div class="flex items-center justify-between gap-2">
                      <div class="font-bold text-sm text-slate-900"><?= e_html($rep['title'] ?? '-') ?></div>
                      <span class="rounded-full px-2.5 py-0.5 text-[11px] font-bold <?= $rm['cls'] ?>"><?= e_html($rm['label']) ?></span>
                    </div>
                    <div class="text-xs text-slate-500">Lokasi: <?= e_html($rep['location'] ?? '-') ?></div>
                    <p class="text-xs text-slate-600"><?= e_html($rep['description'] ?? '') ?></p>
                    <?php if (!empty($rep['notes'])): ?>
                      <div class="rounded-lg bg-emerald-50 border border-emerald-200 px-3 py-2 text-xs text-emerald-900">
                        <strong>Pesan Pengurus / Super Admin:</strong> <?= e_html($rep['notes']) ?>
                      </div>
                    <?php else: ?>
                      <div class="rounded-lg bg-slate-50 border border-slate-200 px-3 py-1.5 text-[11px] text-slate-500">
                        Belum ada pesan balasan dari pengurus masjid.
                      </div>
                    <?php endif; ?>
                    <?php if (!empty($rep['image_path']) || !empty($rep['after_image_path'])): ?>
                      <div class="grid grid-cols-2 gap-2 pt-1">
                        <?php if (!empty($rep['image_path'])): ?>
                          <?php $beforeUrl = storage_url($rep['image_path']); ?>
                          <div>
                            <div class="text-[10px] font-bold text-slate-500 uppercase mb-1">Foto Before</div>
                            <a href="<?= e_html($beforeUrl) ?>" target="_blank" class="block">
                              <img src="<?= e_html($beforeUrl) ?>" alt="Foto Before" class="w-full h-32 object-cover rounded-lg border border-slate-200 hover:opacity-95 transition" />
                            </a>
                          </div>
                        <?php endif; ?>
                        <?php if (!empty($rep['after_image_path'])): ?>
                          <?php $afterUrl = storage_url($rep['after_image_path']); ?>
                          <div>
                            <div class="text-[10px] font-bold text-emerald-700 uppercase mb-1">Foto After (Selesai)</div>
                            <a href="<?= e_html($afterUrl) ?>" target="_blank" class="block">
                              <img src="<?= e_html($afterUrl) ?>" alt="Foto After" class="w-full h-32 object-cover rounded-lg border border-emerald-200 hover:opacity-95 transition" />
                            </a>
                          </div>
                        <?php endif; ?>
                      </div>
                    <?php endif; ?>
                  </div>
                <?php endforeach; ?>
              </div>
            <?php endif; ?>
          </div>
        </div>

      <?php elseif ($page === 'profile' && $user): ?>
        <div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
          <!-- Edit Profil -->
          <div class="lg:col-span-6 bg-white rounded-2xl border border-slate-200 shadow-sm p-6 space-y-5">
            <div class="flex items-center gap-4 border-b border-slate-100 pb-4">
              <?php if (!empty($user['avatar'])): ?>
                <img src="<?= e_html($user['avatar']) ?>" alt="Avatar" class="w-16 h-16 rounded-full object-cover ring-2 ring-emerald-200" />
              <?php else: ?>
                <div class="w-16 h-16 rounded-full bg-emerald-700 text-white flex items-center justify-center text-2xl font-bold">
                  <?= e_html(strtoupper(substr($user['name'] ?? 'U', 0, 1))) ?>
                </div>
              <?php endif; ?>
              <div>
                <h2 class="text-lg font-bold text-slate-900"><?= e_html($user['name'] ?? '-') ?></h2>
                <p class="text-sm text-slate-500"><?= e_html($user['email'] ?? '-') ?></p>
                <span class="inline-block mt-1 rounded-full bg-emerald-50 px-2.5 py-0.5 text-xs font-semibold text-emerald-700 capitalize">
                  <?= e_html(str_replace('_', ' ', $role)) ?>
                </span>
              </div>
            </div>

            <form method="POST" enctype="multipart/form-data" class="space-y-4">
              <input type="hidden" name="action" value="update_profile" />
              <div class="rounded-xl bg-slate-50 border border-slate-200 p-3.5 space-y-2.5">
                <label class="block text-xs font-semibold text-slate-700">Ubah Foto Profil (Upload File atau Pilih Avatar)</label>
                <input type="file" name="photo" accept="image/*" class="block w-full text-xs text-slate-600 file:mr-3 file:py-1.5 file:px-3 file:rounded-lg file:border-0 file:text-xs file:font-semibold file:bg-emerald-50 file:text-emerald-700 hover:file:bg-emerald-100" />
                <div class="flex items-center gap-2 pt-1">
                  <span class="text-[11px] text-slate-500">Preset:</span>
                  <?php
                    $presets = [
                      'Ustadz' => 'https://api.dicebear.com/7.x/bottts/png?seed=UstadzBGC',
                      'Ikhwan' => 'https://api.dicebear.com/7.x/bottts/png?seed=IkhwanBGC',
                      'Akhwat' => 'https://api.dicebear.com/7.x/bottts/png?seed=AkhwatBGC',
                      'Pemuda' => 'https://api.dicebear.com/7.x/bottts/png?seed=PemudaBGC',
                    ];
                    foreach ($presets as $pLabel => $pUrl):
                  ?>
                    <label class="cursor-pointer inline-flex items-center gap-1 rounded-lg border border-slate-200 bg-white px-2 py-1 text-[11px] hover:border-emerald-400">
                      <input type="radio" name="avatar_preset" value="<?= e_html($pUrl) ?>" class="accent-emerald-600" />
                      <span><?= $pLabel ?></span>
                    </label>
                  <?php endforeach; ?>
                </div>
              </div>
              <div>
                <label class="block text-xs font-semibold text-slate-700 mb-1">Nama Lengkap</label>
                <input type="text" name="name" required value="<?= e_html($user['name'] ?? '') ?>"
                       class="w-full rounded-xl border border-slate-300 px-3.5 py-2.5 text-sm focus:border-emerald-600 outline-none" />
              </div>
              <div>
                <label class="block text-xs font-semibold text-slate-700 mb-1">No. WhatsApp / HP</label>
                <input type="text" name="phone" value="<?= e_html($user['phone'] ?? '') ?>"
                       class="w-full rounded-xl border border-slate-300 px-3.5 py-2.5 text-sm focus:border-emerald-600 outline-none" />
              </div>
              <div>
                <label class="block text-xs font-semibold text-slate-700 mb-1">Alamat Domisili</label>
                <textarea name="address" rows="2" class="w-full rounded-xl border border-slate-300 px-3.5 py-2.5 text-sm focus:border-emerald-600 outline-none"><?= e_html($user['address'] ?? '') ?></textarea>
              </div>
              <div class="flex flex-wrap items-center gap-3 pt-1">
                <button type="submit"
                        class="rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white text-sm font-bold px-5 py-2.5 transition">
                  Simpan Perubahan
                </button>
                <?php if ($canAccessPanel): ?>
                  <a href="/panel.php"
                     class="rounded-xl bg-amber-500 hover:bg-amber-600 text-white text-sm font-bold px-5 py-2.5 transition">
                    Buka Panel Kelola
                  </a>
                <?php endif; ?>
              </div>
            </form>
          </div>

          <!-- Aktivitas Saya -->
          <div class="lg:col-span-6 space-y-6">
            <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-6">
              <h3 class="font-bold text-slate-900 mb-3">Kegiatan Yang Diikuti</h3>
              <?php if (empty($myEvents)): ?>
                <p class="text-xs text-slate-400">Anda belum mendaftar kegiatan apa pun.</p>
              <?php else: ?>
                <ul class="divide-y divide-slate-100 text-sm">
                  <?php foreach ($myEvents as $me): ?>
                    <?php $isEvDone = ($me['effective_status'] ?? ($me['status'] ?? '')) === 'completed'; ?>
                    <li class="py-2 flex justify-between <?= $isEvDone ? 'opacity-60' : '' ?>">
                      <span class="font-medium text-slate-800"><?= e_html($me['title'] ?? ($me['event_title'] ?? 'Kegiatan')) ?></span>
                      <span class="text-xs font-semibold <?= $isEvDone ? 'text-slate-500' : 'text-emerald-700' ?>">
                        <?= $isEvDone ? 'Selesai' : e_html($me['status'] ?? 'Terdaftar') ?>
                      </span>
                    </li>
                  <?php endforeach; ?>
                </ul>
              <?php endif; ?>
            </div>

            <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-6">
              <h3 class="font-bold text-slate-900 mb-3">Riwayat Donasi Saya</h3>
              <?php if (empty($myDonations)): ?>
                <p class="text-xs text-slate-400">Belum ada riwayat donasi.</p>
              <?php else: ?>
                <ul class="divide-y divide-slate-100 text-sm">
                  <?php foreach ($myDonations as $md): ?>
                    <li class="py-2.5 flex flex-wrap items-center justify-between gap-2">
                      <div>
                        <span class="font-medium text-slate-800"><?= e_html($md['campaign_title'] ?? 'Donasi') ?></span>
                        <span class="ml-2 text-xs text-slate-400"><?= e_html($md['payment_status'] ?? 'pending') ?></span>
                      </div>
                      <div class="flex flex-wrap items-center gap-2">
                        <span class="font-bold text-emerald-700"><?= format_rupiah($md['amount'] ?? 0) ?></span>
                        <?php if (($md['payment_status'] ?? '') === 'pending' && !empty($md['payment_url']) && strpos($md['payment_url'], 'http') === 0): ?>
                          <a href="<?= e_html($md['payment_url']) ?>"
                             class="rounded-lg bg-emerald-600 px-2.5 py-1 text-[11px] font-bold text-white hover:bg-emerald-700">
                            Lanjutkan Pembayaran
                          </a>
                        <?php endif; ?>
                        <?php if (($md['payment_status'] ?? '') === 'pending' && !empty($md['midtrans_order_id'])): ?>
                          <form method="POST" class="inline">
                            <input type="hidden" name="action" value="sync_payment">
                            <input type="hidden" name="kind" value="donation">
                            <input type="hidden" name="order_id" value="<?= e_html($md['midtrans_order_id']) ?>">
                            <input type="hidden" name="redirect" value="/index.php?page=profile">
                            <button type="submit" class="rounded-lg border border-emerald-600 px-2.5 py-1 text-[11px] font-semibold text-emerald-700 hover:bg-emerald-50">
                              Cek Status
                            </button>
                          </form>
                          <form method="POST" class="inline" onsubmit="return confirm('Batalkan transaksi donasi ini?');">
                            <input type="hidden" name="action" value="cancel_payment">
                            <input type="hidden" name="kind" value="donation">
                            <input type="hidden" name="order_id" value="<?= e_html($md['midtrans_order_id']) ?>">
                            <input type="hidden" name="redirect" value="/index.php?page=profile">
                            <button type="submit" class="rounded-lg border border-red-300 px-2.5 py-1 text-[11px] font-semibold text-red-700 hover:bg-red-50">
                              Batalkan
                            </button>
                          </form>
                        <?php endif; ?>
                        <?php if (!empty($md['midtrans_order_id'])): ?>
                          <a href="/invoice.php?type=donation&amp;order_id=<?= urlencode($md['midtrans_order_id']) ?>" target="_blank"
                             class="rounded-lg border border-slate-300 px-2.5 py-1 text-[11px] font-semibold text-slate-700 hover:bg-slate-50">
                            Invoice PDF
                          </a>
                        <?php endif; ?>
                      </div>
                    </li>
                  <?php endforeach; ?>
                </ul>
              <?php endif; ?>
            </div>

            <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-6">
              <h3 class="font-bold text-slate-900 mb-3">Riwayat Qurban Saya</h3>
              <?php if (empty($myQurban)): ?>
                <p class="text-xs text-slate-400">Belum ada riwayat pendaftaran qurban.</p>
              <?php else: ?>
                <ul class="divide-y divide-slate-100 text-sm">
                  <?php foreach ($myQurban as $mq): ?>
                    <li class="py-2.5 flex flex-wrap items-center justify-between gap-2">
                      <div>
                        <span class="font-medium text-slate-800"><?= e_html($mq['package_name'] ?? 'Paket Qurban') ?></span>
                        <span class="text-xs text-slate-500"> (<?= (int) ($mq['shares_count'] ?? 1) ?> bagian)</span>
                        <span class="ml-2 text-xs font-semibold <?= ($mq['payment_status'] ?? '') === 'paid' ? 'text-emerald-600' : 'text-amber-600' ?>"><?= e_html($mq['payment_status'] ?? 'pending') ?></span>
                      </div>
                      <div class="flex flex-wrap items-center gap-2">
                        <span class="font-bold text-emerald-700"><?= format_rupiah($mq['total_amount'] ?? 0) ?></span>
                        <?php if (!empty($mq['order_id'])): ?>
                          <a href="/invoice.php?type=qurban&amp;order_id=<?= urlencode($mq['order_id']) ?>" target="_blank"
                             class="rounded-lg border border-slate-300 px-2.5 py-1 text-[11px] font-semibold text-slate-700 hover:bg-slate-50">
                            Invoice PDF
                          </a>
                        <?php endif; ?>
                      </div>
                    </li>
                  <?php endforeach; ?>
                </ul>
              <?php endif; ?>
            </div>

            <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-6">
              <h3 class="font-bold text-slate-900 mb-3">Riwayat Zakat Saya</h3>
              <?php if (empty($myZakat)): ?>
                <p class="text-xs text-slate-400">Belum ada riwayat pembayaran zakat.</p>
              <?php else: ?>
                <ul class="divide-y divide-slate-100 text-sm">
                  <?php foreach ($myZakat as $mz): ?>
                    <li class="py-2.5 flex flex-wrap items-center justify-between gap-2">
                      <div>
                        <span class="font-medium text-slate-800 uppercase">Zakat <?= e_html($mz['type'] ?? 'fitrah') ?></span>
                        <span class="ml-2 text-xs font-semibold <?= ($mz['payment_status'] ?? '') === 'paid' ? 'text-emerald-600' : 'text-amber-600' ?>"><?= e_html($mz['payment_status'] ?? 'pending') ?></span>
                      </div>
                      <div class="flex flex-wrap items-center gap-2">
                        <span class="font-bold text-emerald-700">
                          <?= (float) ($mz['total_rice_kg'] ?? 0) > 0 && (float) ($mz['total_amount'] ?? 0) <= 0 ? (number_format((float) $mz['total_rice_kg'], 1) . ' kg beras') : format_rupiah($mz['total_amount'] ?? 0) ?>
                        </span>
                        <?php if (!empty($mz['order_id'])): ?>
                          <a href="/invoice.php?type=zakat&amp;order_id=<?= urlencode($mz['order_id']) ?>" target="_blank"
                             class="rounded-lg border border-slate-300 px-2.5 py-1 text-[11px] font-semibold text-slate-700 hover:bg-slate-50">
                            Invoice PDF
                          </a>
                        <?php endif; ?>
                      </div>
                    </li>
                  <?php endforeach; ?>
                </ul>
              <?php endif; ?>
            </div>

            <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-6">
              <h3 class="font-bold text-slate-900 mb-3">Riwayat Pengajuan Bansos Saya</h3>
              <?php if (empty($mySocialApps)): ?>
                <p class="text-xs text-slate-400">Belum ada pengajuan bantuan sosial.</p>
              <?php else: ?>
                <?php
                  $bsLabels = [
                    'pending' => ['label' => 'Menunggu', 'cls' => 'bg-amber-50 text-amber-700'],
                    'approved' => ['label' => 'Disetujui', 'cls' => 'bg-emerald-50 text-emerald-700'],
                    'completed' => ['label' => 'Selesai', 'cls' => 'bg-emerald-50 text-emerald-700'],
                    'distributed' => ['label' => 'Tersalurkan', 'cls' => 'bg-emerald-50 text-emerald-700'],
                    'rejected' => ['label' => 'Ditolak', 'cls' => 'bg-red-50 text-red-700'],
                  ];
                ?>
                <div class="divide-y divide-slate-100 text-sm">
                  <?php foreach ($mySocialApps as $bs): ?>
                    <?php $bm = $bsLabels[strtolower($bs['status'] ?? 'pending')] ?? $bsLabels['pending']; ?>
                    <div class="py-2.5 space-y-1">
                      <div class="flex flex-wrap items-center justify-between gap-2">
                        <span class="font-medium text-slate-800"><?= e_html($bs['program_name'] ?? 'Program Sosial') ?></span>
                        <div class="flex items-center gap-2">
                          <span class="font-bold text-emerald-700"><?= format_rupiah($bs['requested_amount'] ?? 0) ?></span>
                          <span class="rounded-full px-2 py-0.5 text-[11px] font-semibold <?= $bm['cls'] ?>"><?= e_html($bm['label']) ?></span>
                        </div>
                      </div>
                      <?php if (!empty($bs['notes'])): ?>
                        <div class="text-xs text-slate-600 bg-slate-50 border border-slate-200 rounded-lg px-2.5 py-1.5">
                          <?= e_html($bs['notes']) ?>
                        </div>
                      <?php endif; ?>
                    </div>
                  <?php endforeach; ?>
                </div>
              <?php endif; ?>
            </div>

            <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-6">
              <h3 class="font-bold text-slate-900 mb-3">Laporan Fasilitas Saya</h3>
              <?php if (empty($myReports)): ?>
                <p class="text-xs text-slate-400">Belum ada laporan fasilitas yang Anda kirim.</p>
              <?php else: ?>
                <?php
                  $repLabels = [
                    'open' => ['label' => 'Menunggu', 'cls' => 'bg-slate-100 text-slate-700'],
                    'acknowledged' => ['label' => 'Diterima', 'cls' => 'bg-blue-50 text-blue-700'],
                    'in_progress' => ['label' => 'Dikerjakan', 'cls' => 'bg-amber-50 text-amber-700'],
                    'resolved' => ['label' => 'Selesai', 'cls' => 'bg-emerald-50 text-emerald-700'],
                  ];
                ?>
                <div class="divide-y divide-slate-100 text-sm">
                  <?php foreach ($myReports as $rep): ?>
                    <?php $rm = $repLabels[$rep['status'] ?? 'open'] ?? $repLabels['open']; ?>
                    <div class="py-3 space-y-2">
                      <div class="flex items-center justify-between gap-2">
                        <div>
                          <span class="font-semibold text-slate-800"><?= e_html($rep['title'] ?? '-') ?></span>
                          <?php if (!empty($rep['location'])): ?>
                            <div class="text-xs text-slate-500">Lokasi: <?= e_html($rep['location']) ?></div>
                          <?php endif; ?>
                        </div>
                        <span class="rounded-full px-2 py-0.5 text-[11px] font-semibold <?= $rm['cls'] ?>"><?= e_html($rm['label']) ?></span>
                      </div>
                      <?php if (!empty($rep['notes'])): ?>
                        <div class="text-xs text-emerald-800 bg-emerald-50 border border-emerald-200 rounded-lg px-2.5 py-1.5">
                          <strong>Pesan Super Admin:</strong> <?= e_html($rep['notes']) ?>
                        </div>
                      <?php endif; ?>
                      <?php if (!empty($rep['image_path']) || !empty($rep['after_image_path'])): ?>
                        <div class="grid grid-cols-2 gap-2 pt-1">
                          <?php if (!empty($rep['image_path'])): ?>
                            <?php $pBeforeUrl = storage_url($rep['image_path']); ?>
                            <div>
                              <div class="text-[10px] font-bold text-slate-500 uppercase mb-1">Foto Before</div>
                              <a href="<?= e_html($pBeforeUrl) ?>" target="_blank" class="block">
                                <img src="<?= e_html($pBeforeUrl) ?>" alt="Foto Before" class="w-full h-24 object-cover rounded-lg border border-slate-200" />
                              </a>
                            </div>
                          <?php endif; ?>
                          <?php if (!empty($rep['after_image_path'])): ?>
                            <?php $pAfterUrl = storage_url($rep['after_image_path']); ?>
                            <div>
                              <div class="text-[10px] font-bold text-emerald-700 uppercase mb-1">Foto After</div>
                              <a href="<?= e_html($pAfterUrl) ?>" target="_blank" class="block">
                                <img src="<?= e_html($pAfterUrl) ?>" alt="Foto After" class="w-full h-24 object-cover rounded-lg border border-emerald-200" />
                              </a>
                            </div>
                          <?php endif; ?>
                        </div>
                      <?php endif; ?>
                    </div>
                  <?php endforeach; ?>
                </div>
              <?php endif; ?>
            </div>
          </div>
        </div>
      <?php endif; ?>
    </main>
  <?php endif; ?>

  <!-- Professional Footer -->
  <footer class="border-t border-slate-200 bg-slate-50 mt-14">
    <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-10 grid grid-cols-1 md:grid-cols-3 gap-8">
      <div class="space-y-3">
        <div class="flex items-center gap-2.5">
          <img src="/logo.png" alt="Logo Masjid BGC" class="w-8 h-8 rounded-lg object-contain" />
          <span class="text-base font-extrabold text-slate-900">Masjid Bukit Gading Cisoka</span>
        </div>
        <p class="text-xs text-slate-500 leading-relaxed">
          Perumahan Bukit Gading Cisoka, Kab. Tangerang, Banten. Pusat ibadah, pendidikan, dan pemberdayaan sosial jamaah.
        </p>
      </div>

      <div class="space-y-2">
        <div class="text-xs font-bold uppercase tracking-wider text-slate-700">Layanan</div>
        <div class="grid grid-cols-2 gap-1.5 text-xs text-slate-600">
          <a href="/index.php?page=announcements" class="hover:text-emerald-700">Warta Masjid</a>
          <a href="/index.php?page=events" class="hover:text-emerald-700">Jadwal Kajian</a>
          <a href="/index.php?page=donations" class="hover:text-emerald-700">Program Donasi</a>
          <a href="/index.php?page=finance" class="hover:text-emerald-700">Transparansi Kas</a>
        </div>
      </div>

      <div class="space-y-2.5">
        <div class="text-xs font-bold uppercase tracking-wider text-slate-700">Aplikasi Mobile</div>
        <p class="text-xs text-slate-500">Unduh aplikasi resmi Android untuk akses notifikasi kajian dan layanan jamaah.</p>
        <a href="/MasjidBGC.apk" download
           class="inline-flex items-center gap-1.5 rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white text-xs font-bold px-4 py-2 transition">
          <?= $downloadArrowSvg ?>
          <span>Download APK Android</span>
        </a>
      </div>
    </div>
    <div class="border-t border-slate-200/80 py-4 text-center text-xs text-slate-500">
      &copy; 2026 Masjid Bukit Gading Cisoka. Seluruh hak cipta dilindungi.
    </div>
  </footer>
  <!-- Modal Jadwal Salat Lengkap (Spring Enter + Exit Animation) -->
  <div id="prayerScheduleModal" class="fixed inset-0 z-50 hidden items-center justify-center bg-black/45 backdrop-blur-[2px] p-4" role="dialog" aria-modal="true" aria-labelledby="prayerModalTitle">
    <div id="prayerScheduleDialog" class="prayer-modal-enter w-full max-w-md rounded-3xl bg-white p-6 shadow-2xl ring-1 ring-emerald-100">
      <div class="flex items-center justify-between gap-3 pb-4 border-b border-slate-100">
        <div class="flex items-center gap-3">
          <div class="w-10 h-10 rounded-xl bg-emerald-50 border border-emerald-100 flex items-center justify-center text-[#14532D]">
            <svg class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"><circle cx="12" cy="12" r="9"/><path stroke-linecap="round" stroke-linejoin="round" d="M12 7v5l3 2"/></svg>
          </div>
          <div>
            <h3 id="prayerModalTitle" class="font-extrabold text-slate-900 text-base">Jadwal Salat Hari Ini</h3>
            <p class="text-xs text-slate-500">Masjid Bukit Gading Cisoka • Tangerang (WIB)</p>
          </div>
        </div>
        <button type="button" onclick="window.closePrayerScheduleModal && window.closePrayerScheduleModal()" class="rounded-xl p-1.5 text-slate-400 hover:bg-slate-100 hover:text-slate-700 transition" aria-label="Tutup">
          <svg class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M6 18L18 6M6 6l12 12"/></svg>
        </button>
      </div>
      <div id="prayerScheduleList" class="mt-4 space-y-2"></div>
    </div>
  </div>

  <script>
    (function () {
      const prefersReducedMotion = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

      // 1. Lenis Smooth Scroll (otomatis nonaktif bila prefers-reduced-motion aktif)
      let lenisInstance = null;
      window.addEventListener('DOMContentLoaded', () => {
        if (!prefersReducedMotion && window.Lenis) {
          lenisInstance = new window.Lenis({
            duration: 1.08,
            easing: (t) => Math.min(1, 1.001 - Math.pow(2, -10 * t)),
            smoothWheel: true,
          });
          function raf(time) {
            lenisInstance.raf(time);
            requestAnimationFrame(raf);
          }
          requestAnimationFrame(raf);
        }
      });

      // 2. Perhitungan Jadwal Salat Kemenag RI (Cisoka, Tangerang: -6.2640, 106.4240, UTC+7)
      function computeCisokaPrayerDay(dateObj) {
        const lat = -6.2640, lng = 106.4240, tz = 7.0;
        const startOfYear = new Date(dateObj.getFullYear(), 0, 1);
        const dayOfYear = Math.floor((new Date(dateObj.getFullYear(), dateObj.getMonth(), dateObj.getDate()) - startOfYear) / 86400000) + 1;
        const gamma = (2 * Math.PI / 365) * (dayOfYear - 1);
        const eqTime = 229.18 * (0.000075 + 0.001868 * Math.cos(gamma) - 0.032077 * Math.sin(gamma) - 0.014615 * Math.cos(2 * gamma) - 0.040849 * Math.sin(2 * gamma));
        const decl = 0.006918 - 0.399912 * Math.cos(gamma) + 0.070257 * Math.sin(gamma) - 0.006758 * Math.cos(2 * gamma) + 0.000907 * Math.sin(2 * gamma) - 0.002697 * Math.cos(3 * gamma) + 0.00148 * Math.sin(3 * gamma);
        const latRad = lat * Math.PI / 180;
        const noonH = 12 + tz - (lng / 15) - (eqTime / 60);

        function ha(altDeg) {
          const altRad = altDeg * Math.PI / 180;
          const c = (Math.sin(altRad) - Math.sin(latRad) * Math.sin(decl)) / (Math.cos(latRad) * Math.cos(decl));
          return Math.acos(Math.max(-1, Math.min(1, c))) * 180 / Math.PI / 15;
        }
        const asrAlt = Math.atan(1 / (1 + Math.tan(Math.abs(latRad - decl)))) * 180 / Math.PI;
        const iht = 2 / 60;
        const subuhH = noonH - ha(-20) + iht;
        const raw = {
          Imsak: subuhH - (10 / 60),
          Subuh: subuhH,
          Terbit: noonH - ha(-0.833),
          Dzuhur: noonH + (3 / 60),
          Ashar: noonH + ha(asrAlt) + iht,
          Maghrib: noonH + ha(-0.833) + iht,
          Isya: noonH + ha(-18) + iht,
        };
        const allTimes = {}, fardhu = {};
        Object.keys(raw).forEach((k) => {
          const mins = Math.max(0, Math.min(1439, Math.round(raw[k] * 60)));
          const h = Math.floor(mins / 60), m = mins % 60;
          allTimes[k] = String(h).padStart(2, '0') + ':' + String(m).padStart(2, '0');
          if (k !== 'Imsak' && k !== 'Terbit') {
            fardhu[k] = new Date(dateObj.getFullYear(), dateObj.getMonth(), dateObj.getDate(), h, m, 0);
          }
        });
        return { allTimes, fardhu };
      }

      function setRollingBox(el, val) {
        if (!el) return;
        const prev = el.getAttribute('data-val');
        if (prev === val) return;
        el.setAttribute('data-val', val);
        if (prefersReducedMotion || !prev) {
          el.textContent = val;
          return;
        }
        el.innerHTML = val.split('').map((ch, idx) => {
          const changed = prev[idx] !== ch;
          return '<span class="' + (changed ? 'digit-roll' : '') + '">' + ch + '</span>';
        }).join('');
      }

      let latestState = null;
      function tickNextPrayer() {
        const now = new Date();
        const today = computeCisokaPrayerDay(now);
        let nextName = null, nextDt = null;
        for (const [k, dt] of Object.entries(today.fardhu)) {
          if (dt > now) { nextName = k; nextDt = dt; break; }
        }
        if (!nextDt) {
          const tmr = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1);
          const tmrDay = computeCisokaPrayerDay(tmr);
          nextName = 'Subuh';
          nextDt = tmrDay.fardhu.Subuh;
        }
        const timeStr = String(nextDt.getHours()).padStart(2, '0') + ':' + String(nextDt.getMinutes()).padStart(2, '0') + ' WIB';
        const diffSec = Math.max(0, Math.floor((nextDt - now) / 1000));
        const hh = String(Math.floor(diffSec / 3600)).padStart(2, '0');
        const mm = String(Math.floor((diffSec % 3600) / 60)).padStart(2, '0');
        const ss = String(diffSec % 60).padStart(2, '0');

        const elName = document.getElementById('npName');
        const elTime = document.getElementById('npTime');
        if (elName && elName.textContent !== nextName) elName.textContent = nextName;
        if (elTime && elTime.textContent !== timeStr) elTime.textContent = timeStr;
        setRollingBox(document.getElementById('npHH'), hh);
        setRollingBox(document.getElementById('npMM'), mm);
        setRollingBox(document.getElementById('npSS'), ss);
        latestState = { today, nextName };
      }

      window.openPrayerScheduleModal = function () {
        if (!latestState) tickNextPrayer();
        const modal = document.getElementById('prayerScheduleModal');
        const dialog = document.getElementById('prayerScheduleDialog');
        const list = document.getElementById('prayerScheduleList');
        if (!modal || !list || !latestState) return;
        list.innerHTML = Object.entries(latestState.today.allTimes).map(([pName, pTime]) => {
          const isNext = pName === latestState.nextName;
          return '<div class="flex items-center justify-between rounded-2xl px-4 py-3 border transition ' +
            (isNext ? 'bg-[#14532D] border-[#14532D] text-white font-bold shadow-sm' : 'bg-[#F6FBF8] border-emerald-100 text-slate-800') + '">' +
            '<div class="flex items-center gap-2.5">' +
              '<span class="text-sm ' + (isNext ? 'font-extrabold' : 'font-semibold') + '">' + pName + '</span>' +
              (isNext ? '<span class="rounded-full bg-white/20 px-2 py-0.5 text-[10px] font-bold">Berikutnya</span>' : '') +
            '</div>' +
            '<span class="text-sm font-extrabold ' + (isNext ? 'text-white' : 'text-[#14532D]') + '">' + pTime + ' WIB</span>' +
          '</div>';
        }).join('');
        dialog.classList.remove('prayer-modal-exit');
        dialog.classList.add('prayer-modal-enter');
        modal.classList.remove('hidden');
        modal.classList.add('flex');
        if (lenisInstance) lenisInstance.stop();
      };

      window.closePrayerScheduleModal = function () {
        const modal = document.getElementById('prayerScheduleModal');
        const dialog = document.getElementById('prayerScheduleDialog');
        if (!modal || !dialog) return;
        if (prefersReducedMotion) {
          modal.classList.add('hidden');
          modal.classList.remove('flex');
          if (lenisInstance) lenisInstance.start();
          return;
        }
        dialog.classList.remove('prayer-modal-enter');
        dialog.classList.add('prayer-modal-exit');
        setTimeout(() => {
          modal.classList.add('hidden');
          modal.classList.remove('flex');
          if (lenisInstance) lenisInstance.start();
        }, 180);
      };

      document.addEventListener('click', (e) => {
        const modal = document.getElementById('prayerScheduleModal');
        if (modal && e.target === modal) window.closePrayerScheduleModal();
      });
      document.addEventListener('keydown', (e) => {
        if (e.key === 'Escape') window.closePrayerScheduleModal();
      });

      tickNextPrayer();
      setInterval(tickNextPrayer, 1000);
    })();
  </script>
</body>
</html>
