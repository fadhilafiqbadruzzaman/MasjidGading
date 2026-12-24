// Halaman pendaftaran akun baru untuk jamaah dengan validasi realtime & checklist password.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../Aplikasi/Rute/DaftarRute.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';
import '../../../Bersama/Pengendali/PengendaliAutentikasi.dart';
import '../Komponen/TombolGoogleAuth.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  final Map<String, bool> _touched = {};
  final Map<String, String?> _errors = {};
  bool _showChecklist = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Map<String, bool> _passwordRules(String pw) {
    return {
      'Minimal 8 karakter': pw.length >= 8,
      'Mengandung huruf besar': RegExp(r'[A-Z]').hasMatch(pw),
      'Mengandung huruf kecil': RegExp(r'[a-z]').hasMatch(pw),
      'Mengandung angka': RegExp(r'[0-9]').hasMatch(pw),
      'Mengandung simbol': RegExp(r'[^A-Za-z0-9\s]').hasMatch(pw),
    };
  }

  String? _validateField(String key) {
    switch (key) {
      case 'name':
        if (_nameController.text.trim().isEmpty) return 'Nama lengkap wajib diisi.';
        return null;
      case 'email':
        final email = _emailController.text.trim();
        if (email.isEmpty) return 'Email wajib diisi.';
        if (!AuthController.emailRegex.hasMatch(email)) return 'Format email tidak valid.';
        return null;
      case 'phone':
        final phone = _phoneController.text.trim();
        if (phone.isEmpty) return 'Nomor HP / WhatsApp wajib diisi.';
        if (!AuthController.phone08Regex.hasMatch(phone)) {
          return 'Nomor HP harus diawali 08 dan terdiri dari 10-15 digit angka.';
        }
        return null;
      case 'password':
        final pw = _passwordController.text;
        if (pw.isEmpty) return 'Kata sandi wajib diisi.';
        final rules = _passwordRules(pw);
        if (rules.values.any((ok) => !ok)) return 'Kata sandi belum memenuhi persyaratan.';
        return null;
      case 'password_confirmation':
        final confirm = _confirmPasswordController.text;
        if (confirm.isEmpty) return 'Konfirmasi kata sandi wajib diisi.';
        if (confirm != _passwordController.text) {
          return 'Konfirmasi kata sandi tidak sama dengan kata sandi.';
        }
        return null;
      case 'address':
        if (_addressController.text.trim().isEmpty) return 'Alamat domisili wajib diisi.';
        return null;
      default:
        return null;
    }
  }

  void _onFieldChanged(String key) {
    setState(() {
      if (key == 'password') {
        _showChecklist = true;
      }
      if (_touched[key] == true) {
        _errors[key] = _validateField(key);
      }
      if (key == 'password' && _touched['password_confirmation'] == true) {
        _errors['password_confirmation'] = _validateField('password_confirmation');
      }
    });
  }

  void _onFieldUnfocused(String key) {
    setState(() {
      _touched[key] = true;
      if (key == 'password') _showChecklist = true;
      _errors[key] = _validateField(key);
    });
  }

  InputDecoration _fieldDecoration({
    required String label,
    required IconData icon,
    String? hint,
    String? errorText,
    Widget? suffixIcon,
  }) {
    final hasErr = errorText != null && errorText.isNotEmpty;
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
      suffixIcon: suffixIcon,
      errorText: hasErr ? errorText : null,
      errorMaxLines: 2,
      errorStyle: const TextStyle(color: AppTheme.error, fontSize: 12),
      enabledBorder: hasErr
          ? OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusMD),
              borderSide: const BorderSide(color: AppTheme.error, width: 1.4),
            )
          : null,
      focusedBorder: hasErr
          ? OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusMD),
              borderSide: const BorderSide(color: AppTheme.error, width: 1.8),
            )
          : null,
    );
  }

  Future<void> _handleRegister() async {
    const keys = ['name', 'email', 'phone', 'password', 'password_confirmation', 'address'];
    bool allValid = true;
    setState(() {
      _showChecklist = true;
      for (final key in keys) {
        _touched[key] = true;
        final err = _validateField(key);
        _errors[key] = err;
        if (err != null) allValid = false;
      }
    });

    if (!allValid) {
      HapticFeedback.heavyImpact();
      return;
    }

    final authCtrl = AuthController.to;
    final success = await authCtrl.register(
      name: _nameController.text.trim(),
      email: _emailController.text.trim(),
      password: _passwordController.text,
      passwordConfirmation: _confirmPasswordController.text,
      phone: _phoneController.text.trim(),
      address: _addressController.text.trim(),
    );

    if (success && mounted) {
      Get.offAllNamed(AppRoutes.home);
    } else if (mounted) {
      HapticFeedback.heavyImpact();
      if (authCtrl.fieldErrors.isNotEmpty) {
        setState(() {
          authCtrl.fieldErrors.forEach((k, v) {
            _touched[k] = true;
            _errors[k] = v;
          });
        });
      }
      final error = authCtrl.errorMessage.value ?? 'Pendaftaran gagal';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppTheme.error),
      );
    }
  }

  Widget _buildTrackedField({
    required String fieldKey,
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hint,
    TextInputType? keyboardType,
    int maxLines = 1,
    bool obscureText = false,
    Widget? suffixIcon,
  }) {
    return Focus(
      onFocusChange: (hasFocus) {
        if (!hasFocus) _onFieldUnfocused(fieldKey);
      },
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        maxLines: maxLines,
        obscureText: obscureText,
        onChanged: (_) => _onFieldChanged(fieldKey),
        decoration: _fieldDecoration(
          label: label,
          icon: icon,
          hint: hint,
          errorText: _errors[fieldKey],
          suffixIcon: suffixIcon,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authCtrl = AuthController.to;
    final isWide = MediaQuery.of(context).size.width >= 640;
    final rules = _passwordRules(_passwordController.text);

    final formContent = Padding(
      padding: EdgeInsets.all(isWide ? 28.0 : 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Buat Akun Jamaah Baru',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Pendaftaran publik secara otomatis mendaftarkan Anda sebagai Jamaah Masjid BGC.',
            style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
          ),
          const SizedBox(height: 20),
          const GoogleAuthButton(label: 'Daftar dengan Google'),
          const SizedBox(height: 16),
          _buildTrackedField(
            fieldKey: 'name',
            controller: _nameController,
            label: 'Nama Lengkap',
            icon: Icons.person_outline,
            hint: 'Masukkan nama lengkap',
          ),
          const SizedBox(height: 14),
          _buildTrackedField(
            fieldKey: 'email',
            controller: _emailController,
            label: 'Email Aktif',
            icon: Icons.email_outlined,
            hint: 'nama@email.com',
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 14),
          _buildTrackedField(
            fieldKey: 'phone',
            controller: _phoneController,
            label: 'No. HP / WhatsApp',
            icon: Icons.phone_outlined,
            hint: 'Contoh: 081234567890',
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 14),
          _buildTrackedField(
            fieldKey: 'password',
            controller: _passwordController,
            label: 'Kata Sandi',
            icon: Icons.lock_outline,
            hint: 'Buat kata sandi yang kuat',
            obscureText: _obscurePassword,
            suffixIcon: IconButton(
              icon: Icon(_obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
            ),
          ),
          if (_showChecklist) ...[
            const SizedBox(height: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: rules.entries.map((entry) {
                final ok = entry.value;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Icon(
                        ok ? Icons.check_circle_rounded : Icons.cancel_outlined,
                        size: 16,
                        color: ok ? const Color(0xFF059669) : AppTheme.error,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        entry.key,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: ok ? FontWeight.w600 : FontWeight.w400,
                          color: ok ? const Color(0xFF059669) : AppTheme.error,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 14),
          _buildTrackedField(
            fieldKey: 'password_confirmation',
            controller: _confirmPasswordController,
            label: 'Konfirmasi Kata Sandi',
            icon: Icons.lock_reset_outlined,
            hint: 'Ulangi kata sandi',
            obscureText: _obscureConfirm,
            suffixIcon: IconButton(
              icon: Icon(_obscureConfirm ? Icons.visibility_off_outlined : Icons.visibility_outlined),
              onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
            ),
          ),
          const SizedBox(height: 14),
          _buildTrackedField(
            fieldKey: 'address',
            controller: _addressController,
            label: 'Alamat Domisili',
            icon: Icons.home_outlined,
            hint: 'Blok, RT/RW, Desa/Kelurahan',
            maxLines: 2,
          ),
          const SizedBox(height: 22),
          Obx(
            () => SizedBox(
              height: 50,
              child: ElevatedButton(
                onPressed: authCtrl.isLoading.value ? null : _handleRegister,
                child: authCtrl.isLoading.value
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Daftar Sekarang', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('Sudah punya akun? ', style: Theme.of(context).textTheme.bodyMedium),
              GestureDetector(
                onTap: () => Get.offNamed(AppRoutes.login),
                child: Text(
                  'Masuk di sini',
                  style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        color: AppTheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: isWide ? const Color(0xFFF3F6F4) : null,
      appBar: AppBar(title: const Text('Daftar Akun Jamaah')),
      body: isWide
          ? Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Card(
                    elevation: 6,
                    shadowColor: Colors.black.withValues(alpha: 0.08),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppTheme.radiusLG),
                    ),
                    child: formContent,
                  ),
                ),
              ),
            )
          : SingleChildScrollView(child: formContent),
    );
  }
}
