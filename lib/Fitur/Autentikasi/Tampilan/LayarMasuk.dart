// Halaman login pengguna dengan email dan password.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../Aplikasi/Rute/DaftarRute.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';
import '../../../Bersama/Pengendali/PengendaliAutentikasi.dart';
import '../Komponen/TombolGoogleAuth.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(vsync: this, duration: AppTheme.durationSlow);
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _animController.forward();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _animController.dispose();
    super.dispose();
  }

  void _handleLogin() async {
    if (!_formKey.currentState!.validate()) {
      HapticFeedback.heavyImpact();
      return;
    }
    HapticFeedback.lightImpact();

    final authCtrl = AuthController.to;
    final success = await authCtrl.login(
      _emailController.text.trim(),
      _passwordController.text,
    );

    if (success && mounted) {
      Get.offAllNamed(AppRoutes.home);
      if (authCtrl.needsProfileCompletion()) {
        Get.offAllNamed(AppRoutes.completeProfile);
      } else {
        Get.offAllNamed(AppRoutes.home);
      }
    } else if (mounted) {
      HapticFeedback.heavyImpact();
      final error = authCtrl.errorMessage.value ?? 'Login gagal';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.error_outline, color: Colors.white, size: 18),
              const SizedBox(width: AppTheme.spaceSM),
              Expanded(child: Text(error)),
            ],
          ),
          backgroundColor: AppTheme.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authCtrl = AuthController.to;
    final padding = MediaQuery.of(context).padding;
    final isWide = MediaQuery.of(context).size.width >= 640;

    final formSection = Padding(
      padding: EdgeInsets.fromLTRB(
        isWide ? AppTheme.spaceLG : AppTheme.spaceMD,
        AppTheme.spaceLG,
        isWide ? AppTheme.spaceLG : AppTheme.spaceMD,
        AppTheme.spaceLG,
      ),
      child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Masuk ke Akun',
                        style: Theme.of(context).textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppTheme.spaceXS),
                      Text(
                        'Masuk untuk mengakses donasi, kegiatan, dan layanan jamaah.',
                        style: Theme.of(context).textTheme.bodyMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppTheme.spaceLG),

                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Alamat Email',
                          hintText: 'contoh@email.com',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) return 'Email wajib diisi';
                          if (!value.contains('@')) return 'Format email tidak valid';
                          return null;
                        },
                      ),

                      const SizedBox(height: AppTheme.spaceMD),

                      TextFormField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _handleLogin(),
                        decoration: InputDecoration(
                          labelText: 'Kata Sandi',
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                            ),
                            onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) return 'Kata sandi wajib diisi';
                          return null;
                        },
                      ),

                      const SizedBox(height: AppTheme.spaceLG),

                      Obx(
                        () => AnimatedContainer(
                          duration: AppTheme.durationFast,
                          child: SizedBox(
                            height: 50,
                            child: ElevatedButton(
                              onPressed: authCtrl.isLoading.value ? null : _handleLogin,
                              child: authCtrl.isLoading.value
                                  ? const SizedBox(
                                      height: 22,
                                      width: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('Masuk', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: AppTheme.spaceMD),

                      const GoogleAuthButton(label: 'Masuk dengan Google'),

                      const SizedBox(height: AppTheme.spaceMD),

                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Belum punya akun? ',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          GestureDetector(
                            onTap: () => Get.toNamed(AppRoutes.register),
                            child: Text(
                              'Daftar di sini',
                              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                                color: AppTheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (kIsWeb) ...[
                        const SizedBox(height: AppTheme.spaceMD),
                        TextButton.icon(
                          onPressed: () {
                            launchUrl(
                              Uri.parse('/MasjidBGC.apk'),
                              webOnlyWindowName: '_blank',
                            );
                          },
                          icon: const Icon(Icons.android_rounded, size: 18),
                          label: const Text('Download Aplikasi Android (APK)'),
                        ),
                      ],
                    ],
                  ),
                ),
              );

    final headerBanner = Container(
      width: double.infinity,
      padding: EdgeInsets.only(
        top: (isWide ? 0 : padding.top) + AppTheme.spaceLG,
        bottom: isWide ? AppTheme.spaceLG : AppTheme.spaceXXL,
        left: AppTheme.spaceMD,
        right: AppTheme.spaceMD,
      ),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primaryDark, AppTheme.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: isWide
            ? const BorderRadius.only(
                topLeft: Radius.circular(AppTheme.radiusLG),
                topRight: Radius.circular(AppTheme.radiusLG),
              )
            : const BorderRadius.only(
                bottomLeft: Radius.circular(AppTheme.spaceXXL),
                bottomRight: Radius.circular(AppTheme.spaceXXL),
              ),
      ),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.mosque_rounded, size: 40, color: Colors.white),
          ),
          const SizedBox(height: AppTheme.spaceSM),
          Text(
            'Masjid BGC',
            style: Theme.of(context).textTheme.headlineMedium!.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppTheme.spaceXS),
          Text(
            'Bukit Gading Cisoka, Tangerang',
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: Colors.white.withValues(alpha: 0.78),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: isWide ? const Color(0xFFF3F6F4) : null,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: isWide
            ? Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTheme.spaceMD,
                    vertical: AppTheme.spaceLG,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Card(
                      elevation: 6,
                      shadowColor: Colors.black.withValues(alpha: 0.08),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTheme.radiusLG),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [headerBanner, formSection],
                      ),
                    ),
                  ),
                ),
              )
            : SingleChildScrollView(
                child: Column(
                  children: [headerBanner, formSection],
                ),
              ),
      ),
    );
  }
}
