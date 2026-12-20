// Controller GetX untuk mengatur perpindahan tab navigasi utama.
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../Aplikasi/Rute/DaftarRute.dart';

class NavigationController extends GetxController {
  static NavigationController get to => Get.find<NavigationController>();

  final RxInt currentIndex = 0.obs;

  void setTab(int index) {
    currentIndex.value = index;
  }

  void onItemTapped(int index, bool isAdmin) {
    HapticFeedback.selectionClick();
    if (index == 4 && isAdmin) {
      Get.toNamed(AppRoutes.adminHub);
      return;
    }
    currentIndex.value = index;
  }

  void goToHomeTab([int index = 0]) {
    currentIndex.value = index;
    if (Get.currentRoute != AppRoutes.home) {
      Get.offAllNamed(AppRoutes.home);
    }
  }
}

