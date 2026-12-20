// Halaman informasi paket qurban dan pendaftaran peserta qurban.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../Aplikasi/Rute/DaftarRute.dart';
import '../../../Inti/Jaringan/KlienApi.dart';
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

  Future<void> _loadAllQurbanData() async {
    try {
      final dio = ApiClient().dio;
      final results = await Future.wait([
        dio.get('/qurban/packages'),
        dio.get('/qurban/animals'),
        dio.get('/qurban/distributions'),
      ]);

      if (mounted) {
        final pkgs = results[0].data['data'] as List? ?? [];
        final anms = results[1].data['data'] as List? ?? [];
        final dist = results[2].data['data']?['data'] as List? ?? results[2].data['data'] as List? ?? [];

        final storage = await LocalStorageService.getInstance();
        if (pkgs.isNotEmpty) await storage.saveData(LocalStorageService.keyQurbanPackages, pkgs);
        if (anms.isNotEmpty) await storage.saveData(LocalStorageService.keyQurbanAnimals, anms);
        if (dist.isNotEmpty) await storage.saveData(LocalStorageService.keyQurbanDistributions, dist);

        setState(() {
          if (pkgs.isNotEmpty) _packages = pkgs;
          if (anms.isNotEmpty) _animals = anms;
          if (dist.isNotEmpty) _distributions = dist;
          _isLoading = false;
          _isOfflineCached = false;
        });
      }

      if (AuthController.to.isAuthenticated) {
        _fetchMyParticipations();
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
        final rawData = res.data['data'];
        setState(() {
          _myParticipations = rawData is List
              ? rawData
              : (rawData?['data'] as List? ?? []);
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
    final remaining = (pkg['remaining_quota'] ?? pkg['shares_remaining'] ?? 1) as int;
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
          unselectedLabelColor: Colors.white.withValues(alpha: 0.75),
          indicatorColor: const Color(0xFFFBBF24),
          indicatorWeight: 4.0,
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
      return const Center(child: Text('Belum ada paket qurban yang aktif.'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _packages.length,
      itemBuilder: (ctx, idx) {
        final pkg = _packages[idx];
        final remaining = (pkg['remaining_quota'] ?? pkg['shares_remaining'] ?? 0) as int;
        final quota = (pkg['quota'] ?? pkg['quota_shares'] ?? 1) as int;
        final taken = (pkg['taken_shares'] ?? pkg['shares_taken'] ?? 0) as int;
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
                              'Sisa $remaining Kuota',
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
    );
  }

  // ─── TAB 2: FISIK HEWAN ───────────────────────────────────────────
  Widget _buildAnimalsTab() {
    if (_animals.isEmpty) {
      return const Center(child: Text('Belum ada data hewan qurban fisik.'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _animals.length,
      itemBuilder: (ctx, idx) {
        final a = _animals[idx];
        final isHealthy = a['health_status'] == 'healthy';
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
                            'Tag: ${a['identification_number']}',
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
                  Text('Jenis: ${a['animal_type'].toString().toUpperCase()} • Bobot Hidup: ${a['weight_kg']} Kg',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  if (a['notes'] != null && a['notes'].toString().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(a['notes'], style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    'Status: ${a['status'] == 'slaughtered' ? 'Sudah Disembelih' : (a['status'] == 'distributed' ? 'Daging Disalurkan' : 'Tersedia di Kandang BGC')}',
                    style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ─── TAB 3: DISTRIBUSI DAGING ─────────────────────────────────────
  Widget _buildDistributionsTab() {
    if (_distributions.isEmpty) {
      return const Center(child: Text('Belum ada riwayat distribusi daging qurban.'));
    }

    return ListView.builder(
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

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _myParticipations.length,
      itemBuilder: (ctx, idx) {
        final p = _myParticipations[idx];
        final statusVal = (p['payment_status'] ?? p['status'] ?? 'pending').toString().toLowerCase();
        final isPaid = statusVal == 'paid' || statusVal == 'completed' || statusVal == 'success';
        final isPending = statusVal == 'pending';
        final snapToken = p['snap_token']?.toString() ?? '';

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
                          color: isPaid ? Colors.green.shade100 : Colors.amber.shade100,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          isPaid ? 'LUNAS (TERDAFTAR)' : (isPending ? 'MENUNGGU BAYAR' : statusVal.toUpperCase()),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: isPaid ? Colors.green.shade900 : Colors.amber.shade900,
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
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
