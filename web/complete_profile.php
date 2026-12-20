<?php
require_once __DIR__ . '/config.php';

$user = current_user();
$token = current_token();

if (!$user || !$token) {
    header('Location: /login.php');
    exit;
}

if (!user_needs_profile_completion($user)) {
    header('Location: /index.php');
    exit;
}

$generalError = null;
$fieldErrors = [];
$oldPhone = trim((string) ($user['phone'] ?? ''));
$oldAddress = trim((string) ($user['address'] ?? ''));

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $oldPhone = trim($_POST['phone'] ?? '');
    $oldAddress = trim($_POST['address'] ?? '');

    if ($oldPhone === '') {
        $fieldErrors['phone'] = 'Nomor HP / WhatsApp wajib diisi.';
    } elseif (!is_valid_phone_08($oldPhone)) {
        $fieldErrors['phone'] = 'Nomor HP harus diawali 08 dan terdiri dari 10-15 digit angka.';
    }

    if ($oldAddress === '') {
        $fieldErrors['address'] = 'Alamat domisili wajib diisi.';
    }

    if (empty($fieldErrors)) {
        $res = api_request('PUT', '/profile', [
            'phone' => $oldPhone,
            'address' => $oldAddress,
        ], $token);

        if (!empty($res['success']) && !empty($res['data'])) {
            $_SESSION['user'] = $res['data'];
            $_SESSION['flash_success'] = 'Profil berhasil dilengkapi. Selamat datang di Masjid BGC!';
            header('Location: /index.php');
            exit;
        }

        if (!empty($res['errors']) && is_array($res['errors'])) {
            $fieldErrors = $res['errors'];
        } else {
            $generalError = $res['message'] ?? 'Gagal menyimpan profil. Silakan coba lagi.';
        }
    }
}
?>
<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Lengkapi Profil — Masjid BGC</title>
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
      <h1 class="text-xl font-bold tracking-tight">Lengkapi Profil Anda</h1>
      <p class="text-emerald-100 text-xs mt-1">Satu langkah lagi sebelum masuk ke beranda Masjid BGC</p>
    </div>

    <div class="p-6 sm:p-8 space-y-4">
      <div class="rounded-xl bg-emerald-50 border border-emerald-200 px-4 py-3 text-xs text-emerald-900">
        <div class="font-bold"><?= e_html($user['name'] ?? '') ?></div>
        <div class="text-emerald-700"><?= e_html($user['email'] ?? '') ?></div>
        <div class="mt-1 text-emerald-800">Lengkapi nomor HP/WA aktif dan alamat domisili untuk melanjutkan.</div>
      </div>

      <?php if ($generalError): ?>
        <div class="rounded-xl bg-red-50 border border-red-200 px-4 py-3 text-sm text-red-700">
          <?= e_html($generalError) ?>
        </div>
      <?php endif; ?>

      <form id="complete-profile-form" method="POST" novalidate class="space-y-4">
        <div>
          <label for="cp-phone" class="block text-sm font-semibold text-slate-800 mb-1">No. HP / WA</label>
          <input id="cp-phone" type="tel" name="phone" inputmode="numeric" value="<?= e_html($oldPhone) ?>"
                 placeholder="Contoh: 081234567890"
                 class="w-full rounded-xl border <?= isset($fieldErrors['phone']) ? 'border-red-500 focus:border-red-500 focus:ring-red-500/20' : 'border-slate-300 focus:border-emerald-600 focus:ring-emerald-600/20' ?> px-3.5 py-2.5 text-sm focus:ring-2 outline-none transition" />
          <p id="err-phone" class="mt-1 text-xs text-red-600 <?= isset($fieldErrors['phone']) ? '' : 'hidden' ?>"><?= e_html($fieldErrors['phone'] ?? '') ?></p>
        </div>

        <div>
          <label for="cp-address" class="block text-sm font-semibold text-slate-800 mb-1">Alamat Domisili</label>
          <textarea id="cp-address" name="address" rows="3" placeholder="Blok, RT/RW, Desa/Kelurahan"
                    class="w-full rounded-xl border <?= isset($fieldErrors['address']) ? 'border-red-500 focus:border-red-500 focus:ring-red-500/20' : 'border-slate-300 focus:border-emerald-600 focus:ring-emerald-600/20' ?> px-3.5 py-2.5 text-sm focus:ring-2 outline-none transition"><?= e_html($oldAddress) ?></textarea>
          <p id="err-address" class="mt-1 text-xs text-red-600 <?= isset($fieldErrors['address']) ? '' : 'hidden' ?>"><?= e_html($fieldErrors['address'] ?? '') ?></p>
        </div>

        <button type="submit"
                class="w-full rounded-xl bg-emerald-700 hover:bg-emerald-800 text-white font-semibold py-2.5 text-sm transition shadow-sm">
          Simpan &amp; Masuk ke Beranda
        </button>
      </form>

      <div class="pt-1 text-center text-xs text-slate-500">
        Bukan akun Anda? <a href="/logout.php" class="font-semibold text-red-600 hover:underline">Keluar</a>
      </div>
    </div>
  </div>

  <script>
    (function () {
      const form = document.getElementById('complete-profile-form');
      const phone = document.getElementById('cp-phone');
      const address = document.getElementById('cp-address');
      const phoneRe = /^08[0-9]{8,13}$/;
      const touched = {};

      function setState(el, errId, msg) {
        const err = document.getElementById(errId);
        if (msg) {
          el.classList.remove('border-slate-300', 'focus:border-emerald-600', 'focus:ring-emerald-600/20');
          el.classList.add('border-red-500', 'focus:border-red-500', 'focus:ring-red-500/20');
          err.textContent = msg;
          err.classList.remove('hidden');
        } else {
          el.classList.remove('border-red-500', 'focus:border-red-500', 'focus:ring-red-500/20');
          el.classList.add('border-slate-300', 'focus:border-emerald-600', 'focus:ring-emerald-600/20');
          err.textContent = '';
          err.classList.add('hidden');
        }
      }

      function validatePhone() {
        const v = phone.value.trim();
        let msg = '';
        if (!v) msg = 'Nomor HP / WhatsApp wajib diisi.';
        else if (!phoneRe.test(v)) msg = 'Nomor HP harus diawali 08 dan terdiri dari 10-15 digit angka.';
        setState(phone, 'err-phone', msg);
        return !msg;
      }

      function validateAddress() {
        const v = address.value.trim();
        const msg = v ? '' : 'Alamat domisili wajib diisi.';
        setState(address, 'err-address', msg);
        return !msg;
      }

      phone.addEventListener('blur', () => { touched.phone = true; validatePhone(); });
      phone.addEventListener('input', () => { if (touched.phone) validatePhone(); });
      address.addEventListener('blur', () => { touched.address = true; validateAddress(); });
      address.addEventListener('input', () => { if (touched.address) validateAddress(); });

      form.addEventListener('submit', (e) => {
        touched.phone = true;
        touched.address = true;
        const ok1 = validatePhone();
        const ok2 = validateAddress();
        if (!ok1 || !ok2) e.preventDefault();
      });
    })();
  </script>
</body>
</html>

