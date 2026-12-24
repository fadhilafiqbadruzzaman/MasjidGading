// Konfigurasi utama GetMaterialApp, tema Putih-Hijau, LenisScrollBehavior, binding awal, dan rute aplikasi.
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../Inti/Tema/TemaAplikasi.dart';
import '../Bersama/Pengendali/PengendaliAutentikasi.dart';
import '../Bersama/Pengendali/PengendaliNavigasi.dart';
import 'Rute/HalamanRute.dart';
import 'Rute/DaftarRute.dart';

class AppBindings extends Bindings {
  @override
  void dependencies() {
    Get.put<AuthController>(AuthController(), permanent: true);
    Get.put<NavigationController>(NavigationController(), permanent: true);
  }
}

class MasjidApp extends StatelessWidget {
  const MasjidApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'Masjid BGC',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      scrollBehavior: const LenisScrollBehavior(),
      transitionDuration: AppTheme.durationNormal,
      initialBinding: AppBindings(),
      initialRoute: AppRoutes.intro,
      getPages: AppPages.pages,
    );
  }
}
