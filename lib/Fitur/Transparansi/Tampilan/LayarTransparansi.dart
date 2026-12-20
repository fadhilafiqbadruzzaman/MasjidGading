// Halaman utama transparansi pengelolaan dana dan program masjid.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../Aplikasi/Rute/DaftarRute.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../Inti/Konstanta/KonstantaApi.dart';
import '../../../Inti/Jaringan/KlienApi.dart';
import '../../../Inti/Penyimpanan/LayananPenyimpananLokal.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';
import '../../../Inti/Utilitas/FormatMataUang.dart';
import '../../../Bersama/Komponen/InteraksiMikro.dart';
import '../Model/ModelTransparansi.dart';

class TransparencyScreen extends StatefulWidget {
  const TransparencyScreen({super.key});

  @override
  State<TransparencyScreen> createState() => _TransparencyScreenState();
}

class _TransparencyScreenState extends State<TransparencyScreen> {
  List<ProgramAllocationModel> _programs = [];
  bool _isLoading = true;
  bool _isOfflineCached = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadFromStorage().then((_) => _fetchPrograms());
  }

  Future<void> _loadFromStorage() async {
    try {
      final storage = await LocalStorageService.getInstance();
      final cached = storage.getList(LocalStorageService.keyTransparencyPrograms);
      if (cached.isNotEmpty && mounted) {
        setState(() {
          _programs = cached.map((e) => ProgramAllocationModel.fromJson(e)).toList();
          _isLoading = false;
          _isOfflineCached = true;
        });
      }
    } catch (_) {}
  }

  Future<void> _fetchPrograms() async {
    try {
      final res = await ApiClient().dio.get('/transparency');
      if (res.data['success'] == true) {
        final list = res.data['data'] as List? ?? [];
        if (mounted && list.isNotEmpty) {
          final storage = await LocalStorageService.getInstance();
          await storage.saveData(LocalStorageService.keyTransparencyPrograms, list);
          setState(() {
            _programs = list.map((e) => ProgramAllocationModel.fromJson(e)).toList();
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
          if (_programs.isEmpty) {
            _error = 'Gagal memuat data Jejak Amanah.';
          }
        });
      }
    }
  }

  void _downloadExport(String type) async {
    HapticFeedback.lightImpact();
    final urlString = '${ApiConstants.baseUrl}/reports/export/$type';
    final uri = Uri.parse(urlString);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Mengunduh Laporan Jejak Amanah format ${type.toUpperCase()}...'),
        duration: const Duration(seconds: 2),
      ),
    );

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membuka unduhan: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Jejak Amanah (Transparansi)'),
        actions: [
          AnimatedRefreshButton(
            onRefresh: _fetchPrograms,
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppTheme.primary,
        onRefresh: _fetchPrograms,
        child: Column(
          children: [
            // Export Buttons Card (Excel & PDF Beda Format)
            Container(
              padding: const EdgeInsets.all(AppTheme.spaceMD),
              color: Colors.white,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Unduh Laporan Resmi:',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      if (_isOfflineCached)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text('Offline Ready', style: TextStyle(color: Color(0xFF047857), fontSize: 10, fontWeight: FontWeight.bold)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: BouncyPress(
                          onTap: () => _downloadExport('excel'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF047857),
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF047857).withValues(alpha: 0.2),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.table_chart_rounded, color: Colors.white, size: 16),
                                SizedBox(width: 6),
                                Text(
                                  'Export Excel (.csv)',
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: BouncyPress(
                          onTap: () => _downloadExport('pdf'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDC2626),
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFDC2626).withValues(alpha: 0.2),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.picture_as_pdf_rounded, color: Colors.white, size: 16),
                                SizedBox(width: 6),
                                Text(
                                  'Export PDF (.pdf)',
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1, thickness: 1, color: Color(0xFFE5E7EB)),

            // Program Allocations List
            Expanded(
              child: _isLoading && _programs.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null && _programs.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.error_outline, size: 48, color: Colors.orange),
                                const SizedBox(height: 12),
                                Text(_error!, textAlign: TextAlign.center),
                                const SizedBox(height: 16),
                                ElevatedButton(onPressed: _fetchPrograms, child: const Text('Coba Lagi')),
                              ],
                            ),
                          ),
                        )
                      : _programs.isEmpty
                          ? const Center(child: Text('Belum ada data alokasi program yang dipublikasikan.'))
                          : ListView.builder(
                              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: AppTheme.spaceMD),
                              itemCount: _programs.length,
                              itemBuilder: (context, index) {
                                final prog = _programs[index];
                                final percentage = prog.totalAllocated > 0
                                    ? ((prog.totalRealized / prog.totalAllocated) * 100).clamp(0, 100)
                                    : 0.0;

                                return StaggeredSlideFade(
                                  index: index,
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: BouncyCard(
                                      padding: const EdgeInsets.all(16),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Row(
                                                children: [
                                                  const Icon(Icons.verified_rounded, color: AppTheme.primary, size: 18),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    'JEJAK AMANAH PROGRAM',
                                                    style: TextStyle(
                                                      color: AppTheme.primary,
                                                      fontWeight: FontWeight.bold,
                                                      fontSize: 11,
                                                      letterSpacing: 0.5,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: prog.status == 'completed'
                                                      ? Colors.green.shade50
                                                      : Colors.blue.shade50,
                                                  borderRadius: BorderRadius.circular(10),
                                                  border: Border.all(
                                                    color: prog.status == 'completed'
                                                        ? Colors.green.shade200
                                                        : Colors.blue.shade200,
                                                  ),
                                                ),
                                                child: Text(
                                                  prog.status.toUpperCase(),
                                                  style: TextStyle(
                                                    color: prog.status == 'completed'
                                                        ? Colors.green.shade800
                                                        : Colors.blue.shade800,
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            prog.title,
                                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            prog.description,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: AppTheme.textMuted, fontSize: 12, height: 1.4),
                                          ),
                                          const SizedBox(height: 12),
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(6),
                                            child: LinearProgressIndicator(
                                              value: (percentage / 100).toDouble(),
                                              backgroundColor: Colors.grey.shade200,
                                              color: AppTheme.secondary,
                                              minHeight: 8,
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  const Text('Alokasi Anggaran', style: TextStyle(fontSize: 10, color: AppTheme.textMuted)),
                                                  Text(
                                                    CurrencyFormatter.format(prog.totalAllocated),
                                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                                  ),
                                                ],
                                              ),
                                              Column(
                                                crossAxisAlignment: CrossAxisAlignment.center,
                                                children: [
                                                  const Text('Terealisasi', style: TextStyle(fontSize: 10, color: AppTheme.textMuted)),
                                                  Text(
                                                    CurrencyFormatter.format(prog.totalRealized),
                                                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green, fontSize: 12),
                                                  ),
                                                ],
                                              ),
                                              Column(
                                                crossAxisAlignment: CrossAxisAlignment.end,
                                                children: [
                                                  const Text('Sisa Saldo', style: TextStyle(fontSize: 10, color: AppTheme.textMuted)),
                                                  Text(
                                                    CurrencyFormatter.format(prog.remainingBalance),
                                                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue, fontSize: 12),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 12),
                                          SizedBox(
                                            width: double.infinity,
                                            child: OutlinedButton(
                                              onPressed: () {
                                                HapticFeedback.lightImpact();
                                                Get.toNamed(AppRoutes.transparencyDetail, arguments: prog);
                                              },
                                              child: Text('Rincian Realisasi (${prog.realizations.length} Pembelanjaan)'),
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
