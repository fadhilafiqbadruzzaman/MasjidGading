// Kerangka utama halaman dengan bottom navigation bar untuk tab inti.
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../Aplikasi/LayarBeranda.dart';
import '../../Inti/Tema/TemaAplikasi.dart';
import '../../Fitur/Pengumuman/Tampilan/LayarDaftarPengumuman.dart';
import '../../Fitur/Donasi/Tampilan/LayarDaftarKampanyeDonasi.dart';
import '../../Fitur/Kegiatan/Tampilan/LayarDaftarKegiatan.dart';
import '../../Fitur/Profil/Tampilan/LayarProfil.dart';
import '../Pengendali/PengendaliAutentikasi.dart';
import '../Pengendali/PengendaliNavigasi.dart';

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

      final bodyStack = IndexedStack(
        index: selectedIndex,
        children: _tabs,
      );

      if (isDesktop) {
        return Scaffold(
          backgroundColor: const Color(0xFFF3F6F4),
          body: Row(
            children: [
              NavigationRail(
                selectedIndex: selectedIndex,
                extended: width >= 1100,
                backgroundColor: Colors.white,
                indicatorColor: AppTheme.primary.withValues(alpha: 0.14),
                selectedIconTheme: const IconThemeData(color: AppTheme.primary),
                selectedLabelTextStyle: const TextStyle(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w700,
                ),
                onDestinationSelected: (idx) => navCtrl.onItemTapped(idx, isAdmin),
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
                  const NavigationRailDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home_rounded),
                    label: Text('Beranda'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(Icons.campaign_outlined),
                    selectedIcon: Icon(Icons.campaign_rounded),
                    label: Text('Warta'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(Icons.event_outlined),
                    selectedIcon: Icon(Icons.event_rounded),
                    label: Text('Kegiatan'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(Icons.favorite_outline_rounded),
                    selectedIcon: Icon(Icons.favorite_rounded),
                    label: Text('Donasi'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(lastIcon),
                    selectedIcon: Icon(lastSelectedIcon),
                    label: Text(lastLabel),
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
        body: bodyStack,
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 12,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: NavigationBar(
            selectedIndex: selectedIndex,
            onDestinationSelected: (idx) => navCtrl.onItemTapped(idx, isAdmin),
            animationDuration: AppTheme.durationNormal,
            height: 64,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Beranda',
              ),
              const NavigationDestination(
                icon: Icon(Icons.campaign_outlined),
                selectedIcon: Icon(Icons.campaign_rounded),
                label: 'Warta',
              ),
              const NavigationDestination(
                icon: Icon(Icons.event_outlined),
                selectedIcon: Icon(Icons.event_rounded),
                label: 'Kegiatan',
              ),
              const NavigationDestination(
                icon: Icon(Icons.favorite_outline_rounded),
                selectedIcon: Icon(Icons.favorite_rounded),
                label: 'Donasi',
              ),
              if (isAdmin)
                const NavigationDestination(
                  icon: Icon(Icons.admin_panel_settings_outlined),
                  selectedIcon: Icon(Icons.admin_panel_settings_rounded),
                  label: 'Kelola',
                )
              else if (isMarbot)
                const NavigationDestination(
                  icon: Icon(Icons.build_outlined),
                  selectedIcon: Icon(Icons.build_rounded),
                  label: 'Marbot',
                )
              else
                const NavigationDestination(
                  icon: Icon(Icons.person_outline_rounded),
                  selectedIcon: Icon(Icons.person_rounded),
                  label: 'Profil',
                ),
            ],
          ),
        ),
      );
    });
  }
}
