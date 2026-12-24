// Kerangka utama halaman dengan Morphing White & Green Bottom Navigation Bar.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../Aplikasi/LayarBeranda.dart';
import '../../Aplikasi/Rute/DaftarRute.dart';
import '../../Inti/Tema/TemaAplikasi.dart';
import '../../Fitur/Pengumuman/Tampilan/LayarDaftarPengumuman.dart';
import '../../Fitur/Donasi/Tampilan/LayarDaftarKampanyeDonasi.dart';
import '../../Fitur/Kegiatan/Tampilan/LayarDaftarKegiatan.dart';
import '../../Fitur/Profil/Tampilan/LayarProfil.dart';
import '../Pengendali/PengendaliAutentikasi.dart';
import '../Pengendali/PengendaliNavigasi.dart';
import 'InteraksiMikro.dart';

class AppScaffold extends StatelessWidget {
  const AppScaffold({super.key});

  static const List<Widget> _tabs = [
    HomeScreen(),
    AnnouncementListScreen(),
    EventListScreen(),
    DonationCampaignListScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final authCtrl = AuthController.to;
    final navCtrl = NavigationController.to;

    return Obx(() {
      final user = authCtrl.user.value;
      if (user != null && authCtrl.needsProfileCompletion(user)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (Get.currentRoute != AppRoutes.completeProfile) {
            Get.offAllNamed(AppRoutes.completeProfile);
          }
        });
      }
      final isAdmin = user?.isAdmin == true;
      final isMarbot = user?.isMarbot == true;
      final selectedIndex = navCtrl.currentIndex.value;
      final width = MediaQuery.of(context).size.width;
      final isDesktop = width >= 800;

      final lastLabel = isAdmin
          ? 'Kelola'
          : isMarbot
              ? 'Marbot'
              : 'Profil';
      final lastIcon = isAdmin
          ? Icons.admin_panel_settings_outlined
          : isMarbot
              ? Icons.build_outlined
              : Icons.person_outline_rounded;
      final lastSelectedIcon = isAdmin
          ? Icons.admin_panel_settings_rounded
          : isMarbot
              ? Icons.build_rounded
              : Icons.person_rounded;

      final navSpecs = <({IconData icon, IconData activeIcon, String label})>[
        (icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'Beranda'),
        (icon: Icons.campaign_outlined, activeIcon: Icons.campaign_rounded, label: 'Warta'),
        (icon: Icons.event_outlined, activeIcon: Icons.event_rounded, label: 'Kegiatan'),
        (icon: Icons.favorite_outline_rounded, activeIcon: Icons.favorite_rounded, label: 'Donasi'),
        (icon: lastIcon, activeIcon: lastSelectedIcon, label: lastLabel),
      ];

      final bodyStack = IndexedStack(
        index: selectedIndex,
        children: _tabs,
      );

      if (isDesktop) {
        return Scaffold(
          backgroundColor: Colors.white,
          body: Row(
            children: [
              NavigationRail(
                selectedIndex: selectedIndex,
                extended: width >= 1100,
                backgroundColor: Colors.white,
                indicatorColor: AppTheme.softGreen,
                selectedIconTheme: const IconThemeData(color: AppTheme.primary),
                selectedLabelTextStyle: const TextStyle(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w800,
                ),
                onDestinationSelected: (idx) => navCtrl.onItemTapped(idx, isAdmin, isMarbot: isMarbot),
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppTheme.primary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.mosque_rounded, color: Colors.white, size: 22),
                      ),
                      if (width >= 1100) ...[
                        const SizedBox(width: 10),
                        const Text(
                          'Masjid BGC',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                destinations: [
                  for (final spec in navSpecs)
                    NavigationRailDestination(
                      icon: Icon(spec.icon),
                      selectedIcon: Icon(spec.activeIcon),
                      label: Text(spec.label),
                    ),
                ],
              ),
              const VerticalDivider(width: 1, thickness: 1),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1080),
                    child: bodyStack,
                  ),
                ),
              ),
            ],
          ),
        );
      }

      return Scaffold(
        backgroundColor: Colors.white,
        body: bodyStack,
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppTheme.divider, width: 1.1)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: List.generate(navSpecs.length, (idx) {
                  final spec = navSpecs[idx];
                  final isSelected = selectedIndex == idx;
                  return Expanded(
                    child: BouncyPress(
                      scaleFactor: 0.93,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        navCtrl.onItemTapped(idx, isAdmin, isMarbot: isMarbot);
                      },
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MorphContainer(
                            padding: EdgeInsets.symmetric(
                              horizontal: isSelected ? 16 : 10,
                              vertical: 5,
                            ),
                            color: isSelected ? AppTheme.primary : Colors.transparent,
                            borderRadius: BorderRadius.circular(isSelected ? 20 : 12),
                            child: Icon(
                              isSelected ? spec.activeIcon : spec.icon,
                              size: 21,
                              color: isSelected ? Colors.white : AppTheme.textMuted,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            spec.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                              color: isSelected ? AppTheme.primary : AppTheme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      );
    });
  }
}
