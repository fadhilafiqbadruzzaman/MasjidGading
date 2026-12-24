// Halaman informasi paket qurban dan pendaftaran peserta qurban.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../Aplikasi/Rute/DaftarRute.dart';
import '../../../Inti/Jaringan/KlienApi.dart';
import '../../../Inti/Konstanta/KonstantaApi.dart';
import '../../../Inti/Penyimpanan/LayananPenyimpananLokal.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';
import '../../../Inti/Utilitas/FormatMataUang.dart';
import '../../../Bersama/Pengendali/PengendaliAutentikasi.dart';
import '../../../Bersama/Komponen/InteraksiMikro.dart';
import '../../Pembayaran/Tampilan/LayarPembayaranMidtrans.dart';

class QurbanScreen extends StatefulWidget {
  const QurbanScreen({super.key});

  @override
  State<QurbanScreen> createState() => _QurbanScreenState();
}

class _QurbanScreenState extends State<QurbanScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  List<dynamic> _packages = [];
  List<dynamic> _animals = [];
  List<dynamic> _distributions = [];
  List<dynamic> _myParticipations = [];

  bool _isLoading = true;
  bool _isOfflineCached = false;
  bool _isLoadingMyPart = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadFromLocalStorage().then((_) => _loadAllQurbanData());
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  /// Memuat data paket, hewan, dan distribusi qurban langsung dari penyimpanan HP
  Future<void> _loadFromLocalStorage() async {
    try {
      final storage = await LocalStorageService.getInstance();
      final cachedPackages = storage.getList(LocalStorageService.keyQurbanPackages);
      final cachedAnimals = storage.getList(LocalStorageService.keyQurbanAnimals);
      final cachedDistributions = storage.getList(LocalStorageService.keyQurbanDistributions);

      if (mounted) {
        setState(() {
          if (cachedPackages.isNotEmpty) _packages = cachedPackages;
          if (cachedAnimals.isNotEmpty) _animals = cachedAnimals;
          if (cachedDistributions.isNotEmpty) _distributions = cachedDistributions;
          if (cachedPackages.isNotEmpty || cachedAnimals.isNotEmpty) {
            _isLoading = false;
            _isOfflineCached = true;
          }
        });
      }
    } catch (_) {}
  }

  static List<dynamic> _extractList(dynamic raw) {
    if (raw is List) return raw;
    if (raw is Map && raw['data'] is List) return raw['data'] as List;
    return <dynamic>[];
  }

  static int _toInt(dynamic v, [int fallback = 0]) {
    if (v == null) return fallback;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString()) ?? fallback;
  }

  Future<void> _loadAllQurbanData() async {
    try {
      final dio = ApiClient().dio;
      final results = await Future.wait([
        dio.get('/qurban/packages'),
        dio.get('/qurban/animals'),
        dio.get('/qurban/distributions'),
      ]);

      if (mounted) {
        final pkgs = _extractList(results[0].data['data']);
        final anms = _extractList(results[1].data['data']);
        final dist = _extractList(results[2].data['data']);

        final storage = await LocalStorageService.getInstance();
        await storage.saveData(LocalStorageService.keyQurbanPackages, pkgs);
        await storage.saveData(LocalStorageService.keyQurbanAnimals, anms);
        await storage.saveData(LocalStorageService.keyQurbanDistributions, dist);

        setState(() {
          _packages = pkgs;
          _animals = anms;
          _distributions = dist;
          _isLoading = false;
          _isOfflineCached = false;
        });
      }

      if (AuthController.to.isAuthenticated) {
        await _fetchMyParticipations();
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchMyParticipations() async {
    setState(() => _isLoadingMyPart = true);
    try {
      final res = await ApiClient().dio.get('/qurban/participants');
      if (mounted && res.data['success'] == true) {
        setState(() {
          _myParticipations = _extractList(res.data['data']);
          _isLoadingMyPart = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingMyPart = false);
    }
  }

  void _showRegisterDialog(dynamic pkg) {
    final authCtrl = AuthController.to;
    if (!authCtrl.isAuthenticated) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Login Diperlukan'),
          content: const Text('Silakan masuk ke akun Anda terlebih dahulu untuk mendaftar qurban online.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                Get.toNamed(AppRoutes.login);
              },
              child: const Text('Masuk Sekarang'),
            ),
          ],
        ),
      );
      return;
    }

    final nameCtrl = TextEditingController(text: authCtrl.user.value?.name ?? '');
    final phoneCtrl = TextEditingController(text: authCtrl.user.value?.phone ?? '');
    final addressCtrl = TextEditingController(text: authCtrl.user.value?.address ?? '');
    int shares = 1;
    final remaining = _toInt(pkg['remaining_quota'] ?? pkg['shares_remaining'], 1);
    final maxShares = pkg['animal_type'] == 'sapi' ? (remaining > 7 ? 7 : remaining) : 1;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final totalAmount = (pkg['price'] as num) * shares;
          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pendaftaran: ${pkg['name']}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: 'Nama Shohibul Qurban *',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: 'Nomor HP / WhatsApp *',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: addressCtrl,
                      decoration: InputDecoration(
                        labelText: 'Alamat Domisili',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 14),

                    if (pkg['animal_type'] == 'sapi') ...[
                      const Text('Jumlah Bagian (Maks 7):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          BouncyPress(
                            onTap: shares > 1 ? () => setDlgState(() => shares--) : null,
                            child: const Icon(Icons.remove_circle_outline, size: 28),
                          ),
                          const SizedBox(width: 14),
                          Text('$shares Bagian', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          const SizedBox(width: 14),
                          BouncyPress(
                            onTap: shares < maxShares ? () => setDlgState(() => shares++) : null,
                            child: const Icon(Icons.add_circle_outline, color: AppTheme.primary, size: 28),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],

                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Total Biaya Qurban:', style: TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                          const SizedBox(height: 4),
                          AnimatedCounterText(
                            value: totalAmount,
                            isCurrency: true,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.primary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            Navigator.pop(ctx);
                            _processRegistration(pkg['id'], nameCtrl.text.trim(), phoneCtrl.text.trim(), addressCtrl.text.trim(), shares);
                          },
                          child: const Text('Bayar Sekarang'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _processRegistration(int pkgId, String name, String phone, String address, int shares) async {
    if (name.isEmpty || phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama dan nomor HP wajib diisi.')),
      );
      return;
    }

    try {
      final res = await ApiClient().dio.post('/qurban/register', data: {
        'qurban_package_id': pkgId,
        'participant_name': name,
        'phone': phone,
        'address': address,
        'shares_count': shares,
        'payment_method': 'midtrans',
      });

      if (mounted && res.data['success'] == true) {
        final snapToken = res.data['data']?['snap_token'];
        final orderId = res.data['data']?['order_id'] ?? '';

        if (snapToken != null) {
          await Navigator.push<String>(
            context,
            MaterialPageRoute(
              builder: (_) => MidtransSnapScreen(
                snapToken: snapToken,
                orderId: orderId,
                title: 'Pembayaran Qurban',
              ),
            ),
          );

          // Sync status
          await ApiClient().dio.post('/qurban/$orderId/sync-status');
          _tabController.animateTo(3); // Pindah ke riwayat
          _loadAllQurbanData();
        }
      }
    } catch (e) {
      if (mounted) {
        String errMsg = 'Gagal mendaftar qurban. Kuota mungkin baru saja penuh.';
        if (e is DioException && e.response?.data != null) {
          final resData = e.response!.data;
          if (resData is Map && resData['message'] != null) {
            errMsg = resData['message'].toString();
          }
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errMsg), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Program Qurban Berkah Masjid BGC'),
        actions: [
          AnimatedRefreshButton(
            onRefresh: _loadAllQurbanData,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white.withValues(alpha: 0.72),
          indicatorColor: Colors.white,
          indicatorWeight: 3.5,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          tabs: const [
            Tab(icon: Icon(Icons.pets), text: 'Paket Qurban'),
            Tab(icon: Icon(Icons.qr_code_scanner), text: 'Fisik Hewan'),
            Tab(icon: Icon(Icons.delivery_dining), text: 'Distribusi Daging'),
            Tab(icon: Icon(Icons.history), text: 'Pendaftaran Saya'),
          ],
        ),
      ),
      body: _isLoading && _packages.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (_isOfflineCached)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceMD, vertical: 6),
                    color: const Color(0xFFECFDF5),
                    child: Row(
                      children: [
                        const Icon(Icons.offline_pin_rounded, size: 14, color: Color(0xFF047857)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Data paket & hewan qurban tersimpan di HP.',
                            style: TextStyle(fontSize: 11, color: const Color(0xFF064E3B), fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildPackagesTab(),
                      _buildAnimalsTab(),
                      _buildDistributionsTab(),
                      _buildMyParticipationsTab(),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  // ─── TAB 1: PAKET QURBAN ───────────────────────────────────────────
  Widget _buildPackagesTab() {
    if (_packages.isEmpty) {
      return TactileRefreshIndicator(
        onRefresh: _loadAllQurbanData,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 160),
            Center(child: Text('Belum ada paket qurban yang aktif.')),
          ],
        ),
      );
    }

    return TactileRefreshIndicator(
      onRefresh: _loadAllQurbanData,
      child: ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: _packages.length,
      itemBuilder: (ctx, idx) {
        final pkg = _packages[idx];
        final remaining = _toInt(pkg['remaining_quota'] ?? pkg['shares_remaining'], 0);
        final quota = _toInt(pkg['quota'] ?? pkg['quota_shares'], 1);
        final taken = _toInt(pkg['taken_shares'] ?? pkg['shares_taken'], 0);
        final progress = taken / (quota > 0 ? quota : 1);

        return StaggeredSlideFade(
          index: idx,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: BouncyCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          pkg['animal_type'].toString().toUpperCase(),
                          style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                      if (remaining > 0)
                        PulsingBadge(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.green.shade300),
                            ),
                            child: Text(
                              'Sisa Kuota: $remaining/$quota',
                              style: TextStyle(
                                color: Colors.green.shade800,
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text('KUOTA PENUH', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 11)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(pkg['name'], style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  AnimatedCounterText(
                    value: pkg['price'],
                    isCurrency: true,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.primary),
                  ),
                  const SizedBox(height: 6),
                  Text(pkg['description'] ?? '', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted, height: 1.4)),
                  const SizedBox(height: 12),

                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: progress.clamp(0.0, 1.0),
                      color: remaining > 0 ? AppTheme.secondary : Colors.red,
                      backgroundColor: Colors.grey.shade200,
                      minHeight: 8,
                    ),
                  ),
                  const SizedBox(height: 14),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: remaining > 0 ? () {
                        HapticFeedback.lightImpact();
                        _showRegisterDialog(pkg);
                      } : null,
                      child: Text(remaining > 0 ? 'Daftar Qurban' : 'Kuota Penuh'),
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
  }

  // ─── TAB 2: FISIK HEWAN ───────────────────────────────────────────
  Widget _buildAnimalsTab() {
    if (_animals.isEmpty) {
      return TactileRefreshIndicator(
        onRefresh: _loadAllQurbanData,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 160),
            Center(child: Text('Belum ada data hewan qurban fisik.')),
          ],
        ),
      );
    }

    return TactileRefreshIndicator(
      onRefresh: _loadAllQurbanData,
      child: ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: _animals.length,
      itemBuilder: (ctx, idx) {
        final a = _animals[idx];
        final hSt = (a['health_status'] ?? '').toString().toLowerCase();
        final isHealthy = hSt == 'sehat' || hSt == 'healthy';
        return StaggeredSlideFade(
          index: idx,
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
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppTheme.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.qr_code_2_rounded, color: AppTheme.primary, size: 20),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Tag: ${a['tag_number'] ?? a['identification_number'] ?? '-'}',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: isHealthy ? Colors.green.shade100 : Colors.amber.shade100,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          isHealthy ? 'SEHAT SYARIAT' : a['health_status'].toString().toUpperCase(),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: isHealthy ? Colors.green.shade900 : Colors.amber.shade900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Jenis: ${a['animal_type'].toString().toUpperCase()} • Bobot: ${a['weight_kg'] ?? 0} kg',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tersalurkan: ${((a['distributed_kg'] as num?) ?? 0).toStringAsFixed(1)} kg • Sisa Daging: ${((a['remaining_kg'] as num?) ?? (((a['weight_kg'] as num?) ?? 0) - ((a['distributed_kg'] as num?) ?? 0)).clamp(0, double.infinity)).toStringAsFixed(1)} kg',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFFB45309)),
                  ),
                  if (a['notes'] != null && a['notes'].toString().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(a['notes'], style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    'Status: ${(a['status'] == 'slaughtered' || a['status'] == 'disembelih') ? 'Sudah Disembelih' : ((a['status'] == 'distributed' || a['status'] == 'disalurkan') ? 'Daging Disalurkan' : 'Tersedia di Kandang BGC')}',
                    style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        );
      },
      ),
    );
  }

  // ─── TAB 3: DISTRIBUSI DAGING ─────────────────────────────────────
  Widget _buildDistributionsTab() {
    if (_distributions.isEmpty) {
      return TactileRefreshIndicator(
        onRefresh: _loadAllQurbanData,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 160),
            Center(child: Text('Belum ada riwayat distribusi daging qurban.')),
          ],
        ),
      );
    }

    return TactileRefreshIndicator(
      onRefresh: _loadAllQurbanData,
      child: ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: _distributions.length,
      itemBuilder: (ctx, idx) {
        final d = _distributions[idx];
        return StaggeredSlideFade(
          index: idx,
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
                      Expanded(
                        child: Text(
                          d['recipient_name'] ?? 'Penerima Manfaat',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${d['package_count'] ?? 1} Paket (${d['weight_kg'] ?? 1.5} Kg)',
                          style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primary, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(d['recipient_address'] ?? 'Alamat lingkungan masjid', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.person_pin_rounded, size: 14, color: Colors.grey),
                      const SizedBox(width: 4),
                      Text('Petugas Penyalur: ${d['officer_name'] ?? 'Panitia Qurban BGC'}', style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
      ),
    );
  }

  // ─── TAB 4: PENDAFTARAN SAYA ──────────────────────────────────────
  Widget _buildMyParticipationsTab() {
    final user = AuthController.to.user.value;
    if (user == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            const Text('Masuk untuk melihat pendaftaran qurban Anda'),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => Get.toNamed(AppRoutes.login),
              child: const Text('Masuk Akun'),
            ),
          ],
        ),
      );
    }

    if (_isLoadingMyPart) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_myParticipations.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.history_rounded, size: 48, color: AppTheme.primary),
              ),
              const SizedBox(height: 16),
              const Text(
                'Belum Ada Pendaftaran Qurban',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Anda belum mendaftar qurban pada periode aktif saat ini. Kuota hewan (sapi patungan 1/7, kambing, domba) masih tersedia.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                icon: const Icon(Icons.pets, size: 18),
                label: const Text('Pilih Paket Qurban Sekarang'),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  _tabController.animateTo(0);
                },
              ),
            ],
          ),
        ),
      );
    }

    return TactileRefreshIndicator(
      onRefresh: _loadAllQurbanData,
      child: ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: _myParticipations.length,
      itemBuilder: (ctx, idx) {
        final p = _myParticipations[idx];
        final statusVal = (p['payment_status'] ?? p['status'] ?? 'pending').toString().toLowerCase();
        final isPaid = statusVal == 'paid' || statusVal == 'completed' || statusVal == 'success';
        final isPending = statusVal == 'pending';
        final isCancelled = statusVal == 'cancelled' || statusVal == 'cancel' || statusVal == 'expired' || statusVal == 'expire';
        final snapToken = p['snap_token']?.toString() ??
            RegExp(r'/vtweb/([A-Za-z0-9\-]+)').firstMatch(p['payment_url']?.toString() ?? '')?.group(1) ??
            '';

        return StaggeredSlideFade(
          index: idx,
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
                      Text(
                        p['package_name'] ?? p['package']?['name'] ?? 'Paket Qurban',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: isPaid
                              ? Colors.green.shade100
                              : (isCancelled ? Colors.red.shade100 : Colors.amber.shade100),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          isPaid
                              ? 'LUNAS (TERDAFTAR)'
                              : (isPending
                                  ? 'MENUNGGU BAYAR'
                                  : (statusVal == 'cancelled' || statusVal == 'cancel'
                                      ? 'DIBATALKAN'
                                      : statusVal.toUpperCase())),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: isPaid
                                ? Colors.green.shade900
                                : (isCancelled ? Colors.red.shade900 : Colors.amber.shade900),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('Order ID: ${p['order_id']}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 4),
                  Text(
                    '${CurrencyFormatter.format(p['total_amount'])} (${p['shares_count']} Bagian)',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primary),
                  ),
                  const SizedBox(height: 8),
                  Builder(
                    builder: (_) {
                      final tag = (p['animal_tag_number'] ?? '').toString().trim();
                      final aType = (p['animal_type'] ?? '').toString().trim().toLowerCase();
                      final assigned = tag.isNotEmpty;
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: assigned ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          assigned
                              ? 'Hewan: $tag${aType.isNotEmpty ? ' ($aType • ditetapkan panitia)' : ' (ditetapkan panitia)'}'
                              : 'Hewan: Menunggu penetapan panitia',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: assigned ? const Color(0xFF047857) : const Color(0xFFB45309),
                          ),
                        ),
                      );
                    },
                  ),
                  if (isPaid && (p['order_id'] ?? '').toString().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                        label: const Text('Download Invoice (PDF)', style: TextStyle(fontSize: 12)),
                        onPressed: () async {
                          final uri = Uri.parse('${ApiConstants.baseUrl}/qurban/${p['order_id']}/invoice');
                          final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
                          if (!ok) {
                            await launchUrl(uri, mode: LaunchMode.platformDefault);
                          }
                        },
                      ),
                    ),
                  ],
                  if (isPending) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (snapToken.isNotEmpty)
                          ElevatedButton.icon(
                            icon: const Icon(Icons.payment, size: 16),
                            label: const Text('Lanjutkan Pembayaran'),
                            onPressed: () async {
                              await Navigator.push<String>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => MidtransSnapScreen(
                                    snapToken: snapToken,
                                    orderId: p['order_id']?.toString() ?? '',
                                    title: 'Pembayaran Qurban',
                                  ),
                                ),
                              );
                              await ApiClient().dio.post('/qurban/${p['order_id']}/sync-status');
                              _fetchMyParticipations();
                            },
                          ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.sync, size: 16),
                          label: const Text('Cek Status'),
                          onPressed: () async {
                            await ApiClient().dio.post('/qurban/${p['order_id']}/sync-status');
                            _fetchMyParticipations();
                          },
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
                          icon: const Icon(Icons.cancel_outlined, size: 16),
                          label: const Text('Batalkan'),
                          onPressed: () async {
                            final orderId = p['order_id']?.toString() ?? '';
                            if (orderId.isEmpty) return;
                            final okCancel = await showDialog<bool>(
                              context: context,
                              builder: (dCtx) => AlertDialog(
                                title: const Text('Batalkan Qurban?'),
                                content: Text('Pendaftaran $orderId akan diubah menjadi Dibatalkan.'),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('Kembali')),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                                    onPressed: () => Navigator.pop(dCtx, true),
                                    child: const Text('Batalkan'),
                                  ),
                                ],
                              ),
                            );
                            if (okCancel != true) return;
                            try {
                              await ApiClient().dio.post('/qurban/$orderId/cancel');
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Pendaftaran qurban dibatalkan.'), backgroundColor: Colors.grey),
                                );
                              }
                              _fetchMyParticipations();
                            } on DioException catch (e) {
                              final serverMsg = (e.response?.data is Map)
                                  ? (e.response?.data['detail'] ?? e.response?.data['message'])?.toString()
                                  : null;
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(serverMsg ?? 'Gagal membatalkan pendaftaran (${e.response?.statusCode ?? 'koneksi'}).'),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                              }
                            } catch (_) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Gagal membatalkan pendaftaran.'), backgroundColor: Colors.red),
                                );
                              }
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
      ),
    );
  }
}
