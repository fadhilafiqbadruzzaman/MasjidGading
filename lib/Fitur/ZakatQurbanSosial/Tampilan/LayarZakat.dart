// Halaman kalkulator zakat maal/fitrah dan pembayaran zakat.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../Aplikasi/Rute/DaftarRute.dart';
import '../../../Inti/Konstanta/KonstantaApi.dart';
import '../../../Inti/Jaringan/KlienApi.dart';
import '../../../Inti/Penyimpanan/LayananPenyimpananLokal.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';
import '../../../Inti/Utilitas/FormatMataUang.dart';
import '../../../Bersama/Pengendali/PengendaliAutentikasi.dart';
import '../../../Bersama/Komponen/InteraksiMikro.dart';
import '../../Pembayaran/Tampilan/LayarPembayaranMidtrans.dart';

class ZakatScreen extends StatefulWidget {
  const ZakatScreen({super.key});

  @override
  State<ZakatScreen> createState() => _ZakatScreenState();
}

class _ZakatScreenState extends State<ZakatScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Active Period
  Map<String, dynamic>? _activePeriod;
  bool _isLoading = true;
  bool _isOfflineCached = false;

  // Fitrah Form
  int _fitrahSouls = 1;
  String _fitrahType = 'cash'; // 'cash' or 'rice'
  final _fitrahNameCtrl = TextEditingController();
  final _fitrahPhoneCtrl = TextEditingController();
  bool _isSubmittingFitrah = false;

  // Maal Form
  String _maalCategory = 'emas_perak';
  final _wealthCtrl = TextEditingController(text: '150000000');
  final _debtCtrl = TextEditingController(text: '10000000');
  Map<String, dynamic>? _calculationResult;
  bool _isSubmittingMaal = false;

  // My Transactions & Distributions
  List<dynamic> _myTransactions = [];
  List<dynamic> _zakatDistributions = [];
  bool _isLoadingMyTransactions = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadFromLocalStorage().then((_) => _loadInitialData());
  }

  @override
  void dispose() {
    _tabController.dispose();
    _fitrahNameCtrl.dispose();
    _fitrahPhoneCtrl.dispose();
    _wealthCtrl.dispose();
    _debtCtrl.dispose();
    super.dispose();
  }

  /// Memuat periode zakat dan kalkulasi lokal dari penyimpanan HP
  Future<void> _loadFromLocalStorage() async {
    try {
      final storage = await LocalStorageService.getInstance();
      final cachedZakat = storage.getData(LocalStorageService.keyZakatPeriod);

      if (cachedZakat != null && mounted) {
        setState(() {
          _activePeriod = cachedZakat['period'];
          _isLoading = false;
          _isOfflineCached = true;
        });
      } else {
        // Fallback default syariah jika belum ada cache sama sekali
        setState(() {
          _activePeriod = {
            'name': 'Zakat Fitrah 1447 H / 2026 M',
            'hijri_year': '1447 H',
            'fitrah_cash': 45000,
            'fitrah_rice_kg': 2.5,
          };
          _isLoading = false;
        });
      }
      // Hitung kalkulator langsung di HP tanpa tunggu server
      _calculateMaal();
    } catch (_) {}
  }

  Future<void> _loadInitialData() async {
    final user = AuthController.to.user.value;
    if (user != null) {
      _fitrahNameCtrl.text = user.name;
      _fitrahPhoneCtrl.text = user.phone ?? '';
    }

    try {
      final res = await ApiClient().dio.get('/zakat/periods');
      if (res.data['success'] == true) {
        final rawData = res.data['data'];
        final active = rawData is List
            ? (rawData.isNotEmpty ? rawData.first : null)
            : rawData?['active_period'];
        if (active != null && mounted) {
          final storage = await LocalStorageService.getInstance();
          await storage.saveData(LocalStorageService.keyZakatPeriod, {'period': active});
          setState(() {
            _activePeriod = active;
            _isLoading = false;
            _isOfflineCached = false;
          });
        }
      }
      _calculateMaal();
      _fetchZakatDistributions();
      if (user != null) {
        _fetchMyTransactions();
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Kalkulator Syariah Offline-First yang menghitung langsung di memori HP
  void _calculateMaal() {
    final wealth = double.tryParse(_wealthCtrl.text) ?? 0;
    final debt = double.tryParse(_debtCtrl.text) ?? 0;

    // Kalkulasi instan di HP
    final localResult = _localCalculateMaal(_maalCategory, wealth, debt);
    setState(() {
      _calculationResult = localResult;
    });

    // Validasi sinkronisasi ke backend jika online
    _syncCalculateMaalWithBackend(wealth, debt);
  }

  Future<void> _syncCalculateMaalWithBackend(double wealth, double debt) async {
    try {
      final res = await ApiClient().dio.post('/zakat/calculate-maal', data: {
        'total_wealth': wealth,
        'debt': debt,
        'gold_price_per_gram': 1500000,
        'maal_type': _maalCategory == 'profesi' ? 'profesi' : 'harta',
        'haul_fulfilled': true,
      });

      if (mounted && res.data['success'] == true) {
        final d = res.data['data'] as Map<String, dynamic>;
        setState(() {
          _calculationResult = {
            'is_obligatory': d['is_wajib'] == true,
            'net_wealth': d['net_wealth'] ?? 0,
            'nisab_amount': d['nisab'] ?? 0,
            'zakat_rate_percent': d['rate_percent'] ?? 2.5,
            'obligation_amount': d['zakat_amount'] ?? 0,
            'explanation': d['explanation'] ?? '',
          };
        });
      }
    } catch (_) {}
  }

  Map<String, dynamic> _localCalculateMaal(String category, double wealth, double debt) {
    double netWealth = (wealth - debt).clamp(0, double.infinity);
    double nisab = 119000000; // 85g emas @ 1.400.000
    double rate = 0.025;
    bool isObligated = false;
    double obligation = 0;
    String explanation = '';

    if (category == 'profesi') {
      nisab = 9795000; // 653 kg beras @ 15.000
      isObligated = wealth >= nisab;
      obligation = isObligated ? (wealth * rate) : 0;
      explanation = 'Nisab profesi setara 653 kg beras (${CurrencyFormatter.format(nisab.toInt())}/bulan). Zakat wajib 2.5% tanpa syarat haul.';
    } else if (category == 'pertanian') {
      nisab = 4571000; // 653 kg gabah @ 7.000
      rate = 0.05;
      isObligated = wealth >= nisab;
      obligation = isObligated ? (wealth * rate) : 0;
      explanation = 'Nisab pertanian setara 653 kg gabah panen (${CurrencyFormatter.format(nisab.toInt())}). Zakat wajib 5% saat panen.';
    } else {
      isObligated = netWealth >= nisab;
      obligation = isObligated ? (netWealth * rate) : 0;
      explanation = 'Nisab setara 85 gram emas (${CurrencyFormatter.format(nisab.toInt())}) dengan syarat haul 1 tahun kepemilikan.';
    }

    return {
      'is_obligatory': isObligated,
      'net_wealth': netWealth,
      'nisab_amount': nisab,
      'zakat_rate_percent': rate * 100,
      'obligation_amount': obligation,
      'explanation': explanation,
    };
  }

  Future<void> _fetchZakatDistributions() async {
    try {
      final res = await ApiClient().dio.get('/zakat/distributions');
      if (mounted && res.data['success'] == true) {
        setState(() {
          _zakatDistributions = res.data['data'] as List? ?? [];
        });
      }
    } catch (_) {}
  }

  Future<void> _fetchMyTransactions() async {
    setState(() => _isLoadingMyTransactions = true);
    try {
      final res = await ApiClient().dio.get('/zakat/transactions');
      if (mounted && res.data['success'] == true) {
        final rawData = res.data['data'];
        setState(() {
          _myTransactions = rawData is List
              ? rawData
              : (rawData is Map && rawData['data'] is List ? rawData['data'] as List : <dynamic>[]);
          _isLoadingMyTransactions = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingMyTransactions = false);
    }
  }

  // Submit Zakat Fitrah
  void _submitFitrah() async {
    final authCtrl = AuthController.to;
    if (!authCtrl.isAuthenticated) {
      _showLoginRequired();
      return;
    }

    if (_fitrahNameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama muzakki wajib diisi.')),
      );
      return;
    }

    setState(() => _isSubmittingFitrah = true);
    try {
      final cashPerSoul = (_activePeriod?['fitrah_cash'] as num?)?.toDouble() ?? 45000;
      final ricePerSoul = (_activePeriod?['fitrah_rice_kg'] as num?)?.toDouble() ?? 2.5;
      final res = await ApiClient().dio.post('/zakat/initiate', data: {
        'zakat_period_id': _activePeriod?['id'],
        'type': 'fitrah',
        'fitrah_type': _fitrahType,
        'number_of_souls': _fitrahSouls,
        'total_amount': _fitrahType == 'rice' ? 0 : cashPerSoul * _fitrahSouls,
        'total_rice_kg': _fitrahType == 'rice' ? ricePerSoul * _fitrahSouls : 0,
        'payment_method': _fitrahType == 'rice' ? 'manual_rice' : 'midtrans',
        'notes': '${_fitrahNameCtrl.text.trim()} (${_fitrahPhoneCtrl.text.trim()})',
      });

      if (mounted && res.data['success'] == true) {
        setState(() => _isSubmittingFitrah = false);
        final snapToken = res.data['data']?['snap_token'];
        final orderId = res.data['data']?['order_id'] ?? '';

        if (_fitrahType == 'rice') {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: const Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: Color(0xFF047857), size: 28),
                  SizedBox(width: 8),
                  Text('Pendaftaran Berhasil'),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Kode Registrasi: $orderId', style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text('Jumlah Beras: ${(_fitrahSouls * 2.5).toStringAsFixed(1)} Kg ($_fitrahSouls Jiwa)'),
                  const SizedBox(height: 8),
                  const Text('Silakan serahkan beras langsung ke amil zakat Masjid BGC dengan menyebutkan kode registrasi Anda.'),
                ],
              ),
              actions: [
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _tabController.animateTo(3);
                    _fetchMyTransactions();
                  },
                  child: const Text('Lihat Riwayat'),
                ),
              ],
            ),
          );
        } else if (snapToken != null) {
          _openMidtransCheckout(snapToken, orderId, 'Zakat Fitrah');
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmittingFitrah = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal memproses zakat fitrah.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  // Submit Zakat Maal
  void _submitMaal() async {
    final authCtrl = AuthController.to;
    if (!authCtrl.isAuthenticated) {
      _showLoginRequired();
      return;
    }

    final obligation = _calculationResult?['obligation_amount'] ?? 0;
    if (obligation <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nominal zakat maal belum mencapai batas nisab syariah.')),
      );
      return;
    }

    setState(() => _isSubmittingMaal = true);
    try {
      final res = await ApiClient().dio.post('/zakat/initiate', data: {
        'type': 'maal',
        'maal_category': _maalCategory,
        'wealth_amount': double.tryParse(_wealthCtrl.text) ?? 0,
        'nisab_amount': (_calculationResult?['nisab_amount'] as num?)?.toDouble() ?? 0,
        'total_amount': (obligation as num).toDouble(),
        'payment_method': 'midtrans',
      });

      if (mounted && res.data['success'] == true) {
        setState(() => _isSubmittingMaal = false);
        final snapToken = res.data['data']?['snap_token'];
        final orderId = res.data['data']?['order_id'] ?? '';

        if (snapToken != null) {
          _openMidtransCheckout(snapToken, orderId, 'Zakat Maal');
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmittingMaal = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal memproses zakat maal.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _openMidtransCheckout(String snapToken, String orderId, String title) async {
    await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => MidtransSnapScreen(
          snapToken: snapToken,
          orderId: orderId,
          title: 'Bayar $title (Midtrans)',
        ),
      ),
    );
    _syncTransactionStatus(orderId);
  }

  Future<void> _syncTransactionStatus(String orderId) async {
    try {
      await ApiClient().dio.post('/zakat/$orderId/sync-status');
      if (mounted) {
        _tabController.animateTo(3);
        _fetchMyTransactions();
      }
    } catch (_) {}
  }

  void _showLoginRequired() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Login Diperlukan'),
        content: const Text('Silakan masuk akun terlebih dahulu untuk melakukan pembayaran zakat online.'),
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
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengelolaan Zakat Masjid BGC'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelColor: Colors.white,
          unselectedLabelColor: const Color(0xFFD1FAE5),
          indicatorColor: const Color(0xFFFBBF24),
          indicatorWeight: 3.5,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          tabs: const [
            Tab(icon: Icon(Icons.rice_bowl_outlined), text: 'Zakat Fitrah'),
            Tab(icon: Icon(Icons.calculate_outlined), text: 'Kalkulator Maal'),
            Tab(icon: Icon(Icons.groups_outlined), text: '8 Asnaf & Salur'),
            Tab(icon: Icon(Icons.history), text: 'Riwayat Saya'),
          ],
        ),
      ),
      body: _isLoading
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
                            'Kalkulator & data zakat aktif dari penyimpanan HP.',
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
                      _buildFitrahTab(),
                      _buildMaalTab(),
                      _buildAsnafTab(),
                      _buildMyTransactionsTab(),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  // ─── TAB 1: ZAKAT FITRAH ──────────────────────────────────────────
  Widget _buildFitrahTab() {
    final rateCash = (double.tryParse(_activePeriod?['fitrah_cash']?.toString() ?? '45000') ?? 45000).toInt();
    final rateRice = double.tryParse(_activePeriod?['fitrah_rice_kg']?.toString() ?? '2.5') ?? 2.5;

    final totalCash = _fitrahSouls * rateCash;
    final totalRice = _fitrahSouls * rateRice;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BouncyCard(
            color: Colors.green.shade50,
            border: Border.all(color: Colors.green.shade200),
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.info_outline_rounded, color: AppTheme.primary, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ketentuan Zakat Fitrah ${_activePeriod?['hijri_year'] ?? '1447 H'}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tarif per jiwa: ${rateRice.toStringAsFixed(1)} Kg Beras atau ${CurrencyFormatter.format(rateCash)} uang tunai/online.',
                        style: const TextStyle(fontSize: 12, color: AppTheme.textDark),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text('Formulir Pembayaran Zakat Fitrah', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),

          TextField(
            controller: _fitrahNameCtrl,
            decoration: InputDecoration(
              labelText: 'Nama Muzakki / Kepala Keluarga *',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _fitrahPhoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: 'Nomor WhatsApp / HP',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 16),

          const Text('Bentuk Penunaian Zakat:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          Row(
            children: [
              Expanded(
                child: RadioListTile<String>(
                  title: const Text('Uang (Midtrans)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  value: 'cash',
                  groupValue: _fitrahType,
                  onChanged: (v) => setState(() => _fitrahType = v ?? 'cash'),
                ),
              ),
              Expanded(
                child: RadioListTile<String>(
                  title: const Text('Beras (Masjid)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  value: 'rice',
                  groupValue: _fitrahType,
                  onChanged: (v) => setState(() => _fitrahType = v ?? 'rice'),
                ),
              ),
            ],
          ),

          const Text('Jumlah Jiwa yang Dibayarkan:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 8),
          Row(
            children: [
              BouncyPress(
                onTap: _fitrahSouls > 1 ? () => setState(() => _fitrahSouls--) : null,
                child: const Icon(Icons.remove_circle_outline, size: 30),
              ),
              const SizedBox(width: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('$_fitrahSouls Jiwa', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 14),
              BouncyPress(
                onTap: () => setState(() => _fitrahSouls++),
                child: const Icon(Icons.add_circle_outline, size: 30, color: AppTheme.primary),
              ),
            ],
          ),

          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.primary.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.primary.withOpacity(0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Total Kewajiban Zakat:', style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                const SizedBox(height: 4),
                if (_fitrahType == 'cash')
                  AnimatedCounterText(
                    value: totalCash,
                    isCurrency: true,
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppTheme.primary),
                  )
                else
                  Text(
                    '${totalRice.toStringAsFixed(1)} Kg Beras',
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppTheme.primary),
                  ),
                const SizedBox(height: 4),
                Text(
                  _fitrahType == 'cash'
                      ? 'Dapat dibayar via QRIS, GoPay, OVO, atau Virtual Account Bank.'
                      : 'Beras diserahkan langsung ke posko amil masjid setelah pendaftaran.',
                  style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isSubmittingFitrah ? null : () {
                HapticFeedback.lightImpact();
                _submitFitrah();
              },
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _isSubmittingFitrah
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(
                      _fitrahType == 'cash' ? 'Bayar Sekarang via Midtrans' : 'Daftar Penyerahan Beras',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── TAB 2: KALKULATOR & BAYAR MAAL ──────────────────────────────
  Widget _buildMaalTab() {
    final categories = [
      {'key': 'emas_perak', 'label': 'Emas / Logam Mulia'},
      {'key': 'tabungan_kas', 'label': 'Tabungan / Kas / Deposito'},
      {'key': 'perdagangan', 'label': 'Perniagaan / Usaha Dagang'},
      {'key': 'profesi', 'label': 'Penghasilan / Profesi Bulanan'},
      {'key': 'pertanian', 'label': 'Pertanian / Panen'},
    ];

    final isObligatory = _calculationResult?['is_obligatory'] == true;
    final obligation = _calculationResult?['obligation_amount'] ?? 0;
    final explanation = _calculationResult?['explanation'] ?? '';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Kategori Harta Zakat Maal:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _maalCategory,
            decoration: InputDecoration(
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
            items: categories.map((c) => DropdownMenuItem(value: c['key'], child: Text(c['label']!))).toList(),
            onChanged: (v) {
              setState(() => _maalCategory = v ?? 'emas_perak');
              _calculateMaal();
            },
          ),
          const SizedBox(height: 16),

          TextField(
            controller: _wealthCtrl,
            keyboardType: TextInputType.number,
            onChanged: (_) => _calculateMaal(),
            decoration: InputDecoration(
              labelText: _maalCategory == 'profesi' ? 'Penghasilan Total (Rp)' : 'Total Nilai Harta / Aset (Rp)',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              prefixText: 'Rp ',
            ),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _debtCtrl,
            keyboardType: TextInputType.number,
            onChanged: (_) => _calculateMaal(),
            decoration: InputDecoration(
              labelText: 'Hutang / Biaya Operasional Mendesak (Rp)',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              prefixText: 'Rp ',
            ),
          ),
          const SizedBox(height: 16),

          // Hasil Kalkulasi Syariah
          BouncyCard(
            color: isObligatory ? Colors.green.shade50 : Colors.amber.shade50,
            border: Border.all(color: isObligatory ? Colors.green.shade300 : Colors.amber.shade300),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Status Kewajiban:',
                      style: TextStyle(fontWeight: FontWeight.bold, color: isObligatory ? Colors.green.shade900 : Colors.amber.shade900),
                    ),
                    if (isObligatory)
                      PulsingBadge(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF047857),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text('WAJIB ZAKAT (2.5%)', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade700,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text('BELUM WAJIB NISAB', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('Nominal Kewajiban Zakat:', style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                const SizedBox(height: 4),
                AnimatedCounterText(
                  value: obligation,
                  isCurrency: true,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: isObligatory ? const Color(0xFF047857) : Colors.amber.shade900,
                  ),
                ),
                const SizedBox(height: 8),
                Text(explanation, style: const TextStyle(fontSize: 12, height: 1.4)),
              ],
            ),
          ),

          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: (!isObligatory || _isSubmittingMaal) ? null : () {
                HapticFeedback.lightImpact();
                _submitMaal();
              },
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _isSubmittingMaal
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Bayar Zakat Maal via Midtrans', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  // ─── TAB 3: 8 ASNAF & PENYALURAN ───────────────────────────────────
  Widget _buildAsnafTab() {
    final asnafs = [
      {'title': '1. Fakir', 'desc': 'Orang yang tidak memiliki harta dan penghasilan cukup untuk kebutuhan pokok.'},
      {'title': '2. Miskin', 'desc': 'Orang yang memiliki pekerjaan tetapi hasilnya tidak mencukupi kehidupan.'},
      {'title': '3. Amil', 'desc': 'Petugas yang mengumpulkan, mencatat, dan menyalurkan zakat secara amanah.'},
      {'title': '4. Muallaf', 'desc': 'Orang yang baru masuk Islam atau dirangkul hatinya pada keteguhan iman.'},
      {'title': '5. Riqab', 'desc': 'Bantuan pembebasan jeratan perbudakan / keterkungkungan hak asasi.'},
      {'title': '6. Gharimin', 'desc': 'Orang yang terlilit hutang untuk mempertahankan kebutuhan primer keluarga.'},
      {'title': '7. Fisabilillah', 'desc': 'Pejuang dakwah, guru ngaji, dan kemaslahatan penegakan syariat Islam.'},
      {'title': '8. Ibnu Sabil', 'desc': 'Musafir atau perantau yang kehabisan bekal dalam perjalanan ketaatan.'},
    ];

    return RefreshIndicator(
      onRefresh: _fetchZakatDistributions,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Bukti Penyaluran Zakat ke Mustahik',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primary),
          ),
          const SizedBox(height: 10),
          if (_zakatDistributions.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Belum ada data penyaluran zakat tercatat.',
                  style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                ),
              ),
            )
          else
            ..._zakatDistributions.map((zd) {
              final docUrl = ApiConstants.resolveStorageUrl(zd['documentation_url']?.toString());
              final notes = (zd['notes']?.toString() ?? '').trim();
              final amt = num.tryParse(zd['amount']?.toString() ?? '0') ?? 0;
              final rice = num.tryParse(zd['rice_kg']?.toString() ?? '0') ?? 0;
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              zd['recipient_name']?.toString() ?? zd['mustahik_name']?.toString() ?? '-',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              amt > 0 ? CurrencyFormatter.format(amt) : '$rice Kg Beras',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green.shade800),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Asnaf: ${(zd['asnaf_category'] ?? '-').toString().toUpperCase()} • ${zd['distributed_at'] ?? '-'}',
                        style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                      ),
                      if (notes.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(notes, style: const TextStyle(fontSize: 12)),
                      ],
                      if (docUrl.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(
                            docUrl,
                            height: 170,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              height: 100,
                              color: Colors.grey.shade100,
                              child: const Center(child: Icon(Icons.broken_image_outlined, color: Colors.grey)),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
          const SizedBox(height: 16),
          const Text(
            '8 Golongan Penerima Zakat (Asnaf)',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppTheme.primary),
          ),
          const SizedBox(height: 10),
          ...List.generate(asnafs.length, (idx) {
            final a = asnafs[idx];
            return StaggeredSlideFade(
              index: idx,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: BouncyCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withOpacity(0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            '${idx + 1}',
                            style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(a['title']!, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            const SizedBox(height: 3),
                            Text(a['desc']!, style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  // ─── TAB 4: RIWAYAT SAYA ──────────────────────────────────────────
  Widget _buildMyTransactionsTab() {
    final user = AuthController.to.user.value;
    if (user == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            const Text('Masuk untuk melihat riwayat zakat Anda'),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => Get.toNamed(AppRoutes.login),
              child: const Text('Masuk Akun'),
            ),
          ],
        ),
      );
    }

    if (_isLoadingMyTransactions) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_myTransactions.isEmpty) {
      return const Center(child: Text('Belum ada riwayat transaksi zakat.'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _myTransactions.length,
      itemBuilder: (ctx, idx) {
        final tx = _myTransactions[idx];
        final statusVal = (tx['payment_status'] ?? tx['status'] ?? 'pending').toString().toLowerCase();
        final isPaid = statusVal == 'paid' || statusVal == 'completed' || statusVal == 'success';
        final isPending = statusVal == 'pending';
        final isCancelled = statusVal == 'cancelled' || statusVal == 'cancel' || statusVal == 'expired' || statusVal == 'expire';
        final snapToken = tx['snap_token']?.toString() ??
            RegExp(r'/vtweb/([A-Za-z0-9\-]+)').firstMatch(tx['payment_url']?.toString() ?? '')?.group(1) ??
            '';
        final amountVal = tx['total_amount'] ?? tx['amount'] ?? 0;
        final riceVal = tx['total_rice_kg'] ?? tx['rice_kg'];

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
                        (tx['type'] == 'fitrah' ? 'Zakat Fitrah' : 'Zakat Maal').toUpperCase(),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.primary),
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
                              ? 'BERHASIL'
                              : (isPending
                                  ? 'MENUNGGU'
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
                  Text('Order ID: ${tx['order_id']}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 4),
                  if (amountVal is num && amountVal > 0)
                    Text(
                      CurrencyFormatter.format(amountVal),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    )
                  else if (riceVal != null)
                    Text(
                      '$riceVal Kg Beras (${tx['number_of_souls']} Jiwa)',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
                            onPressed: () => _openMidtransCheckout(snapToken, tx['order_id']?.toString() ?? '', 'Zakat'),
                          ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.sync, size: 16),
                          label: const Text('Cek Status'),
                          onPressed: () => _syncTransactionStatus(tx['order_id']),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
                          icon: const Icon(Icons.cancel_outlined, size: 16),
                          label: const Text('Batalkan'),
                          onPressed: () async {
                            final orderId = tx['order_id']?.toString() ?? '';
                            if (orderId.isEmpty) return;
                            final okCancel = await showDialog<bool>(
                              context: context,
                              builder: (dCtx) => AlertDialog(
                                title: const Text('Batalkan Zakat?'),
                                content: Text('Transaksi $orderId akan diubah menjadi Dibatalkan.'),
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
                              await ApiClient().dio.post('/zakat/$orderId/cancel');
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Transaksi zakat dibatalkan.'), backgroundColor: Colors.grey),
                                );
                              }
                              _fetchMyTransactions();
                            } on DioException catch (e) {
                              final serverMsg = (e.response?.data is Map)
                                  ? (e.response?.data['detail'] ?? e.response?.data['message'])?.toString()
                                  : null;
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(serverMsg ?? 'Gagal membatalkan transaksi (${e.response?.statusCode ?? 'koneksi'}).'),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                              }
                            } catch (_) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Gagal membatalkan transaksi.'), backgroundColor: Colors.red),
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
    );
  }
}
