// Halaman konfirmasi pengaitan akun Google ke akun manual lama.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../Aplikasi/Rute/DaftarRute.dart';
import '../../../Bersama/Pengendali/PengendaliAutentikasi.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';

class LinkGoogleScreen extends StatefulWidget {
  const LinkGoogleScreen({super.key});

  @override
  State<LinkGoogleScreen> createState() => _LinkGoogleScreenState();
}

class _LinkGoogleScreenState extends State<LinkGoogleScreen> {
  final _passwordController = TextEditingController();
  bool _consent = false;
  bool _obscurePassword = true;
  String? _passwordError;
  String? _consentError;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _passwordError = _passwordController.text.isEmpty ? 'Kata sandi akun lama wajib diisi.' : null;
      _consentError = !_consent ? 'Anda wajib menyetujui pengaitan akun Google.' : null;
    });
    if (_passwordError != null || _consentError != null) {
      HapticFeedback.heavyImpact();
      return;
    }

    final authCtrl = AuthController.to;
    final ok = await authCtrl.linkGoogleAccount(
      password: _passwordController.text,
      consent: _consent,
    );

    if (ok && mounted) {
      if (authCtrl.needsProfileCompletion()) {
        Get.offAllNamed(AppRoutes.completeProfile);
      } else {
        Get.offAllNamed(AppRoutes.home);
      }
    } else if (mounted) {
      setState(() {
        _passwordError = authCtrl.fieldErrors['password'] ?? _passwordError;
        _consentError = authCtrl.fieldErrors['consent'] ?? _consentError;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(authCtrl.errorMessage.value ?? 'Gagal mengaitkan akun Google.'),
          backgroundColor: AppTheme.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authCtrl = AuthController.to;
    final pending = authCtrl.pendingGoogleLink.value;
    final email = pending?['email']?.toString() ?? '-';
    final accountName = pending?['account_name']?.toString() ?? '';

    return Scaffold(
      appBar: AppBar(title: const Text('Kaitkan Akun Google')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Email sudah terdaftar secara manual',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF92400E)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Akun dengan email $email${accountName.isNotEmpty ? " ($accountName)" : ""} sudah terdaftar. Untuk keamanan, akun Google tidak dikaitkan otomatis.',
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF78350F)),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Masukkan kata sandi akun lama Anda dan setujui pengaitan akun Google.',
                    style: TextStyle(fontSize: 12.5, color: Color(0xFF78350F)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              onChanged: (_) {
                if (_passwordError != null) setState(() => _passwordError = null);
              },
              decoration: InputDecoration(
                labelText: 'Kata Sandi Akun Lama',
                prefixIcon: const Icon(Icons.lock_outline),
                errorText: _passwordError,
                suffixIcon: IconButton(
                  icon: Icon(_obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
            ),
            const SizedBox(height: 14),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _consent,
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (v) {
                setState(() {
                  _consent = v ?? false;
                  if (_consent) _consentError = null;
                });
              },
              title: Text(
                'Saya menyetujui pengaitan akun Google $email ke akun Masjid BGC saya.',
                style: const TextStyle(fontSize: 13),
              ),
            ),
            if (_consentError != null)
              Padding(
                padding: const EdgeInsets.only(left: 12, bottom: 8),
                child: Text(_consentError!, style: const TextStyle(color: AppTheme.error, fontSize: 12)),
              ),
            const SizedBox(height: 16),
            Obx(
              () => SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: authCtrl.isLoading.value ? null : _submit,
                  child: authCtrl.isLoading.value
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Verifikasi & Kaitkan Akun Google', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () {
                authCtrl.cancelPendingGoogleLink();
                Get.back();
              },
              child: const Text('Batal'),
            ),
          ],
        ),
      ),
    );
  }
}

