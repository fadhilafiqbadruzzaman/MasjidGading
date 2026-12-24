// Tombol reusable untuk Sign In / Sign Up dengan Google + alur linking & lengkapi profil.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../Aplikasi/Rute/DaftarRute.dart';
import '../../../Bersama/Pengendali/PengendaliAutentikasi.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';

class GoogleAuthButton extends StatelessWidget {
  final String label;

  const GoogleAuthButton({
    super.key,
    required this.label,
  });

  Future<void> _handleGoogleAuth(BuildContext context) async {
    HapticFeedback.lightImpact();
    final authCtrl = AuthController.to;
    final result = await authCtrl.loginWithGoogle();

    if (!context.mounted) return;
    switch (result) {
      case GoogleAuthResult.success:
        Get.offAllNamed(AppRoutes.home);
        break;
      case GoogleAuthResult.needsProfileCompletion:
        Get.offAllNamed(AppRoutes.completeProfile);
        break;
      case GoogleAuthResult.needsLinking:
        Get.toNamed(AppRoutes.linkGoogle);
        break;
      case GoogleAuthResult.cancelled:
        break;
      case GoogleAuthResult.failed:
        if (authCtrl.errorMessage.value != null) {
          HapticFeedback.heavyImpact();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.error_outline, color: Colors.white, size: 18),
                  const SizedBox(width: AppTheme.spaceSM),
                  Expanded(child: Text(authCtrl.errorMessage.value!)),
                ],
              ),
              backgroundColor: AppTheme.error,
            ),
          );
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final authCtrl = AuthController.to;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: Divider()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceSM),
              child: Text(
                'atau',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppTheme.textMuted,
                    ),
              ),
            ),
            const Expanded(child: Divider()),
          ],
        ),
        const SizedBox(height: AppTheme.spaceMD),
        Obx(
          () => SizedBox(
            height: 50,
            child: OutlinedButton(
              onPressed: authCtrl.isLoading.value ? null : () => _handleGoogleAuth(context),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: Colors.grey.shade300),
                backgroundColor: Colors.white,
                foregroundColor: Colors.black87,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMD),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: const Text(
                      'G',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF4285F4),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTheme.spaceSM),
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
