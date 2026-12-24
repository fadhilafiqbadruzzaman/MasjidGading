// Halaman daftar kegiatan dan kajian masjid yang tersedia.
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
import '../Model/ModelKegiatan.dart';

class EventListScreen extends StatefulWidget {
  const EventListScreen({super.key});

  @override
  State<EventListScreen> createState() => _EventListScreenState();
}

class _EventListScreenState extends State<EventListScreen> {
  List<EventModel> _events = [];
  bool _isLoading = true;
  bool _isOfflineCached = false;
  String? _error;
  Set<int> _bookmarkedEventIds = {};
  bool _showFavoritesOnly = false;

  @override
  void initState() {
    super.initState();
    _loadBookmarks();
    _loadFromStorage().then((_) => _fetchEvents());
  }

  Future<void> _loadBookmarks() async {
    try {
      final storage = await LocalStorageService.getInstance();
      if (mounted) {
        setState(() {
          _bookmarkedEventIds = storage.getBookmarks().toSet();
        });
      }
    } catch (_) {}
  }

  Future<void> _loadFromStorage() async {
    try {
      final storage = await LocalStorageService.getInstance();
      final cachedList = storage.getList(LocalStorageService.keyEvents);
      if (cachedList.isNotEmpty && mounted) {
        setState(() {
          _events = cachedList.map((e) => EventModel.fromJson(e)).toList();
          _isLoading = false;
          _isOfflineCached = true;
        });
      }
    } catch (_) {}
  }

  Future<void> _fetchEvents() async {
    try {
      final response = await ApiClient().dio.get('/events?per_page=30');
      if (response.data['success'] == true) {
        final raw = response.data['data'];
        final list = raw is List ? raw : (raw is Map && raw['data'] is List ? raw['data'] as List : const []);
        if (mounted) {
          final storage = await LocalStorageService.getInstance();
          await storage.saveData(LocalStorageService.keyEvents, list);
          setState(() {
            _events = list.map((e) => EventModel.fromJson(e)).toList();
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
          if (_events.isEmpty) {
            _error = 'Tidak dapat memuat jadwal dari server. Periksa jaringan Anda.';
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kegiatan & Kajian'),
        actions: [
          AnimatedRefreshButton(
            onRefresh: _fetchEvents,
          ),
        ],
      ),
      body: TactileRefreshIndicator(
        onRefresh: _fetchEvents,
        child: Column(
          children: [
            // Filter Bar (Semua vs Favorit)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceMD, vertical: 6),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('Semua Kegiatan'),
                    selected: !_showFavoritesOnly,
                    onSelected: (val) {
                      if (val) setState(() => _showFavoritesOnly = false);
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text('⭐ Favorit (${_bookmarkedEventIds.length})'),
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
                        'Jadwal kegiatan tersimpan di penyimpanan HP.',
                        style: TextStyle(fontSize: 12, color: const Color(0xFF064E3B), fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: _isLoading && _events.isEmpty
                  ? ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceSM),
                      itemCount: 4,
                      itemBuilder: (_, i) => const Padding(
                        padding: EdgeInsets.symmetric(horizontal: AppTheme.spaceMD, vertical: 4),
                        child: ShimmerCard(),
                      ),
                    )
                  : _error != null && _events.isEmpty
                      ? ErrorState(message: _error!, onRetry: _fetchEvents)
                      : _events.isEmpty
                          ? EmptyState(
                              icon: Icons.event_outlined,
                              title: 'Belum Ada Kegiatan',
                              subtitle: 'Belum ada jadwal kegiatan yang aktif.',
                              onAction: _fetchEvents,
                              actionLabel: 'Muat Ulang',
                            )
                          : Builder(
                              builder: (ctx) {
                                final displayedList = _showFavoritesOnly
                                    ? _events.where((e) => _bookmarkedEventIds.contains(e.id)).toList()
                                    : _events;

                                if (displayedList.isEmpty && _showFavoritesOnly) {
                                  return const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(24),
                                      child: Text(
                                        'Belum ada kegiatan yang ditandai sebagai favorit.\nKetuk ikon bookmark pada kegiatan untuk menyimpan ke favorit.',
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
                                    final event = displayedList[index];
                                    final isAlmostFull = (event.capacity != null &&
                                        (event.capacity! - event.activeRegistrationsCount) <= 3 &&
                                        !event.isFull);

                                    return StaggeredSlideFade(
                                      index: index,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: AppTheme.spaceMD,
                                          vertical: 5,
                                        ),
                                        child: BouncyCard(
                                          onTap: () async {
                                            HapticFeedback.selectionClick();
                                            await Get.toNamed(AppRoutes.eventDetail, arguments: event);
                                            _fetchEvents();
                                          },
                                          padding: const EdgeInsets.all(AppTheme.spaceMD),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              // Status badges row
                                              Row(
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(
                                                      horizontal: AppTheme.spaceSM,
                                                      vertical: AppTheme.spaceXXS + 1,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: AppTheme.primary.withOpacity(0.08),
                                                      borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                                                    ),
                                                    child: Text(
                                                      event.eventTime.length >= 5
                                                          ? '${event.eventTime.substring(0, 5)} WIB'
                                                          : event.eventTime,
                                                      style: Theme.of(context).textTheme.labelSmall!.copyWith(
                                                        color: AppTheme.primary,
                                                        fontWeight: FontWeight.w700,
                                                      ),
                                                    ),
                                                  ),
                                                  const Spacer(),
                                                  if (event.isRegistered)
                                                    _buildBadge(context, 'Sudah Terdaftar ✓', AppTheme.primary)
                                                  else if (event.isFull)
                                                    _buildBadge(context, 'Kuota Penuh', AppTheme.textMuted)
                                                  else if (isAlmostFull)
                                                    PulsingBadge(
                                                      child: _buildBadge(
                                                        context,
                                                        'Sisa ${event.capacity! - event.activeRegistrationsCount} Slot!',
                                                        AppTheme.secondary,
                                                      ),
                                                    )
                                                  else if (event.isRegistrationOpen)
                                                    _buildBadge(context, 'Buka Pendaftaran', AppTheme.primary),
                                                  const SizedBox(width: 4),
                                                  BouncyBookmarkButton(
                                                    initialIsBookmarked: _bookmarkedEventIds.contains(event.id),
                                                    onChanged: (b) async {
                                                      final storage = await LocalStorageService.getInstance();
                                                      await storage.toggleBookmark(event.id);
                                                      if (mounted) {
                                                        setState(() {
                                                          if (b) {
                                                            _bookmarkedEventIds.add(event.id);
                                                          } else {
                                                            _bookmarkedEventIds.remove(event.id);
                                                          }
                                                        });
                                                      }
                                                    },
                                                  ),
                                                ],
                                              ),

                                          const SizedBox(height: AppTheme.spaceSM + 2),

                                          SharedHero(
                                            tag: 'evt_title_${event.id}',
                                            child: Text(
                                              event.title,
                                              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),

                                          const SizedBox(height: AppTheme.spaceSM),

                                          _buildInfoRow(
                                            context,
                                            Icons.calendar_today_rounded,
                                            DateFormatter.format(event.eventDate),
                                          ),
                                          const SizedBox(height: AppTheme.spaceXS),
                                          _buildInfoRow(
                                            context,
                                            Icons.location_on_outlined,
                                            event.location,
                                          ),

                                          if (event.capacity != null) ...[
                                            const SizedBox(height: AppTheme.spaceXS),
                                            _buildInfoRow(
                                              context,
                                              Icons.people_outline_rounded,
                                              'Kapasitas: ${event.activeRegistrationsCount} / ${event.capacity} jamaah',
                                              color: event.isFull ? Colors.red : const Color(0xFF047857),
                                            ),
                                          ],

                                          const SizedBox(height: AppTheme.spaceSM + 4),

                                          SizedBox(
                                            width: double.infinity,
                                            child: ElevatedButton(
                                              style: ElevatedButton.styleFrom(
                                                elevation: 0,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius: BorderRadius.circular(AppTheme.radiusMD),
                                                ),
                                              ),
                                              onPressed: () {
                                                HapticFeedback.lightImpact();
                                                Get.toNamed(AppRoutes.eventDetail, arguments: event);
                                              },
                                              child: Text(
                                                event.isFull ? 'Lihat Informasi' : 'Lihat Detail & Daftar (Gratis)',
                                              ),
                                            ),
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

  Widget _buildBadge(BuildContext context, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spaceSM,
        vertical: AppTheme.spaceXXS + 2,
      ),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(AppTheme.radiusFull),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall!.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildInfoRow(BuildContext context, IconData icon, String text, {Color? color}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: color ?? AppTheme.textMuted),
        const SizedBox(width: AppTheme.spaceXS),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: color ?? AppTheme.textMuted,
              fontWeight: color != null ? FontWeight.w600 : FontWeight.w400,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
