// Halaman beranda utama: tampilkan ringkasan info, pengumuman, dan donasi terbaru.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import 'Rute/DaftarRute.dart';
import '../Inti/Jaringan/KlienApi.dart';
import '../Inti/Penyimpanan/LayananPenyimpananLokal.dart';
import '../Inti/Tema/TemaAplikasi.dart';
import '../Inti/Utilitas/FormatTanggal.dart';
import '../Fitur/Pengumuman/Model/ModelPengumuman.dart';
import '../Fitur/Donasi/Model/ModelKampanyeDonasi.dart';
import '../Bersama/Pengendali/PengendaliAutentikasi.dart';
import '../Bersama/Komponen/InteraksiMikro.dart';
import '../Bersama/Komponen/KomponenAntarmuka.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  List<AnnouncementModel> _announcements = [];
  List<DonationCampaignModel> _campaigns = [];
  Set<int> _bookmarkedIds = {};
  bool _isLoading = true;
  bool _isOfflineCached = false;
  late AnimationController _headerController;
  late Animation<double> _headerOpacity;

  @override
  void initState() {
    super.initState();
    _headerController = AnimationController(
      vsync: this,
      duration: AppTheme.durationSlow,
    );
    _headerOpacity = CurvedAnimation(
      parent: _headerController,
      curve: Curves.easeOut,
    );
    _headerController.forward();

    // 1. Langsung muat dari penyimpanan HP (offline-first) agar render instan
    _loadFromLocalStorage().then((_) {
      // 2. Refresh data dari server di latar belakang jika online
      _fetchHomeData();
    });
  }

  @override
  void dispose() {
    _headerController.dispose();
    super.dispose();
  }

  /// Membaca data langsung dari memori/storage HP pengguna
  Future<void> _loadFromLocalStorage() async {
    try {
      final storage = await LocalStorageService.getInstance();
      final cachedAnn = storage.getList(LocalStorageService.keyAnnouncements);
      final cachedCamp = storage.getList(LocalStorageService.keyCampaigns);
      final bookmarks = storage.getBookmarks().toSet();

      if (mounted) {
        setState(() {
          _bookmarkedIds = bookmarks;
          if (cachedAnn.isNotEmpty) {
            _announcements = cachedAnn.map((e) => AnnouncementModel.fromJson(e)).toList();
          }
          if (cachedCamp.isNotEmpty) {
            _campaigns = cachedCamp.map((e) => DonationCampaignModel.fromJson(e)).toList();
          }
          if (cachedAnn.isNotEmpty || cachedCamp.isNotEmpty) {
            _isLoading = false;
            _isOfflineCached = true;
          }
        });
      }
    } catch (_) {
      // Tetap lanjutkan ke network fetch
    }
  }

  Future<void> _fetchHomeData() async {
    try {
      final annRes = await ApiClient().dio.get('/announcements?per_page=5');
      final donRes = await ApiClient().dio.get('/donation-campaigns?per_page=3');

      final storage = await LocalStorageService.getInstance();

      if (mounted) {
        setState(() {
          if (annRes.data['success'] == true) {
            final annList = annRes.data['data']['data'] as List? ?? [];
            if (annList.isNotEmpty) {
              _announcements = annList.map((e) => AnnouncementModel.fromJson(e)).toList();
              // Simpan ke storage HP
              storage.saveData(LocalStorageService.keyAnnouncements, annList);
            }
          }
          if (donRes.data['success'] == true) {
            final donList = donRes.data['data']['data'] as List? ?? [];
            if (donList.isNotEmpty) {
              _campaigns = donList.map((e) => DonationCampaignModel.fromJson(e)).toList();
              // Simpan ke storage HP
              storage.saveData(LocalStorageService.keyCampaigns, donList);
            }
          }
          _isLoading = false;
          _isOfflineCached = false;
        });
        await storage.updateLastSync();
      }
    } catch (_) {
      // Jika jaringan gagal, data dari storage HP tetap tampil sempurna
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authCtrl = AuthController.to;
    final padding = MediaQuery.of(context).padding;

    return Obx(() {
      final user = authCtrl.user.value;

      return Scaffold(
      body: RefreshIndicator(
        color: AppTheme.primary,
        onRefresh: _fetchHomeData,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // ─── Hero Header ──────────────────────────────────────
            SliverToBoxAdapter(
              child: FadeTransition(
                opacity: _headerOpacity,
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppTheme.primaryDark, AppTheme.primary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(AppTheme.radiusXL),
                      bottomRight: Radius.circular(AppTheme.radiusXL),
                    ),
                  ),
                  padding: EdgeInsets.only(
                    top: padding.top + AppTheme.spaceMD,
                    left: AppTheme.spaceMD,
                    right: AppTheme.spaceMD,
                    bottom: AppTheme.spaceLG,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Top bar
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(AppTheme.spaceSM),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                                ),
                                child: const Icon(Icons.mosque_rounded, color: Colors.white, size: 22),
                              ),
                              const SizedBox(width: AppTheme.spaceSM + 2),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Masjid BGC',
                                    style: Theme.of(context).textTheme.titleLarge!.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    'Bukit Gading Cisoka, Tangerang',
                                    style: Theme.of(context).textTheme.labelSmall!.copyWith(
                                      color: Colors.white.withOpacity(0.75),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          if (user != null)
                            BouncyPress(
                              onTap: () => Get.toNamed(AppRoutes.profile),
                              child: (user.avatar != null && user.avatar!.isNotEmpty)
                                  ? CircleAvatar(
                                      radius: 20,
                                      backgroundImage: NetworkImage(user.avatar!),
                                    )
                                  : CircleAvatar(
                                      radius: 20,
                                      backgroundColor: Colors.white.withValues(alpha: 0.2),
                                      child: Text(
                                        user.name.isNotEmpty ? user.name[0].toUpperCase() : 'U',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                            )
                          else
                            BouncyPress(
                              onTap: () => Get.toNamed(AppRoutes.login),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppTheme.spaceSM + 4,
                                  vertical: AppTheme.spaceXS + 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                                  border: Border.all(color: Colors.white.withOpacity(0.4)),
                                ),
                                child: Text(
                                  'Masuk',
                                  style: Theme.of(context).textTheme.labelLarge!.copyWith(color: Colors.white),
                                ),
                              ),
                            ),
                        ],
                      ),

                      const SizedBox(height: AppTheme.spaceMD + 4),

                      // Greeting
                      Text(
                        user != null ? 'Assalamu\'alaikum, ${user.name.split(' ').first} 👋' : 'Assalamu\'alaikum, Jamaah 👋',
                        style: Theme.of(context).textTheme.headlineSmall!.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),

                      const SizedBox(height: AppTheme.spaceSM),

                      // Prayer times
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTheme.spaceMD,
                          vertical: AppTheme.spaceSM + 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(AppTheme.radiusMD),
                          border: Border.all(color: Colors.white.withOpacity(0.2)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: const [
                            _PrayerItem('Subuh', '04:24'),
                            _PrayerItem('Dzuhur', '11:48'),
                            _PrayerItem('Ashar', '14:58'),
                            _PrayerItem('Maghrib', '17:54'),
                            _PrayerItem('Isya', '19:04'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            if (kIsWeb)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppTheme.spaceMD,
                    AppTheme.spaceMD,
                    AppTheme.spaceMD,
                    0,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(AppTheme.spaceMD),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(AppTheme.radiusMD),
                      border: Border.all(
                        color: AppTheme.primary.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.primary,
                            borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                          ),
                          child: const Icon(
                            Icons.android_rounded,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: AppTheme.spaceSM + 4),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Aplikasi Android Masjid BGC',
                                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.primaryDark,
                                    ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Install APK langsung di HP Android Anda untuk pengalaman lebih cepat.',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: AppTheme.textMuted,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppTheme.spaceSM),
                        ElevatedButton.icon(
                          onPressed: () {
                            launchUrl(
                              Uri.parse('/MasjidBGC.apk'),
                              webOnlyWindowName: '_blank',
                            );
                          },
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: const Text('Download APK'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // ─── Offline Storage Active Indicator ─────────────────
            if (_isOfflineCached)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(AppTheme.spaceMD, AppTheme.spaceSM, AppTheme.spaceMD, 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceSM + 2, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.offline_pin_rounded, size: 16, color: Color(0xFF047857)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Data tersimpan di HP. Dapat diakses lancar tanpa kuota internet.',
                            style: TextStyle(fontSize: 11, color: const Color(0xFF065F46), fontWeight: FontWeight.w500),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),


            // ─── Admin Banner ─────────────────────────────────────
            if (user != null && user.isAdmin)
              SliverToBoxAdapter(
                child: StaggeredSlideFade(
                  index: 1,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppTheme.spaceMD,
                      AppTheme.spaceMD,
                      AppTheme.spaceMD,
                      0,
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(AppTheme.spaceMD),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Colors.amber.shade800, Colors.amber.shade600],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(AppTheme.radiusLG),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.amber.shade700.withOpacity(0.35),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.shield_rounded, color: Colors.white, size: 18),
                              const SizedBox(width: AppTheme.spaceSM),
                              Text(
                                user.role == 'super_admin' ? 'AKSES SUPER ADMIN' : 'AKSES ADMIN MASJID',
                                style: Theme.of(context).textTheme.labelLarge!.copyWith(
                                  color: Colors.white,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppTheme.spaceXS),
                          Text(
                            'Kelola warta, kegiatan, donasi, kas, dan verifikasi permohonan bansos.',
                            style: Theme.of(context).textTheme.bodySmall!.copyWith(
                              color: Colors.white.withOpacity(0.9),
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: AppTheme.spaceSM + 4),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: Colors.amber.shade800,
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                                ),
                              ),
                              icon: const Icon(Icons.admin_panel_settings_rounded, size: 18),
                              label: const Text(
                                'Buka Panel Admin & CRUD',
                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                              onPressed: () {
                                HapticFeedback.lightImpact();
                                Get.toNamed(AppRoutes.adminHub);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),


            // ─── Quick Access Grid ────────────────────────────────
            SliverToBoxAdapter(
              child: StaggeredSlideFade(
                index: 2,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppTheme.spaceMD,
                    AppTheme.spaceMD,
                    AppTheme.spaceMD,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Layanan Masjid',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: AppTheme.spaceSM + 4),
                      _buildQuickAccessGrid(context, user),
                    ],
                  ),
                ),
              ),

            ),

            // ─── Marbot Card ──────────────────────────────────────
            if (user != null && (user.isMarbot || user.isAdmin))
              SliverToBoxAdapter(
                child: StaggeredSlideFade(
                  index: 3,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppTheme.spaceMD,
                      AppTheme.spaceSM,
                      AppTheme.spaceMD,
                      0,
                    ),
                    child: BouncyPress(
                      onTap: () => Get.toNamed(AppRoutes.marbotTasks),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(AppTheme.radiusMD),
                          border: Border.all(color: Colors.orange.shade200),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: AppTheme.spaceMD,
                            vertical: AppTheme.spaceXS,
                          ),
                          leading: CircleAvatar(
                            backgroundColor: Colors.orange.shade100,
                            child: const Icon(Icons.build_rounded, color: Colors.orange),
                          ),
                          title: Text(
                            'Operasional Marbot',
                            style: Theme.of(context).textTheme.titleSmall!.copyWith(
                              color: Colors.orange.shade800,
                            ),
                          ),
                          subtitle: Text(
                            'Lihat tugas pemeliharaan & lapor fasilitas',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: Colors.orange.shade600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),


            // ─── Latest Announcements ─────────────────────────────
            SliverToBoxAdapter(
              child: StaggeredSlideFade(
                index: 4,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppTheme.spaceMD,
                    AppTheme.spaceLG,
                    AppTheme.spaceMD,
                    0,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Warta & Pengumuman',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(width: 8),
                          const PulsingBadge(
                            child: Icon(Icons.circle, color: Color(0xFF10B981), size: 10),
                          ),
                        ],
                      ),
                      TextButton(
                        onPressed: () => Get.toNamed(AppRoutes.announcements),
                        child: const Text('Lihat Semua'),
                      ),
                    ],
                  ),
                ),
              ),

            ),

            if (_isLoading && _announcements.isEmpty)
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (_, __) => const Padding(
                    padding: EdgeInsets.symmetric(horizontal: AppTheme.spaceMD, vertical: AppTheme.spaceXS),
                    child: ShimmerCard(),
                  ),
                  childCount: 3,
                ),
              )
            else if (_announcements.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceMD),
                  child: EmptyState(
                    icon: Icons.campaign_outlined,
                    title: 'Belum Ada Pengumuman',
                    subtitle: 'Belum ada warta baru. Periksa kembali nanti.',
                  ),
                ),
              )
            else
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final item = _announcements[index];
                    return StaggeredSlideFade(
                      index: index + 5,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceMD, vertical: 4),
                        child: BouncyCard(
                          onTap: () => Get.toNamed(AppRoutes.announcementDetail, arguments: item),
                          padding: const EdgeInsets.all(AppTheme.spaceMD),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(AppTheme.spaceSM),
                                decoration: BoxDecoration(
                                  color: AppTheme.primary.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                                ),
                                child: const Icon(Icons.campaign_rounded, color: AppTheme.primary, size: 22),
                              ),
                              const SizedBox(width: AppTheme.spaceMD),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.title,
                                      style: Theme.of(context).textTheme.titleSmall!.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      item.content,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                                        color: AppTheme.textMuted,
                                        height: 1.4,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Icon(Icons.access_time_rounded, size: 12, color: Colors.grey.shade500),
                                        const SizedBox(width: 4),
                                        Text(
                                          DateFormatter.format(item.publishedAt),
                                          style: Theme.of(context).textTheme.labelSmall,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              BouncyBookmarkButton(
                                initialIsBookmarked: _bookmarkedIds.contains(item.id),
                                onChanged: (bookmarked) async {
                                  final storage = await LocalStorageService.getInstance();
                                  await storage.toggleBookmark(item.id);
                                  if (mounted) {
                                    setState(() {
                                      if (bookmarked) {
                                        _bookmarkedIds.add(item.id);
                                      } else {
                                        _bookmarkedIds.remove(item.id);
                                      }
                                    });
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                  childCount: _announcements.length,
                ),
              ),

            // ─── Donation Campaigns ───────────────────────────────
            SliverToBoxAdapter(
              child: StaggeredSlideFade(
                index: 8,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppTheme.spaceMD,
                    AppTheme.spaceLG,
                    AppTheme.spaceMD,
                    0,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Program Infaq Pilihan',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      TextButton(
                        onPressed: () => Get.toNamed(AppRoutes.donations),
                        child: const Text('Lihat Semua'),
                      ),
                    ],
                  ),
                ),
              ),

            ),

            if (_isLoading && _campaigns.isEmpty)
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (_, __) => const Padding(
                    padding: EdgeInsets.symmetric(horizontal: AppTheme.spaceMD, vertical: AppTheme.spaceXS),
                    child: ShimmerCard(),
                  ),
                  childCount: 2,
                ),
              )
            else if (_campaigns.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceMD),
                  child: EmptyState(
                    icon: Icons.favorite_outline_rounded,
                    title: 'Belum Ada Program Donasi',
                  ),
                ),
              )
            else
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final camp = _campaigns[index];
                    return StaggeredSlideFade(
                      index: index + 9,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceMD, vertical: 4),
                        child: BouncyCard(
                          padding: const EdgeInsets.all(AppTheme.spaceMD),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                camp.title,
                                style: Theme.of(context).textTheme.titleMedium!.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: AppTheme.spaceSM),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                                child: LinearProgressIndicator(
                                  value: (camp.progressPercentage / 100).clamp(0.0, 1.0),
                                  backgroundColor: const Color(0xFFE8F5E9),
                                  color: AppTheme.secondary,
                                  minHeight: 8,
                                ),
                              ),
                              const SizedBox(height: AppTheme.spaceSM),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Terkumpul',
                                        style: Theme.of(context).textTheme.labelSmall,
                                      ),
                                      AnimatedCounterText(
                                        value: camp.collectedAmount,
                                        isCurrency: true,
                                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                                          color: AppTheme.primary,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppTheme.spaceSM,
                                      vertical: AppTheme.spaceXS,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primary.withOpacity(0.08),
                                      borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                                    ),
                                    child: Text(
                                      '${camp.progressPercentage.toStringAsFixed(0)}%',
                                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                                        color: AppTheme.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppTheme.spaceSM + 4),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    Get.toNamed(AppRoutes.donate, arguments: camp);
                                  },
                                  child: const Text('Salurkan Donasi'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                  childCount: _campaigns.length,
                ),
              ),

            // Bottom padding
            const SliverToBoxAdapter(
              child: SizedBox(height: AppTheme.spaceXXL),
            ),
          ],
        ),
      ),
    );
    });
  }

  Widget _buildQuickAccessGrid(BuildContext context, dynamic user) {
    final size = MediaQuery.of(context).size;
    final crossAxisCount = size.width < 360 ? 3 : 4;

    final items = [
      if (user != null && user.isAdmin)
        _QuickItem(Icons.admin_panel_settings_rounded, 'Kelola', '/admin-hub', Colors.amber.shade700),
      _QuickItem(Icons.campaign_rounded, 'Pengumuman', '/announcements', Colors.teal.shade600),
      _QuickItem(Icons.event_rounded, 'Kegiatan', '/events', Colors.indigo.shade500),
      _QuickItem(Icons.favorite_rounded, 'Donasi', '/donations', Colors.red.shade500),
      _QuickItem(Icons.account_balance_wallet_rounded, 'Keuangan', '/finance', Colors.teal.shade700),
      _QuickItem(Icons.build_rounded, 'Lapor Kerusakan', '/facility-report', Colors.orange.shade700),
      _QuickItem(Icons.volunteer_activism_rounded, 'Zakat', '/zakat', Colors.amber.shade800),
      _QuickItem(Icons.pets_rounded, 'Qurban', '/qurban', Colors.brown.shade600),
      _QuickItem(Icons.handshake_rounded, 'Bansos', '/social', Colors.green.shade700),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: AppTheme.spaceSM,
        crossAxisSpacing: AppTheme.spaceSM,
        childAspectRatio: 0.9,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return StaggeredSlideFade(
          index: index,
          child: BouncyPress(
            onTap: () {
              HapticFeedback.selectionClick();
              Get.toNamed(item.route);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: item.color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(AppTheme.radiusMD),
                  ),
                  child: Icon(item.icon, color: item.color, size: 24),
                ),
                const SizedBox(height: AppTheme.spaceXS),
                Text(
                  item.label,
                  style: Theme.of(context).textTheme.labelSmall!.copyWith(
                    color: AppTheme.textBody,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _QuickItem {
  final IconData icon;
  final String label;
  final String route;
  final Color color;
  const _QuickItem(this.icon, this.label, this.route, this.color);
}

class _PrayerItem extends StatelessWidget {
  final String name;
  final String time;

  const _PrayerItem(this.name, this.time);

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          style: TextStyle(
            color: Colors.white.withOpacity(0.78),
            fontSize: 10,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          time,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}
