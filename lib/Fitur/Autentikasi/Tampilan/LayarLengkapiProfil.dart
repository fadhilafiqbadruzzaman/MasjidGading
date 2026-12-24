// Halaman wajib lengkapi profil (No. HP 08... & alamat) untuk pengguna baru Google.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../Aplikasi/Rute/DaftarRute.dart';
import '../../../Bersama/Pengendali/PengendaliAutentikasi.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';

class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({super.key});

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final Map<String, bool> _touched = {};
  final Map<String, String?> _errors = {};

  @override
  void initState() {
    super.initState();
    final u = AuthController.to.user.value;
    if (u != null) {
      _phoneController.text = u.phone ?? '';
      _addressController.text = u.address ?? '';
    }
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  String? _validate(String key) {
    if (key == 'phone') {
      final p = _phoneController.text.trim();
      if (p.isEmpty) return 'Nomor HP / WhatsApp wajib diisi.';
      if (!AuthController.phone08Regex.hasMatch(p)) {
        return 'Nomor HP harus diawali 08 dan terdiri dari 10-15 digit angka.';
      }
      return null;
    }
    if (key == 'address') {
      if (_addressController.text.trim().isEmpty) return 'Alamat domisili wajib diisi.';
      return null;
    }
    return null;
  }

  Future<void> _submit() async {
    setState(() {
      _touched['phone'] = true;
      _touched['address'] = true;
      _errors['phone'] = _validate('phone');
      _errors['address'] = _validate('address');
    });
    if (_errors['phone'] != null || _errors['address'] != null) {
      HapticFeedback.heavyImpact();
      return;
    }

    final authCtrl = AuthController.to;
    final ok = await authCtrl.completeProfile(
      phone: _phoneController.text.trim(),
      address: _addressController.text.trim(),
    );

    if (ok && mounted) {
      Get.offAllNamed(AppRoutes.home);
    } else if (mounted) {
      if (authCtrl.fieldErrors.isNotEmpty) {
        setState(() {
          authCtrl.fieldErrors.forEach((k, v) {
            _touched[k] = true;
            _errors[k] = v;
          });
        });
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(authCtrl.errorMessage.value ?? 'Gagal menyimpan profil.'),
          backgroundColor: AppTheme.error,
        ),
      );
    }
  }

  InputDecoration _dec(String label, IconData icon, String? hint, String? err) {
    final hasErr = err != null && err.isNotEmpty;
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
      errorText: hasErr ? err : null,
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

  @override
  Widget build(BuildContext context) {
    final authCtrl = AuthController.to;
    final u = authCtrl.user.value;

    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Lengkapi Profil'),
          automaticallyImplyLeading: false,
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFA7F3D0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      u?.name ?? 'Jamaah',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF064E3B)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      u?.email ?? '',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF047857)),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Silakan lengkapi nomor HP/WA aktif dan alamat domisili untuk melanjutkan ke Beranda.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF065F46)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Focus(
                onFocusChange: (focus) {
                  if (!focus) {
                    setState(() {
                      _touched['phone'] = true;
                      _errors['phone'] = _validate('phone');
                    });
                  }
                },
                child: TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  onChanged: (_) {
                    if (_touched['phone'] == true) {
                      setState(() => _errors['phone'] = _validate('phone'));
                    }
                  },
                  decoration: _dec('No. HP / WA', Icons.phone_outlined, 'Contoh: 081234567890', _errors['phone']),
                ),
              ),
              const SizedBox(height: 16),
              Focus(
                onFocusChange: (focus) {
                  if (!focus) {
                    setState(() {
                      _touched['address'] = true;
                      _errors['address'] = _validate('address');
                    });
                  }
                },
                child: TextFormField(
                  controller: _addressController,
                  maxLines: 3,
                  onChanged: (_) {
                    if (_touched['address'] == true) {
                      setState(() => _errors['address'] = _validate('address'));
                    }
                  },
                  decoration: _dec('Alamat Domisili', Icons.home_outlined, 'Blok, RT/RW, Desa/Kelurahan', _errors['address']),
                ),
              ),
              const SizedBox(height: 24),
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
                        : const Text('Simpan & Masuk ke Beranda', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () async {
                  await authCtrl.logout();
                  Get.offAllNamed(AppRoutes.login);
                },
                child: const Text('Keluar dari akun ini', style: TextStyle(color: AppTheme.error)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

