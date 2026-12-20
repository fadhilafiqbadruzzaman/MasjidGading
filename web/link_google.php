<?php
require_once __DIR__ . '/config.php';

$pending = $_SESSION['pending_google_link'] ?? null;
if (!$pending || empty($pending['link_ticket'])) {
    header('Location: /login.php');
    exit;
}

if (isset($_GET['cancel'])) {
    unset($_SESSION['pending_google_link']);
    header('Location: /login.php');
    exit;
}

$generalError = null;
$fieldErrors = [];

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $password = $_POST['password'] ?? '';
    $consent = isset($_POST['consent']) && $_POST['consent'] === '1';

    if ($password === '') {
        $fieldErrors['password'] = 'Kata sandi akun lama wajib diisi.';
    }
    if (!$consent) {
        $fieldErrors['consent'] = 'Anda wajib menyetujui pengaitan akun Google.';
    }

    if (empty($fieldErrors)) {
        $res = api_request('POST', '/auth/google/link', [
            'link_ticket' => $pending['link_ticket'],
            'password' => $password,
            'consent' => true,
        ]);

        if (!empty($res['success']) && !empty($res['data']['token'])) {
            unset($_SESSION['pending_google_link']);
            $_SESSION['token'] = $res['data']['token'];
            $_SESSION['user'] = $res['data']['user'];
            $needsCompletion = !empty($res['data']['needs_profile_completion']) || user_needs_profile_completion($_SESSION['user']);
            $_SESSION['flash_success'] = 'Akun Google berhasil dikaitkan ke akun Anda.';
            header('Location: ' . ($needsCompletion ? '/complete_profile.php' : '/index.php'));
            exit;
        }

        if (!empty($res['errors']) && is_array($res['errors'])) {
            $fieldErrors = $res['errors'];
        } else {
            $generalError = $res['message'] ?? 'Gagal mengaitkan akun Google.';
        }
    }
}
?>
<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Kaitkan Akun Google — Masjid BGC</title>
  <link rel="icon" type="image/png" href="/logo.png" />
  <link rel="preconnect" href="https://fonts.googleapis.com" />
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin />
  <link href="https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap" rel="stylesheet" />
  <script src="https://cdn.tailwindcss.com"></script>
  <script>tailwind.config = { theme: { extend: { fontFamily: { sans: ['"Plus Jakarta Sans"', 'sans-serif'] } } } };</script>
</head>
<body class="min-h-screen bg-slate-50 flex items-center justify-center p-4 font-sans text-slate-800">
  <div class="w-full max-w-md bg-white rounded-2xl shadow-lg ring-1 ring-slate-200 overflow-hidden">
    <div class="bg-gradient-to-br from-emerald-900 to-emerald-700 px-6 py-6 text-center text-white">
      <div class="mx-auto w-14 h-14 rounded-2xl bg-white/95 p-1.5 flex items-center justify-center mb-2.5 shadow">
        <img src="/logo.png" alt="Logo Masjid BGC" class="w-full h-full object-contain" />
      </div>
      <h1 class="text-xl font-bold tracking-tight">Konfirmasi Pengaitan Akun</h1>
      <p class="text-emerald-100 text-xs mt-1">Lindungi akun Anda dari penggabungan otomatis</p>
    </div>

    <div class="p-6 sm:p-8 space-y-4">
      <div class="rounded-xl bg-amber-50 border border-amber-200 px-4 py-3 text-xs text-amber-900 space-y-1">
        <div class="font-bold">Email sudah terdaftar secara manual</div>
        <p>
          Akun dengan email <span class="font-semibold"><?= e_html($pending['email'] ?? '') ?></span>
          (<?= e_html($pending['account_name'] ?? '') ?>) sudah terdaftar.
          Untuk keamanan, akun Google tidak dikaitkan otomatis.
        </p>
        <p>Silakan masukkan kata sandi akun lama Anda dan setujui pengaitan akun Google.</p>
      </div>

      <?php if ($generalError): ?>
        <div class="rounded-xl bg-red-50 border border-red-200 px-4 py-3 text-sm text-red-700">
          <?= e_html($generalError) ?>
        </div>
      <?php endif; ?>

      <form method="POST" novalidate class="space-y-4">
        <div>
          <label for="link-password" class="block text-sm font-semibold text-slate-800 mb-1">Kata Sandi Akun Lama</label>
          <input id="link-password" type="password" name="password" placeholder="Masukkan kata sandi akun manual"
                 class="w-full rounded-xl border <?= isset($fieldErrors['password']) ? 'border-red-500 focus:border-red-500 focus:ring-red-500/20' : 'border-slate-300 focus:border-emerald-600 focus:ring-emerald-600/20' ?> px-3.5 py-2.5 text-sm focus:ring-2 outline-none transition" />
          <?php if (isset($fieldErrors['password'])): ?>
            <p class="mt-1 text-xs text-red-600"><?= e_html($fieldErrors['password']) ?></p>
          <?php endif; ?>
        </div>

        <div>
          <label class="flex items-start gap-2.5 text-xs text-slate-700 cursor-pointer">
            <input type="checkbox" name="consent" value="1" class="mt-0.5 rounded border-slate-300 text-emerald-700 focus:ring-emerald-600" />
            <span>Saya menyetujui pengaitan akun Google <strong><?= e_html($pending['email'] ?? '') ?></strong> ke akun Masjid BGC saya agar ke depannya bisa masuk dengan Google.</span>
          </label>
          <?php if (isset($fieldErrors['consent'])): ?>
            <p class="mt-1 text-xs text-red-600"><?= e_html($fieldErrors['consent']) ?></p>
          <?php endif; ?>
        </div>

        <button type="submit"
                class="w-full rounded-xl bg-emerald-700 hover:bg-emerald-800 text-white font-semibold py-2.5 text-sm transition shadow-sm">
          Verifikasi &amp; Kaitkan Akun Google
        </button>
      </form>

      <div class="pt-1 text-center text-xs text-slate-500">
        <a href="/link_google.php?cancel=1" class="font-semibold text-slate-600 hover:underline">Batal &amp; kembali ke halaman Masuk</a>
      </div>
    </div>
  </div>
</body>
</html>

