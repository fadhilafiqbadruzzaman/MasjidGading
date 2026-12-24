// Halaman daftar kampanye donasi yang sedang berjalan.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../Aplikasi/Rute/DaftarRute.dart';
import '../../../Inti/Jaringan/KlienApi.dart';
import '../../../Inti/Konstanta/KonstantaApi.dart';
import '../../../Inti/Penyimpanan/LayananPenyimpananLokal.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';
import '../../../Inti/Utilitas/FormatMataUang.dart';
import '../../../Bersama/Komponen/InteraksiMikro.dart';
import '../../../Bersama/Komponen/KomponenAntarmuka.dart';
import '../Model/ModelKampanyeDonasi.dart';

class DonationCampaignListScreen extends StatefulWidget {
  const DonationCampaignListScreen({super.key});

  @override
  State<DonationCampaignListScreen> createState() => _DonationCampaignListScreenState();
}

class _DonationCampaignListScreenState extends State<DonationCampaignListScreen> {
  List<DonationCampaignModel> _campaigns = [];
  bool _isLoading = true;
  bool _isOfflineCached = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadFromStorage().then((_) => _fetchCampaigns());
  }

  Future<void> _loadFromStorage() async {
    try {
      final storage = await LocalStorageService.getInstance();
      final cachedList = storage.getList(LocalStorageService.keyCampaigns);
      if (cachedList.isNotEmpty && mounted) {
        setState(() {
          _campaigns = cachedList.map((e) => DonationCampaignModel.fromJson(e)).toList();
          _isLoading = false;
          _isOfflineCached = true;
        });
      }
    } catch (_) {}
  }

  Future<void> _fetchCampaigns() async {
    try {
      final res = await ApiClient().dio.get('/donation-campaigns?per_page=30');
      if (res.data['success'] == true) {
        final raw = res.data['data'];
        final list = raw is List ? raw : (raw is Map && raw['data'] is List ? raw['data'] as List : const []);
        if (mounted) {
          final storage = await LocalStorageService.getInstance();
          await storage.saveData(LocalStorageService.keyCampaigns, list);
          setState(() {
            _campaigns = list.map((e) => DonationCampaignModel.fromJson(e)).toList();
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
          if (_campaigns.isEmpty) {
            _error = 'Gagal memuat program donasi dari server.';
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Program Donasi & Infaq'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history_rounded),
            tooltip: 'Riwayat Donasi Saya',
            onPressed: () {
              HapticFeedback.selectionClick();
              Get.toNamed(AppRoutes.myDonations);
            },
          ),
          AnimatedRefreshButton(
            onRefresh: _fetchCampaigns,
          ),
        ],
      ),
      body: TactileRefreshIndicator(
        onRefresh: _fetchCampaigns,
        child: Column(
          children: [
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
                        'Daftar program donasi tersimpan di penyimpanan HP.',
                        style: TextStyle(fontSize: 12, color: const Color(0xFF064E3B), fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: _isLoading && _campaigns.isEmpty
                  ? ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceSM),
                      itemCount: 3,
                      itemBuilder: (_, i) => const Padding(
                        padding: EdgeInsets.symmetric(horizontal: AppTheme.spaceMD, vertical: 4),
                        child: ShimmerCard(),
                      ),
                    )
                  : _error != null && _campaigns.isEmpty
                      ? ErrorState(message: _error!, onRetry: _fetchCampaigns)
                      : _campaigns.isEmpty
                          ? EmptyState(
                              icon: Icons.favorite_outline_rounded,
                              title: 'Belum Ada Program Donasi',
                              subtitle: 'Belum ada kampanye donasi yang aktif.',
                              onAction: _fetchCampaigns,
                              actionLabel: 'Muat Ulang',
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.symmetric(
                                vertical: AppTheme.spaceSM,
                                horizontal: AppTheme.spaceMD,
                              ),
                              itemCount: _campaigns.length,
                              itemBuilder: (context, index) {
                                final campaign = _campaigns[index];
                                final progress = (campaign.progressPercentage / 100).clamp(0.0, 1.0);
                                return StaggeredSlideFade(
                                  index: index,
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: AppTheme.spaceSM + 2),
                                    child: BouncyCard(
                                      padding: const EdgeInsets.all(AppTheme.spaceMD),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          // Category & status chips
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: AppTheme.spaceSM,
                                                  vertical: AppTheme.spaceXXS + 1,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: AppTheme.softGreen,
                                                  borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                                                ),
                                                child: Text(
                                                  'Infaq & Sedekah Masjid',
                                                  style: Theme.of(context).textTheme.labelSmall!.copyWith(
                                                    color: AppTheme.primary,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: campaign.isCompleted ? AppTheme.surfaceSubtle : AppTheme.softGreen,
                                                  borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                                                  border: Border.all(color: AppTheme.softGreenBorder),
                                                ),
                                                child: Text(
                                                  campaign.isCompleted ? 'Selesai' : 'Aktif',
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: AppTheme.primary,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),

                                          const SizedBox(height: AppTheme.spaceSM),

                                          SharedHero(
                                            tag: 'camp_title_${campaign.id}',
                                            child: Text(
                                              campaign.title,
                                              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),

                                          const SizedBox(height: AppTheme.spaceXS),

                                          Text(
                                            campaign.description,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context).textTheme.bodySmall!.copyWith(
                                              color: AppTheme.textMuted,
                                              height: 1.4,
                                            ),
                                          ),

                                          const SizedBox(height: AppTheme.spaceMD),

                                          // Progress bar with percentage label
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(
                                                'Capaian Dana',
                                                style: Theme.of(context).textTheme.labelSmall,
                                              ),
                                              Text(
                                                '${campaign.progressPercentage.toStringAsFixed(1)}%',
                                                style: Theme.of(context).textTheme.labelSmall!.copyWith(
                                                  color: AppTheme.primary,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: AppTheme.spaceXS),
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                                            child: LinearProgressIndicator(
                                              value: progress,
                                              backgroundColor: const Color(0xFFE8F5E9),
                                              color: AppTheme.secondary,
                                              minHeight: 8,
                                            ),
                                          ),

                                          const SizedBox(height: AppTheme.spaceSM + 2),

                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            crossAxisAlignment: CrossAxisAlignment.end,
                                            children: [
                                              Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    'Terkumpul',
                                                    style: Theme.of(context).textTheme.labelSmall,
                                                  ),
                                                  AnimatedCounterText(
                                                    value: campaign.collectedAmount,
                                                    isCurrency: true,
                                                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                                                      color: AppTheme.primary,
                                                      fontWeight: FontWeight.w800,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              if (campaign.targetAmount != null)
                                                Column(
                                                  crossAxisAlignment: CrossAxisAlignment.end,
                                                  children: [
                                                    Text(
                                                      'Target',
                                                      style: Theme.of(context).textTheme.labelSmall,
                                                    ),
                                                    Text(
                                                      CurrencyFormatter.format(campaign.targetAmount),
                                                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                                                        fontWeight: FontWeight.w600,
                                                        color: AppTheme.textBody,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                            ],
                                          ),

                                          if (campaign.disbursedAmount > 0) ...[
                                            const SizedBox(height: 8),
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                Text(
                                                  'Tersalurkan: ${CurrencyFormatter.format(campaign.disbursedAmount)}',
                                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppTheme.primary),
                                                ),
                                                Text(
                                                  'Sisa: ${CurrencyFormatter.format(campaign.remainingAmount)}',
                                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.textMuted),
                                                ),
                                              ],
                                            ),
                                          ],

                                          Builder(
                                            builder: (_) {
                                              final bUrl = ApiConstants.resolveStorageUrl(campaign.beforeImagePath);
                                              final aUrl = ApiConstants.resolveStorageUrl(campaign.afterImagePath);
                                              if (bUrl.isEmpty && aUrl.isEmpty) return const SizedBox.shrink();
                                              return Padding(
                                                padding: const EdgeInsets.only(top: 10),
                                                child: Row(
                                                  children: [
                                                    if (bUrl.isNotEmpty)
                                                      Expanded(
                                                        child: Column(
                                                          crossAxisAlignment: CrossAxisAlignment.start,
                                                          children: [
                                                            const Text('Foto Before', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppTheme.textMuted)),
                                                            const SizedBox(height: 4),
                                                            ClipRRect(
                                                              borderRadius: BorderRadius.circular(10),
                                                              child: Image.network(bUrl, height: 84, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    if (bUrl.isNotEmpty && aUrl.isNotEmpty) const SizedBox(width: 10),
                                                    if (aUrl.isNotEmpty)
                                                      Expanded(
                                                        child: Column(
                                                          crossAxisAlignment: CrossAxisAlignment.start,
                                                          children: [
                                                            const Text('Foto After', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppTheme.primary)),
                                                            const SizedBox(height: 4),
                                                            ClipRRect(
                                                              borderRadius: BorderRadius.circular(10),
                                                              child: Image.network(aUrl, height: 84, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              );
                                            },
                                          ),

                                          const SizedBox(height: AppTheme.spaceMD),

                                          SizedBox(
                                            width: double.infinity,
                                            child: ElevatedButton(
                                              onPressed: campaign.isCompleted
                                                  ? null
                                                  : () {
                                                      HapticFeedback.lightImpact();
                                                      Get.toNamed(AppRoutes.donate, arguments: campaign);
                                                    },
                                              child: Text(campaign.isCompleted ? 'Kampanye Selesai' : 'Salurkan Donasi'),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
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
