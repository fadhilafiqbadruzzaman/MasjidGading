<?php
require_once __DIR__ . '/config.php';

if (current_user()) {
    header('Location: ' . (user_needs_profile_completion(current_user()) ? '/complete_profile.php' : '/index.php'));
    exit;
}

$generalError = null;
$fieldErrors = [];
$old = [
    'name' => '',
    'email' => '',
    'phone' => '',
    'address' => '',
];

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $old['name'] = trim($_POST['name'] ?? '');
    $old['email'] = trim($_POST['email'] ?? '');
    $old['phone'] = trim($_POST['phone'] ?? '');
    $old['address'] = trim($_POST['address'] ?? '');
    $password = $_POST['password'] ?? '';
    $passwordConfirmation = $_POST['password_confirmation'] ?? '';

    $res = api_request('POST', '/register', [
        'name' => $old['name'],
        'email' => $old['email'],
        'phone' => $old['phone'],
        'address' => $old['address'],
        'password' => $password,
        'password_confirmation' => $passwordConfirmation,
    ]);

    if (!empty($res['success']) && !empty($res['data']['token'])) {
        $_SESSION['token'] = $res['data']['token'];
        $_SESSION['user'] = $res['data']['user'];
        header('Location: /index.php');
        exit;
    }

    if (!empty($res['errors']) && is_array($res['errors'])) {
        $fieldErrors = $res['errors'];
    } else {
        $generalError = $res['message'] ?? 'Pendaftaran gagal. Periksa kembali data Anda.';
    }
}

function input_border_class(array $fieldErrors, string $key): string
{
    return isset($fieldErrors[$key])
        ? 'border-red-500 focus:border-red-500 focus:ring-red-500/20'
        : 'border-slate-300 focus:border-emerald-600 focus:ring-emerald-600/20';
}
?>
<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Daftar Akun — Masjid BGC</title>
  <link rel="icon" type="image/png" href="/logo.png" />
  <link rel="preconnect" href="https://fonts.googleapis.com" />
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin />
  <link href="https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap" rel="stylesheet" />
  <script src="https://cdn.tailwindcss.com"></script>
  <script>tailwind.config = { theme: { extend: { fontFamily: { sans: ['"Plus Jakarta Sans"', 'sans-serif'] } } } };</script>
  <script src="https://accounts.google.com/gsi/client" async defer></script>
</head>
<body class="min-h-screen bg-slate-50 flex items-center justify-center p-4 font-sans text-slate-800">
  <div class="w-full max-w-md bg-white rounded-2xl shadow-lg ring-1 ring-slate-200 overflow-hidden my-6">
    <div class="bg-gradient-to-br from-emerald-900 to-emerald-700 px-6 py-6 text-center text-white">
      <div class="mx-auto w-14 h-14 rounded-2xl bg-white/95 p-1.5 flex items-center justify-center mb-2.5 shadow">
        <img src="/logo.png" alt="Logo Masjid BGC" class="w-full h-full object-contain" />
      </div>
      <h1 class="text-xl font-bold tracking-tight">Daftar Akun Jamaah</h1>
      <p class="text-emerald-100 text-xs mt-1">Masjid BGC • Bukit Gading Cisoka</p>
    </div>

    <div class="p-6 sm:p-8 space-y-4">
      <div id="google-error" class="hidden rounded-xl bg-red-50 border border-red-200 px-4 py-3 text-sm text-red-700"></div>
      <?php if ($generalError): ?>
        <div class="rounded-xl bg-red-50 border border-red-200 px-4 py-3 text-sm text-red-700">
          <?= e_html($generalError) ?>
        </div>
      <?php endif; ?>

      <div class="flex justify-center">
        <div id="g_id_onload"
             data-client_id="<?= e_html(GOOGLE_CLIENT_ID) ?>"
             data-callback="handleGoogleCredential"
             data-auto_prompt="false">
        </div>
        <div class="g_id_signin"
             data-type="standard"
             data-shape="rectangular"
             data-theme="outline"
             data-text="signup_with"
             data-size="large"
             data-logo_alignment="left"
             data-width="360">
        </div>
      </div>

      <div class="relative flex items-center py-1">
        <div class="flex-grow border-t border-slate-200"></div>
        <span class="mx-3 text-xs uppercase tracking-wider text-slate-400">atau isi manual</span>
        <div class="flex-grow border-t border-slate-200"></div>
      </div>

      <form id="register-form" method="POST" novalidate class="space-y-3.5">
        <div>
          <label for="reg-name" class="block text-sm font-semibold text-slate-800 mb-1">Nama Lengkap</label>
          <input id="reg-name" type="text" name="name" value="<?= e_html($old['name']) ?>"
                 placeholder="Masukkan nama lengkap"
                 class="w-full rounded-xl border <?= input_border_class($fieldErrors, 'name') ?> px-3.5 py-2.5 text-sm focus:ring-2 outline-none transition" />
          <p id="err-name" class="mt-1 text-xs text-red-600 <?= isset($fieldErrors['name']) ? '' : 'hidden' ?>"><?= e_html($fieldErrors['name'] ?? '') ?></p>
        </div>

        <div>
          <label for="reg-email" class="block text-sm font-semibold text-slate-800 mb-1">Email Aktif</label>
          <input id="reg-email" type="email" name="email" value="<?= e_html($old['email']) ?>"
                 placeholder="nama@email.com"
                 class="w-full rounded-xl border <?= input_border_class($fieldErrors, 'email') ?> px-3.5 py-2.5 text-sm focus:ring-2 outline-none transition" />
          <p id="err-email" class="mt-1 text-xs text-red-600 <?= isset($fieldErrors['email']) ? '' : 'hidden' ?>"><?= e_html($fieldErrors['email'] ?? '') ?></p>
        </div>

        <div>
          <label for="reg-phone" class="block text-sm font-semibold text-slate-800 mb-1">No. HP / WA</label>
          <input id="reg-phone" type="tel" name="phone" inputmode="numeric" value="<?= e_html($old['phone']) ?>"
                 placeholder="Contoh: 081234567890"
                 class="w-full rounded-xl border <?= input_border_class($fieldErrors, 'phone') ?> px-3.5 py-2.5 text-sm focus:ring-2 outline-none transition" />
          <p id="err-phone" class="mt-1 text-xs text-red-600 <?= isset($fieldErrors['phone']) ? '' : 'hidden' ?>"><?= e_html($fieldErrors['phone'] ?? '') ?></p>
        </div>

        <div>
          <label for="reg-password" class="block text-sm font-semibold text-slate-800 mb-1">Kata Sandi</label>
          <div class="relative">
            <input id="reg-password" type="password" name="password"
                   placeholder="Buat kata sandi yang kuat"
                   class="w-full rounded-xl border <?= input_border_class($fieldErrors, 'password') ?> px-3.5 pr-10 py-2.5 text-sm focus:ring-2 outline-none transition" />
            <button type="button" data-toggle-pw="reg-password" aria-label="Tampilkan kata sandi"
                    class="absolute inset-y-0 right-0 px-3 flex items-center text-slate-400 hover:text-slate-600">
              <svg class="w-4 h-4" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M2.036 12.322a1.012 1.012 0 010-.639C3.423 7.51 7.36 4.5 12 4.5c4.638 0 8.573 3.007 9.963 7.178.07.207.07.431 0 .639C20.577 16.49 16.64 19.5 12 19.5c-4.638 0-8.573-3.007-9.963-7.178z"/><path stroke-linecap="round" stroke-linejoin="round" d="M15 12a3 3 0 11-6 0 3 3 0 016 0z"/></svg>
            </button>
          </div>
          <p id="err-password" class="mt-1 text-xs text-red-600 <?= isset($fieldErrors['password']) ? '' : 'hidden' ?>"><?= e_html($fieldErrors['password'] ?? '') ?></p>
          <ul id="pw-checklist" class="mt-2 space-y-1 text-xs <?= isset($fieldErrors['password']) ? '' : 'hidden' ?>">
            <li data-rule="length" class="flex items-center gap-1.5 text-slate-500"><span class="rule-icon">○</span><span>Minimal 8 karakter</span></li>
            <li data-rule="upper" class="flex items-center gap-1.5 text-slate-500"><span class="rule-icon">○</span><span>Mengandung huruf besar</span></li>
            <li data-rule="lower" class="flex items-center gap-1.5 text-slate-500"><span class="rule-icon">○</span><span>Mengandung huruf kecil</span></li>
            <li data-rule="number" class="flex items-center gap-1.5 text-slate-500"><span class="rule-icon">○</span><span>Mengandung angka</span></li>
            <li data-rule="symbol" class="flex items-center gap-1.5 text-slate-500"><span class="rule-icon">○</span><span>Mengandung simbol</span></li>
          </ul>
        </div>

        <div>
          <label for="reg-password-confirm" class="block text-sm font-semibold text-slate-800 mb-1">Konfirmasi Kata Sandi</label>
          <div class="relative">
            <input id="reg-password-confirm" type="password" name="password_confirmation"
                   placeholder="Ulangi kata sandi"
                   class="w-full rounded-xl border <?= input_border_class($fieldErrors, 'password_confirmation') ?> px-3.5 pr-10 py-2.5 text-sm focus:ring-2 outline-none transition" />
            <button type="button" data-toggle-pw="reg-password-confirm" aria-label="Tampilkan konfirmasi kata sandi"
                    class="absolute inset-y-0 right-0 px-3 flex items-center text-slate-400 hover:text-slate-600">
              <svg class="w-4 h-4" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M2.036 12.322a1.012 1.012 0 010-.639C3.423 7.51 7.36 4.5 12 4.5c4.638 0 8.573 3.007 9.963 7.178.07.207.07.431 0 .639C20.577 16.49 16.64 19.5 12 19.5c-4.638 0-8.573-3.007-9.963-7.178z"/><path stroke-linecap="round" stroke-linejoin="round" d="M15 12a3 3 0 11-6 0 3 3 0 016 0z"/></svg>
            </button>
          </div>
          <p id="err-password_confirmation" class="mt-1 text-xs text-red-600 <?= isset($fieldErrors['password_confirmation']) ? '' : 'hidden' ?>"><?= e_html($fieldErrors['password_confirmation'] ?? '') ?></p>
        </div>

        <div>
          <label for="reg-address" class="block text-sm font-semibold text-slate-800 mb-1">Alamat Domisili</label>
          <input id="reg-address" type="text" name="address" value="<?= e_html($old['address']) ?>"
                 placeholder="Blok, RT/RW, Desa/Kelurahan"
                 class="w-full rounded-xl border <?= input_border_class($fieldErrors, 'address') ?> px-3.5 py-2.5 text-sm focus:ring-2 outline-none transition" />
          <p id="err-address" class="mt-1 text-xs text-red-600 <?= isset($fieldErrors['address']) ? '' : 'hidden' ?>"><?= e_html($fieldErrors['address'] ?? '') ?></p>
        </div>

        <button type="submit"
                class="w-full rounded-xl bg-emerald-700 hover:bg-emerald-800 text-white font-semibold py-2.5 text-sm transition shadow-sm mt-2">
          Daftar Sekarang
        </button>
      </form>

      <div class="pt-1 text-center text-sm text-slate-600">
        Sudah punya akun?
        <a href="/login.php" class="font-semibold text-emerald-700 hover:underline">Masuk di sini</a>
      </div>
    </div>
  </div>

  <script>
    (function () {
      const form = document.getElementById('register-form');
      const fields = {
        name: document.getElementById('reg-name'),
        email: document.getElementById('reg-email'),
        phone: document.getElementById('reg-phone'),
        password: document.getElementById('reg-password'),
        password_confirmation: document.getElementById('reg-password-confirm'),
        address: document.getElementById('reg-address'),
      };
      const pwChecklist = document.getElementById('pw-checklist');
      const touched = {};
      const emailRe = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;
      const phoneRe = /^08[0-9]{8,13}$/;

      function setFieldState(key, errorMsg) {
        const input = fields[key];
        const errEl = document.getElementById('err-' + key);
        if (!input || !errEl) return;
        if (errorMsg) {
          input.classList.remove('border-slate-300', 'focus:border-emerald-600', 'focus:ring-emerald-600/20', 'border-emerald-500');
          input.classList.add('border-red-500', 'focus:border-red-500', 'focus:ring-red-500/20');
          errEl.textContent = errorMsg;
          errEl.classList.remove('hidden');
        } else {
          input.classList.remove('border-red-500', 'focus:border-red-500', 'focus:ring-red-500/20');
          input.classList.add('border-slate-300', 'focus:border-emerald-600', 'focus:ring-emerald-600/20');
          errEl.textContent = '';
          errEl.classList.add('hidden');
        }
      }

      function checkPasswordRules(pw) {
        const rules = {
          length: pw.length >= 8,
          upper: /[A-Z]/.test(pw),
          lower: /[a-z]/.test(pw),
          number: /[0-9]/.test(pw),
          symbol: /[^A-Za-z0-9\s]/.test(pw),
        };
        Object.keys(rules).forEach((ruleKey) => {
          const li = pwChecklist.querySelector('[data-rule="' + ruleKey + '"]');
          if (!li) return;
          const icon = li.querySelector('.rule-icon');
          if (rules[ruleKey]) {
            li.classList.remove('text-slate-500', 'text-red-600');
            li.classList.add('text-emerald-600', 'font-medium');
            if (icon) icon.textContent = '✓';
          } else {
            li.classList.remove('text-slate-500', 'text-emerald-600', 'font-medium');
            li.classList.add('text-red-600');
            if (icon) icon.textContent = '⊗';
          }
        });
        return Object.values(rules).every(Boolean);
      }

      function validateField(key) {
        const val = (fields[key].value || '');
        const trimmed = val.trim();
        let msg = '';
        if (key === 'name') {
          if (!trimmed) msg = 'Nama lengkap wajib diisi.';
        } else if (key === 'email') {
          if (!trimmed) msg = 'Email wajib diisi.';
          else if (!emailRe.test(trimmed)) msg = 'Format email tidak valid.';
        } else if (key === 'phone') {
          if (!trimmed) msg = 'Nomor HP / WhatsApp wajib diisi.';
          else if (!phoneRe.test(trimmed)) msg = 'Nomor HP harus diawali 08 dan terdiri dari 10-15 digit angka.';
        } else if (key === 'password') {
          pwChecklist.classList.remove('hidden');
          const ok = checkPasswordRules(val);
          if (!val) msg = 'Kata sandi wajib diisi.';
          else if (!ok) msg = 'Kata sandi belum memenuhi persyaratan.';
        } else if (key === 'password_confirmation') {
          if (!val) msg = 'Konfirmasi kata sandi wajib diisi.';
          else if (val !== fields.password.value) msg = 'Konfirmasi kata sandi tidak sama dengan kata sandi.';
        } else if (key === 'address') {
          if (!trimmed) msg = 'Alamat domisili wajib diisi.';
        }
        setFieldState(key, msg);
        return !msg;
      }

      Object.keys(fields).forEach((key) => {
        const input = fields[key];
        if (!input) return;
        input.addEventListener('blur', () => {
          touched[key] = true;
          validateField(key);
        });
        input.addEventListener('input', () => {
          if (key === 'password') {
            pwChecklist.classList.remove('hidden');
            checkPasswordRules(input.value);
            if (touched.password) validateField('password');
            if (touched.password_confirmation) validateField('password_confirmation');
            return;
          }
          if (touched[key]) validateField(key);
        });
      });

      document.querySelectorAll('[data-toggle-pw]').forEach((btn) => {
        btn.addEventListener('click', () => {
          const target = document.getElementById(btn.dataset.togglePw);
          if (target) {
            target.type = target.type === 'password' ? 'text' : 'password';
          }
        });
      });

      form.addEventListener('submit', (e) => {
        let allValid = true;
        Object.keys(fields).forEach((key) => {
          touched[key] = true;
          if (!validateField(key)) allValid = false;
        });
        if (!allValid) {
          e.preventDefault();
          const firstBad = Object.keys(fields).find((k) => !validateField(k));
          if (firstBad && fields[firstBad]) fields[firstBad].focus();
        }
      });
    })();

    async function handleGoogleCredential(response) {
      const errBox = document.getElementById('google-error');
      errBox.classList.add('hidden');
      try {
        const res = await fetch('/auth_google.php', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ id_token: response.credential })
        });
        const data = await res.json();
        if (data.success) {
          window.location.href = data.redirect || '/index.php';
        } else if (data.code === 'ACCOUNT_LINK_REQUIRED' && data.redirect) {
          window.location.href = data.redirect;
        } else {
          errBox.textContent = data.message || 'Gagal daftar dengan Google.';
          errBox.classList.remove('hidden');
        }
      } catch (e) {
        errBox.textContent = 'Terjadi kesalahan jaringan saat verifikasi Google.';
        errBox.classList.remove('hidden');
      }
    }
  </script>
</body>
</html>
