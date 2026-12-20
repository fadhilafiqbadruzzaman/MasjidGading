<?php
require_once __DIR__ . '/config.php';

if (current_user()) {
    header('Location: ' . (user_needs_profile_completion(current_user()) ? '/complete_profile.php' : '/index.php'));
    exit;
}

$generalError = null;
$fieldErrors = [];
$oldEmail = '';

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $oldEmail = trim($_POST['email'] ?? '');
    $password = $_POST['password'] ?? '';

    $res = api_request('POST', '/login', [
        'email' => $oldEmail,
        'password' => $password,
    ]);

    if (!empty($res['success']) && !empty($res['data']['token'])) {
        $_SESSION['token'] = $res['data']['token'];
        $_SESSION['user'] = $res['data']['user'];
        $needsCompletion = !empty($res['data']['needs_profile_completion']) || user_needs_profile_completion($_SESSION['user']);
        header('Location: ' . ($needsCompletion ? '/complete_profile.php' : '/index.php'));
        exit;
    }

    if (!empty($res['errors']) && is_array($res['errors'])) {
        $fieldErrors = $res['errors'];
    } else {
        $generalError = $res['message'] ?? 'Email atau kata sandi salah.';
    }
}

function login_border_class(array $fieldErrors, string $key): string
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
  <title>Masuk — Masjid BGC</title>
  <link rel="icon" type="image/png" href="/logo.png" />
  <link rel="preconnect" href="https://fonts.googleapis.com" />
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin />
  <link href="https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap" rel="stylesheet" />
  <script src="https://cdn.tailwindcss.com"></script>
  <script>tailwind.config = { theme: { extend: { fontFamily: { sans: ['"Plus Jakarta Sans"', 'sans-serif'] } } } };</script>
  <script src="https://accounts.google.com/gsi/client" async defer></script>
</head>
<body class="min-h-screen bg-slate-50 flex items-center justify-center p-4 font-sans text-slate-800">
  <div class="w-full max-w-md bg-white rounded-2xl shadow-lg ring-1 ring-slate-200 overflow-hidden">
    <div class="bg-gradient-to-br from-emerald-900 to-emerald-700 px-6 py-7 text-center text-white">
      <div class="mx-auto w-16 h-16 rounded-2xl bg-white/95 p-1.5 flex items-center justify-center mb-3 shadow">
        <img src="/logo.png" alt="Logo Masjid BGC" class="w-full h-full object-contain" />
      </div>
      <h1 class="text-2xl font-bold tracking-tight">Masjid BGC</h1>
      <p class="text-emerald-100 text-sm mt-1">Bukit Gading Cisoka, Tangerang</p>
    </div>

    <div class="p-6 sm:p-8 space-y-5">
      <div class="text-center">
        <h2 class="text-lg font-semibold text-slate-900">Masuk ke Akun</h2>
        <p class="text-sm text-slate-500 mt-1">Akses donasi, kegiatan, dan layanan jamaah.</p>
      </div>

      <div id="google-error" class="hidden rounded-xl bg-red-50 border border-red-200 px-4 py-3 text-sm text-red-700"></div>
      <?php if ($generalError): ?>
        <div class="rounded-xl bg-red-50 border border-red-200 px-4 py-3 text-sm text-red-700">
          <?= e_html($generalError) ?>
        </div>
      <?php endif; ?>

      <form id="login-form" method="POST" novalidate class="space-y-4">
        <div>
          <label for="login-email" class="block text-sm font-semibold text-slate-800 mb-1">Alamat Email</label>
          <input id="login-email" type="email" name="email" placeholder="contoh@email.com"
                 value="<?= e_html($oldEmail) ?>"
                 class="w-full rounded-xl border <?= login_border_class($fieldErrors, 'email') ?> px-3.5 py-2.5 text-sm focus:ring-2 outline-none transition" />
          <p id="err-email" class="mt-1 text-xs text-red-600 <?= isset($fieldErrors['email']) ? '' : 'hidden' ?>"><?= e_html($fieldErrors['email'] ?? '') ?></p>
        </div>

        <div>
          <label for="login-password" class="block text-sm font-semibold text-slate-800 mb-1">Kata Sandi</label>
          <div class="relative">
            <input id="login-password" type="password" name="password" placeholder="Masukkan kata sandi"
                   class="w-full rounded-xl border <?= login_border_class($fieldErrors, 'password') ?> px-3.5 pr-10 py-2.5 text-sm focus:ring-2 outline-none transition" />
            <button type="button" id="toggle-login-pw" aria-label="Tampilkan kata sandi"
                    class="absolute inset-y-0 right-0 px-3 flex items-center text-slate-400 hover:text-slate-600">
              <svg class="w-4 h-4" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M2.036 12.322a1.012 1.012 0 010-.639C3.423 7.51 7.36 4.5 12 4.5c4.638 0 8.573 3.007 9.963 7.178.07.207.07.431 0 .639C20.577 16.49 16.64 19.5 12 19.5c-4.638 0-8.573-3.007-9.963-7.178z"/><path stroke-linecap="round" stroke-linejoin="round" d="M15 12a3 3 0 11-6 0 3 3 0 016 0z"/></svg>
            </button>
          </div>
          <p id="err-password" class="mt-1 text-xs text-red-600 <?= isset($fieldErrors['password']) ? '' : 'hidden' ?>"><?= e_html($fieldErrors['password'] ?? '') ?></p>
        </div>

        <button type="submit"
                class="w-full rounded-xl bg-emerald-700 hover:bg-emerald-800 text-white font-semibold py-2.5 text-sm transition shadow-sm">
          Masuk
        </button>
      </form>

      <div class="relative flex items-center py-1">
        <div class="flex-grow border-t border-slate-200"></div>
        <span class="mx-3 text-xs uppercase tracking-wider text-slate-400">atau</span>
        <div class="flex-grow border-t border-slate-200"></div>
      </div>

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
             data-text="signin_with"
             data-size="large"
             data-logo_alignment="left"
             data-width="360">
        </div>
      </div>

      <div class="pt-2 text-center text-sm text-slate-600">
        Belum punya akun?
        <a href="/register.php" class="font-semibold text-emerald-700 hover:underline">Daftar di sini</a>
      </div>

      <div class="pt-2 border-t border-slate-100 text-center">
        <a href="/MasjidBGC.apk" download
           class="inline-flex items-center gap-1.5 text-xs font-semibold text-emerald-700 hover:text-emerald-800">
          <svg class="w-4 h-4" fill="none" stroke="currentColor" stroke-width="2.2" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M4 16v2a2 2 0 002 2h12a2 2 0 002-2v-2M7 10l5 5m0 0l5-5m-5 5V3"/></svg>
          <span>Download Aplikasi Android (APK)</span>
        </a>
      </div>
    </div>
  </div>

  <script>
    (function () {
      const form = document.getElementById('login-form');
      const fields = {
        email: document.getElementById('login-email'),
        password: document.getElementById('login-password'),
      };
      const touched = {};
      const emailRe = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;

      function setState(key, msg) {
        const input = fields[key];
        const err = document.getElementById('err-' + key);
        if (!input || !err) return;
        if (msg) {
          input.classList.remove('border-slate-300', 'focus:border-emerald-600', 'focus:ring-emerald-600/20');
          input.classList.add('border-red-500', 'focus:border-red-500', 'focus:ring-red-500/20');
          err.textContent = msg;
          err.classList.remove('hidden');
        } else {
          input.classList.remove('border-red-500', 'focus:border-red-500', 'focus:ring-red-500/20');
          input.classList.add('border-slate-300', 'focus:border-emerald-600', 'focus:ring-emerald-600/20');
          err.textContent = '';
          err.classList.add('hidden');
        }
      }

      function validate(key) {
        const raw = fields[key].value || '';
        const val = raw.trim();
        let msg = '';
        if (key === 'email') {
          if (!val) msg = 'Email wajib diisi.';
          else if (!emailRe.test(val)) msg = 'Format email tidak valid.';
        } else if (key === 'password') {
          if (!raw) msg = 'Kata sandi wajib diisi.';
        }
        setState(key, msg);
        return !msg;
      }

      Object.keys(fields).forEach((key) => {
        fields[key].addEventListener('blur', () => { touched[key] = true; validate(key); });
        fields[key].addEventListener('input', () => { if (touched[key]) validate(key); });
      });

      document.getElementById('toggle-login-pw').addEventListener('click', () => {
        fields.password.type = fields.password.type === 'password' ? 'text' : 'password';
      });

      form.addEventListener('submit', (e) => {
        touched.email = true;
        touched.password = true;
        const ok1 = validate('email');
        const ok2 = validate('password');
        if (!ok1 || !ok2) {
          e.preventDefault();
          (!ok1 ? fields.email : fields.password).focus();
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
          errBox.textContent = data.message || 'Gagal masuk dengan Google.';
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
