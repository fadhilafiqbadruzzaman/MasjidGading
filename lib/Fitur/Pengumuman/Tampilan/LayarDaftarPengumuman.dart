// Halaman daftar seluruh pengumuman yang dipublikasikan.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../Aplikasi/Rute/DaftarRute.dart';
import '../../../Inti/Jaringan/KlienApi.dart';
import '../../../Inti/Penyimpanan/LayananPenyimpananLokal.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';
import '../../../Inti/Utilitas/FormatTanggal.dart';
import '../../../Bersama/Komponen/InteraksiMikro.dart';
import '../../../Bersama/Komponen/KomponenAntarmuka.dart';
import '../Model/ModelPengumuman.dart';

class AnnouncementListScreen extends StatefulWidget {
  const AnnouncementListScreen({super.key});

  @override
  State<AnnouncementListScreen> createState() => _AnnouncementListScreenState();
}

class _AnnouncementListScreenState extends State<AnnouncementListScreen> {
  List<AnnouncementModel> _announcements = [];
  bool _isLoading = true;
  bool _isOfflineCached = false;
  String? _error;
  Set<int> _bookmarkedIds = {};
  bool _showFavoritesOnly = false;

  @override
  void initState() {
    super.initState();
    _loadBookmarks();
    _loadFromStorage().then((_) => _fetchAnnouncements());
  }

  Future<void> _loadBookmarks() async {
    try {
      final storage = await LocalStorageService.getInstance();
      if (mounted) {
        setState(() {
          _bookmarkedIds = storage.getBookmarks().toSet();
        });
      }
    } catch (_) {}
  }

  Future<void> _loadFromStorage() async {
    try {
      final storage = await LocalStorageService.getInstance();
      final cachedList = storage.getList(LocalStorageService.keyAnnouncements);
      if (cachedList.isNotEmpty && mounted) {
        setState(() {
          _announcements = cachedList.map((e) => AnnouncementModel.fromJson(e)).toList();
          _isLoading = false;
          _isOfflineCached = true;
        });
      }
    } catch (_) {}
  }

  Future<void> _fetchAnnouncements() async {
    try {
      final response = await ApiClient().dio.get('/announcements?per_page=30');
      if (response.data['success'] == true) {
        final raw = response.data['data'];
        final list = raw is List ? raw : (raw is Map && raw['data'] is List ? raw['data'] as List : const []);
        if (mounted) {
          final storage = await LocalStorageService.getInstance();
          await storage.saveData(LocalStorageService.keyAnnouncements, list);
          setState(() {
            _announcements = list.map((e) => AnnouncementModel.fromJson(e)).toList();
            _isLoading = false;
            _isOfflineCached = false;
            _error = null;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (_announcements.isEmpty) {
            _error = 'Gagal memuat pengumuman dari server. Periksa koneksi jaringan.';
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengumuman Masjid'),
        actions: [
          AnimatedRefreshButton(
            onRefresh: _fetchAnnouncements,
          ),
        ],
      ),
      body: TactileRefreshIndicator(
        onRefresh: _fetchAnnouncements,
        child: Column(
          children: [
            // Filter Bar (Semua vs Favorit)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceMD, vertical: 6),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('Semua Warta'),
                    selected: !_showFavoritesOnly,
                    onSelected: (val) {
                      if (val) setState(() => _showFavoritesOnly = false);
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text('⭐ Favorit (${_bookmarkedIds.length})'),
                    selected: _showFavoritesOnly,
                    onSelected: (val) {
                      setState(() => _showFavoritesOnly = val);
                    },
                  ),
                ],
              ),
            ),
            if (_isOfflineCached)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceMD, vertical: 8),
                color: const Color(0xFFECFDF5),
                child: Row(
                  children: [
                    const Icon(Icons.offline_pin_rounded, size: 16, color: Color(0xFF047857)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Warta masjid tersimpan di HP. Dapat dibaca offline.',
                        style: TextStyle(fontSize: 12, color: const Color(0xFF064E3B), fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: _isLoading && _announcements.isEmpty
                  ? ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceSM),
                      itemCount: 5,
                      itemBuilder: (_, i) => const Padding(
                        padding: EdgeInsets.symmetric(horizontal: AppTheme.spaceMD, vertical: 4),
                        child: ShimmerCard(),
                      ),
                    )
                  : _error != null && _announcements.isEmpty
                      ? ErrorState(message: _error!, onRetry: _fetchAnnouncements)
                      : _announcements.isEmpty
                          ? EmptyState(
                              icon: Icons.campaign_outlined,
                              title: 'Belum Ada Pengumuman',
                              subtitle: 'Belum ada warta yang diterbitkan.',
                              onAction: _fetchAnnouncements,
                              actionLabel: 'Muat Ulang',
                            )
                          : Builder(
                              builder: (ctx) {
                                final displayedList = _showFavoritesOnly
                                    ? _announcements.where((a) => _bookmarkedIds.contains(a.id)).toList()
                                    : _announcements;

                                if (displayedList.isEmpty && _showFavoritesOnly) {
                                  return const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(24),
                                      child: Text(
                                        'Belum ada warta yang ditandai sebagai favorit.\nKetuk ikon bookmark pada warta untuk menyimpan ke favorit.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(color: AppTheme.textMuted),
                                      ),
                                    ),
                                  );
                                }

                                return ExitAnimatedSwitcher(
                                  child: ListView.builder(
                                    key: ValueKey<bool>(_showFavoritesOnly),
                                    padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceSM),
                                    itemCount: displayedList.length,
                                    itemBuilder: (context, index) {
                                    final item = displayedList[index];
                                    return StaggeredSlideFade(
                                      index: index,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: AppTheme.spaceMD,
                                          vertical: 4,
                                        ),
                                        child: BouncyCard(
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            Get.toNamed(AppRoutes.announcementDetail, arguments: item);
                                          },
                                          padding: const EdgeInsets.all(AppTheme.spaceMD),
                                          child: Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.all(AppTheme.spaceSM + 2),
                                                decoration: BoxDecoration(
                                                  color: AppTheme.primary.withOpacity(0.1),
                                                  borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                                                ),
                                                child: const Icon(
                                                  Icons.campaign_rounded,
                                                  color: AppTheme.primary,
                                                  size: 22,
                                                ),
                                              ),
                                              const SizedBox(width: AppTheme.spaceSM + 4),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    SharedHero(
                                                      tag: 'ann_title_${item.id}',
                                                      child: Text(
                                                        item.title,
                                                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                                                          fontWeight: FontWeight.w700,
                                                        ),
                                                        maxLines: 2,
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                    ),
                                                    const SizedBox(height: AppTheme.spaceXS),
                                                    Text(
                                                      item.content,
                                                      maxLines: 2,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                                                        color: AppTheme.textMuted,
                                                      ),
                                                    ),
                                                    const SizedBox(height: AppTheme.spaceXS + 2),
                                                    Row(
                                                      children: [
                                                        const Icon(
                                                          Icons.access_time_rounded,
                                                          size: 12,
                                                          color: AppTheme.textMuted,
                                                        ),
                                                        const SizedBox(width: 3),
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
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
