// Halaman pusat admin masjid untuk akses cepat menu pengelolaan.
import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart' as dio_pkg;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../Aplikasi/Rute/DaftarRute.dart';
import '../../../Inti/Konstanta/KonstantaApi.dart';
import '../../../Inti/Jaringan/KlienApi.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';
import '../../../Inti/Utilitas/FormatMataUang.dart';
import '../../../Inti/Utilitas/FormatTanggal.dart';
import '../../../Bersama/Pengendali/PengendaliAutentikasi.dart';

/// Animated dialog helper — slide up + fade in with spring curve
Future<T?> _showAnimatedDialog<T>({
  required BuildContext context,
  required Widget Function(BuildContext) builder,
  bool barrierDismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 350),
    pageBuilder: (ctx, anim, secondAnim) => builder(ctx),
    transitionBuilder: (ctx, anim, secondAnim, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
      return SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero).animate(curved),
        child: FadeTransition(opacity: curved, child: child),
      );
    },
  );
}

class AdminHubScreen extends StatefulWidget {
  const AdminHubScreen({super.key});

  @override
  State<AdminHubScreen> createState() => _AdminHubScreenState();
}

class _AdminHubScreenState extends State<AdminHubScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Data lists
  List<dynamic> _announcements = [];
  List<dynamic> _events = [];
  List<dynamic> _campaigns = [];
  List<dynamic> _socialApplications = [];
  List<dynamic> _tasks = [];
  List<dynamic> _transactions = [];
  List<dynamic> _users = [];
  List<dynamic> _activityLogs = [];
  List<dynamic> _facilityReports = [];
  List<dynamic> _txCategories = [];
  List<dynamic> _socialPrograms = [];
  List<dynamic> _qurbanPackages = [];
  List<dynamic> _qurbanAnimals = [];
  List<dynamic> _qurbanDistributions = [];
  List<dynamic> _qurbanParticipants = [];
  List<dynamic> _zakatPeriods = [];
  List<dynamic> _zakatTransactions = [];
  List<dynamic> _zakatDistributions = [];
  List<dynamic> _donationsList = [];
  Timer? _logTimer;

  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 10, vsync: this);
    _refreshAllData();
    _logTimer = Timer.periodic(const Duration(seconds: 5), (_) => _refreshActivityLogsSilent());
  }

  @override
  void dispose() {
    _logTimer?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _refreshActivityLogsSilent() async {
    try {
      final res = await ApiClient().dio.get('/admin/activity-logs');
      if (mounted && res.data['success'] == true) {
        setState(() {
          _activityLogs = res.data['data'] as List? ?? [];
        });
      }
    } catch (_) {}
  }

  Future<dynamic> _safeGet(String path) async {
    try {
      final res = await ApiClient().dio.get(path);
      return res.data;
    } catch (_) {
      return null;
    }
  }

  List<dynamic> _extractList(dynamic body) {
    if (body == null || body is! Map) return [];
    final data = body['data'];
    if (data is List) return data;
    if (data is Map && data['data'] is List) return data['data'] as List;
    return [];
  }

  Future<void> _refreshAllData() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        _safeGet('/admin/announcements'),
        _safeGet('/events?per_page=50&include_past=true'),
        _safeGet('/donation-campaigns?per_page=50&include_completed=true'),
        _safeGet('/admin/social-applications'),
        _safeGet('/admin/tasks'),
        _safeGet('/admin/transactions'),
        _safeGet('/admin/users'),
        _safeGet('/admin/activity-logs'),
        _safeGet('/admin/facility-reports'),
        _safeGet('/admin/transaction-categories'),
        _safeGet('/social-programs?include_completed=true'),
        _safeGet('/qurban/packages?include_completed=true'),
        _safeGet('/qurban/animals'),
        _safeGet('/qurban/distributions'),
        _safeGet('/admin/qurban-participants'),
        _safeGet('/zakat/periods'),
        _safeGet('/admin/zakat-transactions'),
        _safeGet('/zakat/distributions'),
        _safeGet('/admin/donations'),
      ]);

      if (mounted) {
        setState(() {
          _announcements = _extractList(results[0]);
          _events = _extractList(results[1]);
          _campaigns = _extractList(results[2]);
          _socialApplications = _extractList(results[3]);
          _tasks = _extractList(results[4]);
          _transactions = _extractList(results[5]);
          _users = _extractList(results[6]);
          _activityLogs = _extractList(results[7]);
          _facilityReports = _extractList(results[8]);
          _txCategories = _extractList(results[9]);
          _socialPrograms = _extractList(results[10]);
          _qurbanPackages = _extractList(results[11]);
          _qurbanAnimals = _extractList(results[12]);
          _qurbanDistributions = _extractList(results[13]);
          _qurbanParticipants = _extractList(results[14]);
          _zakatPeriods = _extractList(results[15]);
          _zakatTransactions = _extractList(results[16]);
          _zakatDistributions = _extractList(results[17]);
          _donationsList = _extractList(results[18]);
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // -------------------------------------------------------------
  // CRUD WARTA / PENGUMUMAN
  // -------------------------------------------------------------
  void _showAddAnnouncementDialog() {
    final messenger = ScaffoldMessenger.of(context);
    final titleCtrl = TextEditingController();
    final contentCtrl = TextEditingController();
    final expiresAtCtrl = TextEditingController();
    String status = 'published';
    bool isPinned = false;

    _showAnimatedDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          title: const Text('Buat Warta / Pengumuman'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Judul Warta *'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: contentCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Isi Pengumuman *'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: status,
                  decoration: const InputDecoration(labelText: 'Status Publikasi'),
                  items: const [
                    DropdownMenuItem(value: 'published', child: Text('Langsung Terbitkan (Tayang)')),
                    DropdownMenuItem(value: 'draft', child: Text('Simpan sebagai Draf')),
                    DropdownMenuItem(value: 'completed', child: Text('Selesai')),
                  ],
                  onChanged: (v) => setDlgState(() => status = v ?? 'published'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: expiresAtCtrl,
                  decoration: const InputDecoration(labelText: 'Tayang Sampai (YYYY-MM-DD, opsional)'),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Sematkan di paling atas (Pin)', style: TextStyle(fontSize: 13)),
                  value: isPinned,
                  onChanged: (v) => setDlgState(() => isPinned = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty || contentCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                try {
                  await ApiClient().dio.post('/admin/announcements', data: {
                    'title': titleCtrl.text.trim(),
                    'content': contentCtrl.text.trim(),
                    'status': status,
                    'is_pinned': isPinned,
                    'expires_at': expiresAtCtrl.text.trim().isEmpty ? null : expiresAtCtrl.text.trim(),
                    'published_at': status == 'published' ? DateTime.now().toIso8601String() : null,
                  });
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Warta pengumuman berhasil disimpan.'), backgroundColor: Colors.green),
                    );
                    _refreshAllData();
                  }
                } catch (_) {
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Gagal menyimpan warta.'), backgroundColor: Colors.red),
                    );
                  }
                }
              },
              child: const Text('Simpan Warta'),
            ),
          ],
        ),
      ),
    );
  }

  void _deleteAnnouncement(int id) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirm = await _showAnimatedDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Warta'),
        content: const Text('Apakah Anda yakin ingin menghapus warta pengumuman ini?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await ApiClient().dio.delete('/admin/announcements/$id');
        if (mounted) {
          messenger.showSnackBar(
            const SnackBar(content: Text('Warta berhasil dihapus.'), backgroundColor: Colors.green),
          );
          _refreshAllData();
        }
      } catch (_) {
        if (mounted) {
          messenger.showSnackBar(
            const SnackBar(content: Text('Gagal menghapus warta.'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  // -------------------------------------------------------------
  // CRUD KEGIATAN & LIHAT PENDAFTAR
  // -------------------------------------------------------------
  void _showAddEventDialog() {
    final messenger = ScaffoldMessenger.of(context);
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final locationCtrl = TextEditingController(text: 'Masjid Bukit Gading Cisoka');
    final organizerCtrl = TextEditingController(text: 'DKM Masjid BGC');
    final capacityCtrl = TextEditingController(text: '100');
    final dateCtrl = TextEditingController(text: DateTime.now().toString().substring(0, 10));
    final timeCtrl = TextEditingController(text: '08:30');
    bool isOpen = true;

    _showAnimatedDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          title: const Text('Buat Kegiatan / Kajian'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Nama Kegiatan *')),
                const SizedBox(height: 10),
                TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Deskripsi Kegiatan *')),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: TextField(controller: dateCtrl, decoration: const InputDecoration(labelText: 'Tanggal (YYYY-MM-DD)'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: timeCtrl, decoration: const InputDecoration(labelText: 'Jam (HH:MM)'))),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(controller: locationCtrl, decoration: const InputDecoration(labelText: 'Lokasi *')),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: TextField(controller: capacityCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Kapasitas Kuota'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: organizerCtrl, decoration: const InputDecoration(labelText: 'Penyelenggara'))),
                  ],
                ),
                const SizedBox(height: 10),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Buka Pendaftaran untuk Jamaah', style: TextStyle(fontSize: 13)),
                  value: isOpen,
                  onChanged: (v) => setDlgState(() => isOpen = v ?? true),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                try {
                  await ApiClient().dio.post('/admin/events', data: {
                    'title': titleCtrl.text.trim(),
                    'description': descCtrl.text.trim(),
                    'location': locationCtrl.text.trim(),
                    'event_date': dateCtrl.text.trim(),
                    'event_time': '${timeCtrl.text.trim()}:00',
                    'capacity': int.tryParse(capacityCtrl.text) ?? 100,
                    'organizer': organizerCtrl.text.trim(),
                    'is_registration_open': isOpen,
                    'status': 'planned',
                  });
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Kegiatan berhasil dibuat.'), backgroundColor: Colors.green),
                    );
                    _refreshAllData();
                  }
                } catch (_) {
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Gagal membuat kegiatan.'), backgroundColor: Colors.red),
                    );
                  }
                }
              },
              child: const Text('Simpan Kegiatan'),
            ),
          ],
        ),
      ),
    );
  }

  void _showEventParticipants(dynamic event) async {
    final messenger = ScaffoldMessenger.of(context);
    _showAnimatedDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final res = await ApiClient().dio.get('/admin/events/${event['id']}/participants');
      if (mounted) Navigator.pop(context); // close loader

      final rawData = res.data['data'];
      final participants = rawData is List
          ? rawData
          : (rawData?['participants'] as List? ?? []);

      if (!mounted) return;

      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (ctx) => DraggableScrollableSheet(
          initialChildSize: 0.7,
          minChildSize: 0.4,
          maxChildSize: 0.95,
          expand: false,
          builder: (_, controller) => Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Daftar Pendaftar Kegiatan',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.primary),
                ),
                Text(
                  event['title'] ?? '',
                  style: const TextStyle(fontSize: 14, color: AppTheme.textMuted),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(8)),
                  child: Text(
                    'Total Pendaftar: ${participants.length} Jamaah',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.green.shade800),
                  ),
                ),
                const Divider(height: 20),
                Expanded(
                  child: participants.isEmpty
                      ? const Center(child: Text('Belum ada jamaah yang mendaftar.'))
                      : ListView.separated(
                          controller: controller,
                          itemCount: participants.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, idx) {
                            final p = participants[idx];
                            final pStatus = (p['status'] ?? 'registered').toString().toLowerCase();
                            final isAttended = pStatus == 'attended';
                            final dynamic nestedUser = p['user'];
                            final user = nestedUser is Map
                                ? nestedUser
                                : <String, dynamic>{
                                    'name': p['name'],
                                    'email': p['email'],
                                    'phone': p['phone'],
                                  };
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor: AppTheme.primary,
                                child: Text('${idx + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                              ),
                              title: Text(user['name'] ?? 'Jamaah', style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Email: ${user['email'] ?? '-'}', style: const TextStyle(fontSize: 12)),
                                  Text('No. HP / WA: ${user['phone'] ?? '-'}', style: const TextStyle(fontSize: 12, color: AppTheme.primary)),
                                  Text('Waktu Daftar: ${DateFormatter.formatWithTime(p['registered_at'])}', style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          minimumSize: Size.zero,
                                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        onPressed: () async {
                                          try {
                                            final nextSt = isAttended ? 'registered' : 'attended';
                                            await ApiClient().dio.put('/admin/event-registrations/${p['id']}/status', data: {'status': nextSt});
                                            if (Navigator.canPop(ctx)) Navigator.pop(ctx);
                                            messenger.showSnackBar(const SnackBar(content: Text('Status kehadiran diperbarui.'), backgroundColor: Colors.green));
                                            _showEventParticipants(event);
                                          } catch (_) {
                                            messenger.showSnackBar(const SnackBar(content: Text('Gagal memperbarui kehadiran.'), backgroundColor: Colors.red));
                                          }
                                        },
                                        child: Text(isAttended ? 'Batal Hadir' : 'Tandai Hadir', style: const TextStyle(fontSize: 11)),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              trailing: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isAttended ? Colors.blue.shade100 : Colors.green.shade100,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  isAttended ? 'Hadir' : 'Terdaftar',
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: isAttended ? Colors.blue.shade800 : Colors.green.shade800),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        Navigator.pop(context); // close loader
        messenger.showSnackBar(
          const SnackBar(content: Text('Gagal memuat data pendaftar.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _deleteEvent(int id) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirm = await _showAnimatedDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Kegiatan'),
        content: const Text('Apakah Anda yakin ingin menghapus jadwal kegiatan ini?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red), onPressed: () => Navigator.pop(ctx, true), child: const Text('Hapus')),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await ApiClient().dio.delete('/admin/events/$id');
        if (mounted) {
          messenger.showSnackBar(
            const SnackBar(content: Text('Kegiatan berhasil dihapus.'), backgroundColor: Colors.green),
          );
          _refreshAllData();
        }
      } catch (_) {
        if (mounted) {
          messenger.showSnackBar(
            const SnackBar(content: Text('Gagal menghapus kegiatan.'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  // -------------------------------------------------------------
  // CRUD DONASI & VERIFIKASI BANSOS
  // -------------------------------------------------------------
  void _showAddCampaignDialog([Map<String, dynamic>? item]) {
    final messenger = ScaffoldMessenger.of(context);
    final titleCtrl = TextEditingController(text: item?['title']?.toString() ?? '');
    final descCtrl = TextEditingController(text: item?['description']?.toString() ?? '');
    final initTarget = item != null ? ((double.tryParse(item['target_amount']?.toString() ?? '0') ?? 0).round().toString()) : '10000000';
    final targetCtrl = TextEditingController(text: initTarget);
    String campStatus = (item?['status']?.toString().toLowerCase() == 'completed') ? 'completed' : 'active';

    _showAnimatedDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) => AlertDialog(
          title: Text(item == null ? 'Buat Kampanye Donasi & Infaq' : 'Edit Kampanye Donasi'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Nama Kampanye *')),
                const SizedBox(height: 10),
                TextField(controller: descCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Deskripsi Kebutuhan *')),
                const SizedBox(height: 10),
                TextField(controller: targetCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Target Dana (Rp) *')),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: campStatus,
                  decoration: const InputDecoration(labelText: 'Status Kampanye'),
                  items: const [
                    DropdownMenuItem(value: 'active', child: Text('Aktif (Buka Donasi)')),
                    DropdownMenuItem(value: 'completed', child: Text('Selesai')),
                  ],
                  onChanged: (v) => setDlg(() => campStatus = v ?? 'active'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                try {
                  final target = double.tryParse(targetCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
                  final payload = {
                    'title': titleCtrl.text.trim(),
                    'description': descCtrl.text.trim(),
                    'target_amount': target,
                    'start_date': item?['start_date']?.toString().substring(0, 10) ?? DateTime.now().toIso8601String().substring(0, 10),
                    'end_date': item?['end_date'],
                    'status': campStatus,
                  };
                  if (item == null) {
                    await ApiClient().dio.post('/admin/donation-campaigns', data: payload);
                  } else {
                    await ApiClient().dio.put('/admin/donation-campaigns/${item['id']}', data: payload);
                  }
                  if (mounted) {
                    messenger.showSnackBar(
                      SnackBar(content: Text(item == null ? 'Kampanye donasi berhasil ditambahkan.' : 'Kampanye donasi diperbarui.'), backgroundColor: Colors.green),
                    );
                    _refreshAllData();
                  }
                } catch (_) {
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Gagal menyimpan kampanye donasi.'), backgroundColor: Colors.red),
                    );
                  }
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditDonationTxDialog(Map<String, dynamic> don) {
    final messenger = ScaffoldMessenger.of(context);
    final rawSt = (don['payment_status'] ?? 'pending').toString().toLowerCase();
    String donStatus = (rawSt == 'paid' || rawSt == 'success' || rawSt == 'settlement')
        ? 'success'
        : ((rawSt == 'cancelled' || rawSt == 'failed' || rawSt == 'expired') ? 'cancelled' : 'pending');
    final initAmt = ((double.tryParse(don['amount']?.toString() ?? '0') ?? 0).round()).toString();
    final amtCtrl = TextEditingController(text: initAmt);

    _showAnimatedDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) => AlertDialog(
          title: const Text('Edit Transaksi Donasi'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amtCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Nominal Donasi (Rp)'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: donStatus,
                decoration: const InputDecoration(labelText: 'Status Pembayaran'),
                items: const [
                  DropdownMenuItem(value: 'pending', child: Text('PENDING')),
                  DropdownMenuItem(value: 'success', child: Text('PAID / LUNAS')),
                  DropdownMenuItem(value: 'cancelled', child: Text('CANCELLED')),
                ],
                onChanged: (v) => setDlg(() => donStatus = v ?? donStatus),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  final amt = double.tryParse(amtCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
                  await ApiClient().dio.put('/admin/donations/${don['id']}', data: {
                    'amount': amt,
                    'status': donStatus,
                  });
                  if (mounted) {
                    messenger.showSnackBar(const SnackBar(content: Text('Transaksi donasi diperbarui.'), backgroundColor: Colors.green));
                    _refreshAllData();
                  }
                } catch (_) {
                  if (mounted) {
                    messenger.showSnackBar(const SnackBar(content: Text('Gagal memperbarui transaksi donasi.'), backgroundColor: Colors.red));
                  }
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  void _showReviewBansosDialog(dynamic app) {
    final messenger = ScaffoldMessenger.of(context);
    final rawSt = (app['status'] ?? 'approved').toString().toLowerCase();
    String status = (rawSt == 'completed' || rawSt == 'distributed')
        ? 'distributed'
        : (['pending', 'approved', 'rejected'].contains(rawSt) ? rawSt : 'approved');
    final notesCtrl = TextEditingController(text: app['notes'] ?? '');

    _showAnimatedDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withOpacity(0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.verified_user_outlined, color: AppTheme.primary, size: 22),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Verifikasi: ${app['applicant_name']}',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Program: ${app['program']?['title'] ?? '-'}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        const SizedBox(height: 4),
                        Text('Kebutuhan: ${CurrencyFormatter.format(app['requested_amount'])}', style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold, fontSize: 13)),
                        const SizedBox(height: 4),
                        Text('Alasan: ${app['reason']}', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: status,
                    decoration: InputDecoration(
                      labelText: 'Keputusan Verifikasi *',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'pending', child: Text('Menunggu')),
                      DropdownMenuItem(value: 'approved', child: Text('Setujui Permohonan')),
                      DropdownMenuItem(value: 'distributed', child: Text('Selesai Disalurkan')),
                      DropdownMenuItem(value: 'rejected', child: Text('Tolak Permohonan')),
                    ],
                    onChanged: (v) => setDlgState(() => status = v ?? 'approved'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'Catatan Hasil Survei / Alasan Pengurus',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Batal', style: TextStyle(color: Colors.grey)),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        ),
                        onPressed: () async {
                          Navigator.pop(ctx);
                          try {
                            await ApiClient().dio.post('/admin/social-applications/${app['id']}/review', data: {
                              'status': status,
                              'notes': notesCtrl.text.trim(),
                            });
                            if (mounted) {
                              messenger.showSnackBar(
                                const SnackBar(content: Text('Status permohonan bansos berhasil diperbarui.'), backgroundColor: Colors.green),
                              );
                              _refreshAllData();
                            }
                          } catch (_) {
                            if (mounted) {
                              messenger.showSnackBar(
                                const SnackBar(content: Text('Gagal memperbarui status permohonan.'), backgroundColor: Colors.red),
                              );
                            }
                          }
                        },
                        child: const Text('Simpan Verifikasi', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------
  // CRUD KAS & TUGAS MARBOT
  // -------------------------------------------------------------
  void _showAddTransactionDialog() {
    final messenger = ScaffoldMessenger.of(context);
    String type = 'income';
    int? selectedCatId = _txCategories.isNotEmpty
        ? int.tryParse(_txCategories.first['id']?.toString() ?? '1')
        : 1;
    final amountCtrl = TextEditingController(text: '100000');
    final descCtrl = TextEditingController();

    _showAnimatedDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          title: const Text('Catat Transaksi Kas'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: type,
                  decoration: const InputDecoration(labelText: 'Jenis Transaksi *'),
                  items: const [
                    DropdownMenuItem(value: 'income', child: Text('Pemasukan (Infaq / Sedekah)')),
                    DropdownMenuItem(value: 'expense', child: Text('Pengeluaran (Operasional / Perbaikan)')),
                  ],
                  onChanged: (v) => setDlgState(() => type = v ?? 'income'),
                ),
                if (_txCategories.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    value: selectedCatId,
                    decoration: const InputDecoration(labelText: 'Kategori *'),
                    items: _txCategories.map((c) {
                      final cid = int.tryParse(c['id']?.toString() ?? '1') ?? 1;
                      return DropdownMenuItem<int>(
                        value: cid,
                        child: Text('${c['name'] ?? 'Kategori'} (${c['type'] ?? ''})'),
                      );
                    }).toList(),
                    onChanged: (v) => setDlgState(() => selectedCatId = v),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Nominal (Rp) *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Keterangan Transaksi *', hintText: 'Misal: Pembelian lampu penerangan masjid'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                final amount = double.tryParse(amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
                if (amount <= 0 || descCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                try {
                  await ApiClient().dio.post('/admin/transactions', data: {
                    'type': type,
                    'category_id': selectedCatId ?? 1,
                    'amount': amount,
                    'description': descCtrl.text.trim(),
                    'transaction_date': DateTime.now().toIso8601String().substring(0, 10),
                    'status': 'verified',
                  });
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Transaksi kas berhasil dicatat dan diverifikasi.'), backgroundColor: Colors.green),
                    );
                    _refreshAllData();
                  }
                } catch (_) {
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Gagal mencatat transaksi kas.'), backgroundColor: Colors.red),
                    );
                  }
                }
              },
              child: const Text('Catat Transaksi'),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddTaskDialog() {
    final messenger = ScaffoldMessenger.of(context);
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final locCtrl = TextEditingController(text: 'Area Utama Masjid BGC');
    String priority = 'medium';

    _showAnimatedDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.orange.withOpacity(0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.build_circle_outlined, color: Colors.orange, size: 22),
                      ),
                      const SizedBox(width: 10),
                      const Text('Beri Tugas ke Marbot', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: titleCtrl,
                    decoration: InputDecoration(
                      labelText: 'Nama Tugas *',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Instruksi Tugas *',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: locCtrl,
                    decoration: InputDecoration(
                      labelText: 'Lokasi *',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: priority,
                    decoration: InputDecoration(
                      labelText: 'Tingkat Prioritas',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'low', child: Text('Rendah')),
                      DropdownMenuItem(value: 'medium', child: Text('Sedang')),
                      DropdownMenuItem(value: 'high', child: Text('Tinggi')),
                      DropdownMenuItem(value: 'urgent', child: Text('Darurat / Segera')),
                    ],
                    onChanged: (v) => setDlgState(() => priority = v ?? 'medium'),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Batal', style: TextStyle(color: Colors.grey)),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        ),
                        onPressed: () async {
                          if (titleCtrl.text.trim().isEmpty) return;
                          Navigator.pop(ctx);
                          try {
                            await ApiClient().dio.post('/admin/tasks', data: {
                              'title': titleCtrl.text.trim(),
                              'description': descCtrl.text.trim(),
                              'location': locCtrl.text.trim(),
                              'priority': priority,
                              'status': 'pending',
                              'assigned_to': 3, // marbot user ID default
                            });
                            if (mounted) {
                              messenger.showSnackBar(
                                const SnackBar(content: Text('Tugas berhasil diberikan ke Marbot.'), backgroundColor: Colors.green),
                              );
                              _refreshAllData();
                            }
                          } catch (_) {
                            if (mounted) {
                              messenger.showSnackBar(
                                const SnackBar(content: Text('Gagal memberikan tugas.'), backgroundColor: Colors.red),
                              );
                            }
                          }
                        },
                        child: const Text('Kirim Tugas', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------
  // BUILDERS
  // -------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final user = AuthController.to.user.value;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.admin_panel_settings, color: Colors.amberAccent, size: 24),
            const SizedBox(width: 8),
            Text(user?.role == 'super_admin' ? 'Panel Super Admin' : 'Panel Admin Masjid'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Segarkan Data',
            onPressed: _refreshAllData,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: Colors.amberAccent,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(icon: Icon(Icons.campaign, size: 18), text: 'Warta'),
            Tab(icon: Icon(Icons.event, size: 18), text: 'Kegiatan'),
            Tab(icon: Icon(Icons.volunteer_activism, size: 18), text: 'Donasi'),
            Tab(icon: Icon(Icons.handshake_outlined, size: 18), text: 'Bansos'),
            Tab(icon: Icon(Icons.pets_outlined, size: 18), text: 'Qurban'),
            Tab(icon: Icon(Icons.volunteer_activism_outlined, size: 18), text: 'Zakat & Salur'),
            Tab(icon: Icon(Icons.account_balance_wallet, size: 18), text: 'Kas & Marbot'),
            Tab(icon: Icon(Icons.report_problem_outlined, size: 18), text: 'Laporan'),
            Tab(icon: Icon(Icons.people_outline, size: 18), text: 'Pengguna'),
            Tab(icon: Icon(Icons.history, size: 18), text: 'Activity Log'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildAnnouncementsTab(),
                _buildEventsTab(),
                _buildDonationsTab(),
                _buildBansosTab(),
                _buildQurbanAdminTab(),
                _buildZakatAdminTab(),
                _buildFinanceAndMarbotTab(),
                _buildFacilityReportsTab(),
                _buildUsersTab(),
                _buildActivityLogsTab(),
              ],
            ),
    );
  }

  // Tab 1: Warta
  Widget _buildAnnouncementsTab() {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_announcement',
        onPressed: _showAddAnnouncementDialog,
        icon: const Icon(Icons.add),
        label: const Text('Buat Warta'),
        backgroundColor: AppTheme.primary,
      ),
      body: RefreshIndicator(
        onRefresh: _refreshAllData,
        child: _announcements.isEmpty
            ? const Center(child: Text('Belum ada data warta.'))
            : ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: _announcements.length,
                itemBuilder: (context, idx) {
                  final item = _announcements[idx];
                  return Card(
                    child: ListTile(
                      title: Text(item['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Text(item['content'] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: item['status'] == 'published' ? Colors.green.shade50 : Colors.grey.shade100,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  item['status'] == 'published' ? 'Tayang' : 'Draf',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: item['status'] == 'published' ? Colors.green.shade800 : Colors.grey.shade600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(DateFormatter.format(item['published_at'] ?? item['created_at']), style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                            ],
                          ),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, color: AppTheme.primary),
                            onPressed: () => _showEditAnnouncementDialog(Map<String, dynamic>.from(item as Map)),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.red),
                            onPressed: () => _deleteAnnouncement(item['id']),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  void _showEditAnnouncementDialog(Map<String, dynamic> item) {
    final messenger = ScaffoldMessenger.of(context);
    final titleCtrl = TextEditingController(text: item['title']?.toString() ?? '');
    final contentCtrl = TextEditingController(text: item['content']?.toString() ?? '');
    final rawExp = item['expires_at']?.toString() ?? '';
    final expiresAtCtrl = TextEditingController(text: rawExp.length >= 10 ? rawExp.substring(0, 10) : rawExp);
    String status = item['status']?.toString() ?? 'published';
    if (!['published', 'draft', 'completed'].contains(status)) status = 'completed';
    bool isPinned = item['is_pinned'] == 1 || item['is_pinned'] == true;

    _showAnimatedDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          title: const Text('Edit Warta / Pengumuman'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Judul Warta *'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: contentCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Isi Pengumuman *'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Status Publikasi'),
                  items: const [
                    DropdownMenuItem(value: 'published', child: Text('Terbitkan (Tayang)')),
                    DropdownMenuItem(value: 'draft', child: Text('Simpan sebagai Draf')),
                    DropdownMenuItem(value: 'completed', child: Text('Selesai')),
                  ],
                  onChanged: (v) => setDlgState(() => status = v ?? 'published'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: expiresAtCtrl,
                  decoration: const InputDecoration(labelText: 'Tayang Sampai (YYYY-MM-DD, opsional)'),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Sematkan di paling atas (Pin)', style: TextStyle(fontSize: 13)),
                  value: isPinned,
                  onChanged: (v) => setDlgState(() => isPinned = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty || contentCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                try {
                  await ApiClient().dio.put('/admin/announcements/${item['id']}', data: {
                    'title': titleCtrl.text.trim(),
                    'content': contentCtrl.text.trim(),
                    'status': status,
                    'is_pinned': isPinned,
                    'expires_at': expiresAtCtrl.text.trim().isEmpty ? null : expiresAtCtrl.text.trim(),
                  });
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Warta berhasil diperbarui.'), backgroundColor: Colors.green),
                    );
                    _refreshAllData();
                  }
                } catch (_) {
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Gagal memperbarui warta.'), backgroundColor: Colors.red),
                    );
                  }
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  // Tab 2: Kegiatan
  Widget _buildEventsTab() {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_event',
        onPressed: _showAddEventDialog,
        icon: const Icon(Icons.add),
        label: const Text('Buat Kegiatan'),
        backgroundColor: AppTheme.primary,
      ),
      body: RefreshIndicator(
        onRefresh: _refreshAllData,
        child: _events.isEmpty
            ? const Center(child: Text('Belum ada jadwal kegiatan.'))
            : ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: _events.length,
                itemBuilder: (context, idx) {
                  final event = _events[idx];
                  final regCount = event['active_registrations_count'] ?? event['registrations_count'] ?? 0;
                  final capacity = event['capacity'] ?? 0;

                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(event['title'] ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primary)),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                onPressed: () => _deleteEvent(event['id']),
                              ),
                            ],
                          ),
                          Text('${DateFormatter.format(event['event_date'])} • ${event['event_time']}', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.place, size: 14, color: AppTheme.textMuted),
                              const SizedBox(width: 4),
                              Expanded(child: Text(event['location'] ?? '', style: const TextStyle(fontSize: 12))),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(6)),
                                child: Text(
                                  'Pendaftar: $regCount / $capacity Kuota',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blue.shade800),
                                ),
                              ),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  textStyle: const TextStyle(fontSize: 12),
                                ),
                                icon: const Icon(Icons.people, size: 16),
                                label: const Text('Lihat Pendaftar'),
                                onPressed: () => _showEventParticipants(event),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  // Tab 3: Donasi
  Widget _buildDonationsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Program Donasi & Infaq', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ElevatedButton.icon(
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Tambah Kampanye'),
                onPressed: () => _showAddCampaignDialog(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ..._campaigns.map((camp) {
            final st = (camp['status'] ?? 'active').toString().toLowerCase();
            final isDone = st != 'active';
            return Opacity(
              opacity: isDone ? 0.65 : 1.0,
              child: Card(
                child: ListTile(
                  title: Text(camp['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: Text(
                    'Terkumpul: ${CurrencyFormatter.format(camp['collected_amount'])} / Target: ${CurrencyFormatter.format(camp['target_amount'])}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: isDone ? Colors.grey.shade200 : Colors.green.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isDone ? 'Selesai' : 'Aktif',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isDone ? Colors.grey.shade700 : Colors.green.shade800,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 18, color: AppTheme.primary),
                        onPressed: () => _showAddCampaignDialog(Map<String, dynamic>.from(camp)),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 18),
          const Text('Daftar Transaksi Donasi Masuk & Invoice', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (_donationsList.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(16), child: Center(child: Text('Belum ada transaksi donasi masuk.'))))
          else
            ..._donationsList.map((don) {
              final dMap = Map<String, dynamic>.from(don as Map);
              final rawSt = (dMap['payment_status'] ?? 'pending').toString().toLowerCase();
              final isPaid = rawSt == 'paid' || rawSt == 'success' || rawSt == 'settlement';
              final isCancelled = rawSt == 'cancelled' || rawSt == 'failed' || rawSt == 'expired';
              final orderId = (dMap['order_id'] ?? dMap['midtrans_order_id'] ?? '').toString();
              final stColor = isPaid ? Colors.green : (isCancelled ? Colors.red : Colors.orange);
              final stText = isPaid ? 'PAID' : (isCancelled ? 'CANCELLED' : 'PENDING');
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(dMap['donor_name']?.toString() ?? 'Hamba Allah', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: stColor.withOpacity(0.12), borderRadius: BorderRadius.circular(8)),
                            child: Text(stText, style: TextStyle(color: stColor, fontWeight: FontWeight.bold, fontSize: 11)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text('${dMap['campaign_title'] ?? '-'} • $orderId', style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                      const SizedBox(height: 4),
                      Text(CurrencyFormatter.format(dMap['amount'] ?? 0), style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primary, fontSize: 14)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          OutlinedButton.icon(
                            icon: const Icon(Icons.edit, size: 14),
                            label: const Text('Edit Nominal / Status', style: TextStyle(fontSize: 11)),
                            onPressed: () => _showEditDonationTxDialog(dMap),
                          ),
                          if (orderId.isNotEmpty)
                            OutlinedButton.icon(
                              icon: const Icon(Icons.picture_as_pdf, size: 14, color: Colors.indigo),
                              label: const Text('Invoice PDF', style: TextStyle(fontSize: 11, color: Colors.indigo)),
                              onPressed: () async {
                                final uri = Uri.parse('${ApiConstants.baseUrl}/donations/$orderId/invoice');
                                await launchUrl(uri, mode: LaunchMode.externalApplication);
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  void _showSocialProgramDialog([Map<String, dynamic>? item]) {
    final messenger = ScaffoldMessenger.of(context);
    final titleCtrl = TextEditingController(text: item?['title']?.toString() ?? '');
    final descCtrl = TextEditingController(text: item?['description']?.toString() ?? '');
    final budgetCtrl = TextEditingController(text: item?['budget']?.toString() ?? '0');
    String status = item?['status']?.toString() ?? 'active';

    _showAnimatedDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) => AlertDialog(
          title: Text(item == null ? 'Tambah Program Bansos' : 'Edit Program Bansos'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Nama Program *')),
                const SizedBox(height: 8),
                TextField(controller: budgetCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Anggaran (Rp)')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: const [
                    DropdownMenuItem(value: 'active', child: Text('Aktif')),
                    DropdownMenuItem(value: 'in_progress', child: Text('Diproses')),
                    DropdownMenuItem(value: 'pending', child: Text('Menunggu')),
                    DropdownMenuItem(value: 'completed', child: Text('Selesai')),
                    DropdownMenuItem(value: 'cancelled', child: Text('Dibatalkan')),
                  ],
                  onChanged: (v) => setDlg(() => status = v ?? 'active'),
                ),
                const SizedBox(height: 8),
                TextField(controller: descCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Deskripsi *')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                try {
                  final payload = {
                    'title': titleCtrl.text.trim(),
                    'description': descCtrl.text.trim(),
                    'budget': double.tryParse(budgetCtrl.text) ?? 0,
                    'status': status,
                  };
                  if (item == null) {
                    await ApiClient().dio.post('/admin/social-programs', data: payload);
                  } else {
                    await ApiClient().dio.put('/admin/social-programs/${item['id']}', data: payload);
                  }
                  if (mounted) {
                    messenger.showSnackBar(const SnackBar(content: Text('Program bansos disimpan.'), backgroundColor: Colors.green));
                    _refreshAllData();
                  }
                } catch (_) {
                  if (mounted) messenger.showSnackBar(const SnackBar(content: Text('Gagal menyimpan program bansos.'), backgroundColor: Colors.red));
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  // Tab 4: Bansos & Pengajuan Sosial
  Widget _buildBansosTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Program Bansos Masjid', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ElevatedButton.icon(
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Tambah'),
                onPressed: () => _showSocialProgramDialog(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ..._socialPrograms.map((sp) {
            final st = (sp['status'] ?? 'active').toString().toLowerCase();
            final isMuted = st == 'completed' || st == 'cancelled';
            final Color badgeColor = st == 'active'
                ? Colors.green
                : (st == 'in_progress' ? Colors.amber.shade800 : (st == 'pending' ? Colors.blue : Colors.grey.shade700));
            return Opacity(
              opacity: isMuted ? 0.6 : 1.0,
              child: Card(
                child: ListTile(
                  title: Row(
                    children: [
                      Expanded(child: Text(sp['title'] ?? '-', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14))),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: badgeColor.withOpacity(0.12), borderRadius: BorderRadius.circular(6)),
                        child: Text(st, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: badgeColor)),
                      ),
                    ],
                  ),
                  subtitle: Text(sp['description'] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'edit') {
                        _showSocialProgramDialog(Map<String, dynamic>.from(sp));
                      } else if (v == 'delete') {
                        await ApiClient().dio.delete('/admin/social-programs/${sp['id']}');
                        _refreshAllData();
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'delete', child: Text('Hapus')),
                    ],
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 20),
          const Text('Verifikasi Permohonan Bansos Jamaah', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (_socialApplications.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(16), child: Center(child: Text('Belum ada permohonan bansos masuk.'))))
          else
            ..._socialApplications.map((app) {
              final status = (app['status'] ?? 'pending').toString().toLowerCase();
              final isMuted = status == 'rejected' || status == 'completed' || status == 'distributed';
              Color statusColor = Colors.orange;
              String statusLabel = 'Menunggu';
              if (status == 'approved') {
                statusColor = Colors.green;
                statusLabel = 'Disetujui';
              } else if (status == 'rejected') {
                statusColor = Colors.red;
                statusLabel = 'Ditolak';
              } else if (status == 'completed' || status == 'distributed') {
                statusColor = Colors.grey.shade700;
                statusLabel = 'Selesai Disalurkan';
              }

              return Opacity(
                opacity: isMuted ? 0.6 : 1.0,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(app['applicant_name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: statusColor.withOpacity(0.12), borderRadius: BorderRadius.circular(10)),
                              child: Text(statusLabel, style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 11)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text('Program: ${app['program_name'] ?? app['program']?['title'] ?? '-'}', style: const TextStyle(fontSize: 12, color: AppTheme.primary, fontWeight: FontWeight.w600)),
                        Text('No. HP: ${app['phone']} • Kebutuhan: ${CurrencyFormatter.format(app['requested_amount'])}', style: const TextStyle(fontSize: 12)),
                        Text('Alasan: ${app['reason']}', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                        if (app['notes'] != null && app['notes'].toString().isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text('Catatan: ${app['notes']}', style: const TextStyle(fontSize: 11, color: Colors.brown, fontStyle: FontStyle.italic)),
                        ],
                        if (status == 'pending') ...[
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.check_circle_outline, size: 16),
                              label: const Text('Verifikasi Pengajuan'),
                              onPressed: () => _showReviewBansosDialog(app),
                            ),
                          ),
                        ],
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

  void _showQurbanPackageDialog([Map<String, dynamic>? item]) {
    final messenger = ScaffoldMessenger.of(context);
    final nameCtrl = TextEditingController(text: item?['name']?.toString() ?? '');
    final priceCtrl = TextEditingController(text: item?['price']?.toString() ?? '2800000');
    final quotaCtrl = TextEditingController(text: item?['quota']?.toString() ?? '10');
    final descCtrl = TextEditingController(text: item?['description']?.toString() ?? '');
    String animalType = item?['animal_type']?.toString() ?? 'kambing';

    _showAnimatedDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) => AlertDialog(
          title: Text(item == null ? 'Tambah Paket Qurban' : 'Edit Paket Qurban'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Nama Paket *')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: animalType,
                  decoration: const InputDecoration(labelText: 'Jenis Hewan'),
                  items: const [
                    DropdownMenuItem(value: 'sapi', child: Text('Sapi')),
                    DropdownMenuItem(value: 'kambing', child: Text('Kambing')),
                    DropdownMenuItem(value: 'domba', child: Text('Domba')),
                  ],
                  onChanged: (v) => setDlg(() => animalType = v ?? 'kambing'),
                ),
                const SizedBox(height: 8),
                TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Harga (Rp) *')),
                const SizedBox(height: 8),
                TextField(controller: quotaCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Kuota *')),
                const SizedBox(height: 8),
                TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Deskripsi')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                try {
                  final payload = {
                    'name': nameCtrl.text.trim(),
                    'animal_type': animalType,
                    'price': double.tryParse(priceCtrl.text) ?? 0,
                    'quota': int.tryParse(quotaCtrl.text) ?? 10,
                    'max_shares': animalType == 'sapi' ? 7 : 1,
                    'description': descCtrl.text.trim(),
                  };
                  if (item == null) {
                    await ApiClient().dio.post('/admin/qurban-packages', data: payload);
                  } else {
                    await ApiClient().dio.put('/admin/qurban-packages/${item['id']}', data: payload);
                  }
                  if (mounted) {
                    messenger.showSnackBar(const SnackBar(content: Text('Paket qurban disimpan.'), backgroundColor: Colors.green));
                    _refreshAllData();
                  }
                } catch (_) {
                  if (mounted) messenger.showSnackBar(const SnackBar(content: Text('Gagal menyimpan paket qurban.'), backgroundColor: Colors.red));
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  void _showQurbanAnimalDialog() {
    final messenger = ScaffoldMessenger.of(context);
    final tagCtrl = TextEditingController();
    final weightCtrl = TextEditingController(text: '30');
    String animalType = 'kambing';

    _showAnimatedDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) => AlertDialog(
          title: const Text('Tambah Fisik Hewan Qurban'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: animalType,
                decoration: const InputDecoration(labelText: 'Jenis Hewan'),
                items: const [
                  DropdownMenuItem(value: 'sapi', child: Text('Sapi')),
                  DropdownMenuItem(value: 'kambing', child: Text('Kambing')),
                  DropdownMenuItem(value: 'domba', child: Text('Domba')),
                ],
                onChanged: (v) => setDlg(() => animalType = v ?? 'kambing'),
              ),
              const SizedBox(height: 8),
              TextField(controller: tagCtrl, decoration: const InputDecoration(labelText: 'Kode Tag * (misal: KB-01)')),
              const SizedBox(height: 8),
              TextField(controller: weightCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Berat (kg) *')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                if (tagCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                await ApiClient().dio.post('/admin/qurban-animals', data: {
                  'animal_type': animalType,
                  'tag_number': tagCtrl.text.trim(),
                  'weight_kg': double.tryParse(weightCtrl.text) ?? 30,
                  'health_status': 'Sehat',
                  'status': 'available',
                });
                if (mounted) {
                  messenger.showSnackBar(const SnackBar(content: Text('Hewan qurban ditambahkan.'), backgroundColor: Colors.green));
                  _refreshAllData();
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  // Tab 5: Qurban
  Widget _buildQurbanAdminTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Paket Qurban', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ElevatedButton.icon(
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Tambah Paket'),
                onPressed: () => _showQurbanPackageDialog(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ..._qurbanPackages.map((qp) => Card(
                child: ListTile(
                  title: Text('${qp['name'] ?? '-'} (${qp['animal_type'] ?? ''})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: Text('${CurrencyFormatter.format(qp['price'])} • Kuota: ${qp['quota'] ?? 0}', style: const TextStyle(fontSize: 12)),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'edit') {
                        _showQurbanPackageDialog(Map<String, dynamic>.from(qp));
                      } else if (v == 'delete') {
                        await ApiClient().dio.delete('/admin/qurban-packages/${qp['id']}');
                        _refreshAllData();
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'delete', child: Text('Hapus')),
                    ],
                  ),
                ),
              )),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Fisik Hewan Qurban', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ElevatedButton.icon(
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Tambah Hewan'),
                onPressed: _showQurbanAnimalDialog,
              ),
            ],
          ),
          const SizedBox(height: 8),
          ..._qurbanAnimals.map((qa) => Card(
                child: ListTile(
                  title: Text('${qa['tag_number'] ?? '-'} • ${(qa['animal_type'] ?? '').toString().toUpperCase()}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: Text('Berat: ${qa['weight_kg'] ?? 0} kg • ${qa['health_status'] ?? 'Sehat'}', style: const TextStyle(fontSize: 12)),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () async {
                      await ApiClient().dio.delete('/admin/qurban-animals/${qa['id']}');
                      _refreshAllData();
                    },
                  ),
                ),
              )),
        ],
      ),
    );
  }

  void _showAddZakatDistributionDialog() {
    final messenger = ScaffoldMessenger.of(context);
    final nameCtrl = TextEditingController();
    final amountCtrl = TextEditingController(text: '0');
    final riceCtrl = TextEditingController(text: '0');
    final notesCtrl = TextEditingController();
    String asnaf = 'fakir';
    XFile? proofPhoto;

    _showAnimatedDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) => AlertDialog(
          title: const Text('Catat Penyaluran Zakat'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Nama Mustahik *')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: asnaf,
                  decoration: const InputDecoration(labelText: 'Kategori Asnaf'),
                  items: const [
                    DropdownMenuItem(value: 'fakir', child: Text('Fakir')),
                    DropdownMenuItem(value: 'miskin', child: Text('Miskin')),
                    DropdownMenuItem(value: 'amil', child: Text('Amil')),
                    DropdownMenuItem(value: 'mualaf', child: Text('Muallaf')),
                    DropdownMenuItem(value: 'riqab', child: Text('Riqab')),
                    DropdownMenuItem(value: 'gharimin', child: Text('Gharimin')),
                    DropdownMenuItem(value: 'fisabilillah', child: Text('Fisabilillah')),
                    DropdownMenuItem(value: 'ibnu_sabil', child: Text('Ibnu Sabil')),
                  ],
                  onChanged: (v) => setDlg(() => asnaf = v ?? 'fakir'),
                ),
                const SizedBox(height: 8),
                TextField(controller: amountCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Nominal (Rp)')),
                const SizedBox(height: 8),
                TextField(controller: riceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Beras (Kg)')),
                const SizedBox(height: 8),
                TextField(controller: notesCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Catatan Penyaluran')),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                  label: Text(proofPhoto == null ? 'Pilih Foto Bukti Penyaluran' : 'Ganti Foto Bukti'),
                  onPressed: () async {
                    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 82, maxWidth: 1600);
                    if (picked != null) {
                      setDlg(() => proofPhoto = picked);
                    }
                  },
                ),
                if (proofPhoto != null) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(File(proofPhoto!.path), height: 110, width: double.infinity, fit: BoxFit.cover),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                final mapData = <String, dynamic>{
                  'mustahik_name': nameCtrl.text.trim(),
                  'asnaf_category': asnaf,
                  'amount': double.tryParse(amountCtrl.text) ?? 0,
                  'rice_kg': double.tryParse(riceCtrl.text) ?? 0,
                  'distributed_at': DateTime.now().toIso8601String().substring(0, 10),
                  'officer_name': AuthController.to.user.value?.name ?? 'Amil Masjid BGC',
                  'notes': notesCtrl.text.trim(),
                };
                if (proofPhoto != null) {
                  mapData['proof_image'] = await dio_pkg.MultipartFile.fromFile(
                    proofPhoto!.path,
                    filename: proofPhoto!.name,
                  );
                }
                final form = dio_pkg.FormData.fromMap(mapData);
                await ApiClient().dio.post('/admin/zakat-distributions', data: form);
                if (mounted) {
                  messenger.showSnackBar(const SnackBar(content: Text('Penyaluran zakat & bukti foto tercatat.'), backgroundColor: Colors.green));
                  _refreshAllData();
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _uploadZakatDistPhoto(int distId) async {
    final messenger = ScaffoldMessenger.of(context);
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 82, maxWidth: 1600);
    if (picked == null) return;
    try {
      final form = dio_pkg.FormData.fromMap({
        'proof_image': await dio_pkg.MultipartFile.fromFile(picked.path, filename: picked.name),
      });
      await ApiClient().dio.post('/admin/zakat-distributions/$distId/photo', data: form);
      if (mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('Foto bukti penyaluran zakat berhasil diunggah.'), backgroundColor: Colors.green));
        _refreshAllData();
      }
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('Gagal mengunggah foto bukti zakat.'), backgroundColor: Colors.red));
      }
    }
  }

  // Tab 6: Zakat & Penyaluran
  Widget _buildZakatAdminTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Penyaluran Zakat (Mustahik)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ElevatedButton.icon(
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Salurkan'),
                onPressed: _showAddZakatDistributionDialog,
              ),
            ],
          ),
          const SizedBox(height: 8),
          ..._zakatDistributions.map((zd) {
            final docUrl = ApiConstants.resolveStorageUrl(zd['documentation_url']?.toString());
            final did = zd['id'] is int ? zd['id'] as int : int.tryParse(zd['id'].toString()) ?? 0;
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${zd['recipient_name'] ?? zd['mustahik_name'] ?? '-'} (${(zd['asnaf_category'] ?? '-').toString().toUpperCase()})',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${CurrencyFormatter.format(zd['amount'] ?? 0)} • ${zd['distributed_at'] ?? '-'}',
                                style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Upload / Ganti Foto Bukti',
                          icon: const Icon(Icons.add_photo_alternate_outlined, color: AppTheme.primary),
                          onPressed: () => _uploadZakatDistPhoto(did),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          onPressed: () async {
                            await ApiClient().dio.delete('/admin/zakat-distributions/$did');
                            _refreshAllData();
                          },
                        ),
                      ],
                    ),
                    if ((zd['notes']?.toString() ?? '').isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(zd['notes'].toString(), style: const TextStyle(fontSize: 12)),
                    ],
                    if (docUrl.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          docUrl,
                          height: 140,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const SizedBox(
                            height: 60,
                            child: Center(child: Icon(Icons.broken_image_outlined)),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
          if (_zakatDistributions.isEmpty) const Text('Belum ada data penyaluran zakat.', style: TextStyle(color: Colors.grey, fontSize: 12)),
          const SizedBox(height: 18),
          const Text('Daftar Pembayar Zakat (Muzakki)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ..._zakatTransactions.map((zt) => Card(
                child: ListTile(
                  title: Text('${zt['payer_name'] ?? '-'} (${(zt['type'] ?? '').toString().toUpperCase()})',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: Text('${zt['order_id'] ?? '-'} • ${CurrencyFormatter.format(zt['total_amount'] ?? 0)} • ${(zt['payment_status'] ?? 'pending').toString().toUpperCase()}',
                      style: const TextStyle(fontSize: 12)),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      await ApiClient().dio.put('/admin/zakat-transactions/${zt['id']}/status?status=$v');
                      _refreshAllData();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'pending', child: Text('Set PENDING')),
                      PopupMenuItem(value: 'paid', child: Text('Set PAID')),
                      PopupMenuItem(value: 'cancelled', child: Text('Set CANCELLED')),
                      PopupMenuItem(value: 'expired', child: Text('Set EXPIRED')),
                    ],
                  ),
                ),
              )),
        ],
      ),
    );
  }

  // Tab 4: Kas & Marbot
  Widget _buildFinanceAndMarbotTab() {
    double totalIn = 0;
    double totalOut = 0;
    for (final tx in _transactions) {
      final amt = double.tryParse(tx['amount']?.toString() ?? '0') ?? 0;
      if (tx['type'] == 'income') {
        totalIn += amt;
      } else {
        totalOut += amt;
      }
    }
    final maxVal = (totalIn > totalOut ? totalIn : totalOut).clamp(1.0, double.infinity);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Grafik Kas Masjid', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const SizedBox(width: 85, child: Text('Pemasukan', style: TextStyle(fontSize: 12))),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: totalIn / maxVal,
                          minHeight: 10,
                          backgroundColor: Colors.grey.shade200,
                          color: Colors.green.shade700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(CurrencyFormatter.format(totalIn), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const SizedBox(width: 85, child: Text('Pengeluaran', style: TextStyle(fontSize: 12))),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: totalOut / maxVal,
                          minHeight: 10,
                          backgroundColor: Colors.grey.shade200,
                          color: Colors.red.shade600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(CurrencyFormatter.format(totalOut), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                          label: const Text('PDF', style: TextStyle(fontSize: 12)),
                          onPressed: () => launchUrl(
                            Uri.parse('${ApiConstants.baseUrl}/reports/export/pdf'),
                            mode: LaunchMode.externalApplication,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.table_chart_outlined, size: 16),
                          label: const Text('Excel', style: TextStyle(fontSize: 12)),
                          onPressed: () => launchUrl(
                            Uri.parse('${ApiConstants.baseUrl}/reports/export/excel'),
                            mode: LaunchMode.externalApplication,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Pencatatan Kas Masjid', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ElevatedButton.icon(
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Catat Kas'),
                onPressed: _showAddTransactionDialog,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_transactions.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(16), child: Center(child: Text('Belum ada transaksi kas.'))))
          else
            ..._transactions.take(5).map((tx) {
              final isIncome = tx['type'] == 'income';
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: isIncome ? Colors.green.shade50 : Colors.red.shade50,
                    child: Icon(isIncome ? Icons.arrow_downward : Icons.arrow_upward, color: isIncome ? Colors.green : Colors.red, size: 20),
                  ),
                  title: Text(tx['description'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  subtitle: Text(DateFormatter.format(tx['transaction_date']), style: const TextStyle(fontSize: 11)),
                  trailing: Text(
                    '${isIncome ? '+' : '-'} ${CurrencyFormatter.format(tx['amount'])}',
                    style: TextStyle(fontWeight: FontWeight.bold, color: isIncome ? Colors.green : Colors.red, fontSize: 13),
                  ),
                ),
              );
            }),

          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Tugas Marbot Masjid', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ElevatedButton.icon(
                icon: const Icon(Icons.add_task, size: 16),
                label: const Text('Beri Tugas'),
                onPressed: _showAddTaskDialog,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_tasks.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(16), child: Center(child: Text('Belum ada tugas marbot.'))))
          else
            ..._tasks.take(5).map((task) => Card(
                  child: ListTile(
                    title: Text(task['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    subtitle: Text('Status: ${task['status']} • Prioritas: ${task['priority']}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Get.toNamed(AppRoutes.marbotTasks),
                  ),
                )),
        ],
      ),
    );
  }

  Future<void> _banUser(int userId, int days) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final res = await ApiClient().dio.post('/admin/users/$userId/ban', data: {'days': days});
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(res.data['message'] ?? 'Status pengguna diperbarui.'), backgroundColor: Colors.green),
        );
        _refreshAllData();
      }
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Gagal memperbarui status pengguna.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _deleteUser(int userId, String name) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirm = await _showAnimatedDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Akun & Seluruh Data'),
        content: Text('Yakin ingin menghapus akun $name beserta seluruh data aktivitas dan riwayatnya secara permanen?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await ApiClient().dio.delete('/admin/users/$userId');
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Akun $name dihapus.'), backgroundColor: Colors.green),
        );
        _refreshAllData();
      }
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Gagal menghapus akun.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Widget _buildUsersTab() {
    final myId = AuthController.to.user.value?.id;
    return RefreshIndicator(
      onRefresh: _refreshAllData,
      child: _users.isEmpty
          ? const Center(child: Text('Belum ada data pengguna.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _users.length,
              itemBuilder: (context, idx) {
                final u = _users[idx];
                final uid = u['id'] is int ? u['id'] as int : int.tryParse(u['id'].toString()) ?? 0;
                final isSelf = uid == myId;
                final isActive = u['is_active'] == 1 || u['is_active'] == true;
                final bannedUntil = u['banned_until']?.toString();

                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    title: Text(u['name'] ?? '-', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                      '${u['email'] ?? '-'} • ${u['role'] ?? 'jamaah'}\n'
                      'Status: ${!isActive ? 'Nonaktif' : (bannedUntil != null && bannedUntil.isNotEmpty ? 'Ban s/d ${bannedUntil.substring(0, 10)}' : 'Aktif')}',
                    ),
                    isThreeLine: true,
                    trailing: isSelf
                        ? const Chip(label: Text('Anda', style: TextStyle(fontSize: 11)))
                        : PopupMenuButton<String>(
                            onSelected: (val) async {
                              if (val == 'delete') {
                                _deleteUser(uid, u['name'] ?? '');
                              } else if (val.startsWith('role:')) {
                                final newRole = val.substring(5);
                                final messenger = ScaffoldMessenger.of(context);
                                try {
                                  await ApiClient().dio.put('/admin/users/$uid/role', data: {'role': newRole});
                                  if (mounted) {
                                    messenger.showSnackBar(
                                      SnackBar(content: Text('Role diubah ke $newRole.'), backgroundColor: Colors.green),
                                    );
                                    _refreshAllData();
                                  }
                                } catch (_) {}
                              } else {
                                _banUser(uid, int.parse(val));
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'role:jamaah', child: Text('Role: Jamaah')),
                              PopupMenuItem(value: 'role:marbot', child: Text('Role: Marbot')),
                              PopupMenuItem(value: 'role:super_admin', child: Text('Role: Super Admin')),
                              PopupMenuDivider(),
                              PopupMenuItem(value: '1', child: Text('Ban 1 Hari')),
                              PopupMenuItem(value: '3', child: Text('Ban 3 Hari')),
                              PopupMenuItem(value: '7', child: Text('Ban 7 Hari')),
                              PopupMenuItem(value: '30', child: Text('Ban 30 Hari')),
                              PopupMenuItem(value: '-1', child: Text('Ban Permanen')),
                              PopupMenuItem(value: '0', child: Text('Buka Ban')),
                              PopupMenuDivider(),
                              PopupMenuItem(value: 'delete', child: Text('Hapus Akun', style: TextStyle(color: Colors.red))),
                            ],
                          ),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _showUpdateReportDialog(Map<String, dynamic> rep) async {
    final messenger = ScaffoldMessenger.of(context);
    final rid = rep['id'] is int ? rep['id'] as int : int.tryParse(rep['id'].toString()) ?? 0;
    String selectedStatus = rep['status']?.toString() ?? 'open';
    final noteCtrl = TextEditingController(text: rep['notes']?.toString() ?? '');
    XFile? afterPhoto;

    await _showAnimatedDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          title: const Text('Update Status & Pesan Laporan'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedStatus,
                  decoration: const InputDecoration(labelText: 'Status Laporan'),
                  items: const [
                    DropdownMenuItem(value: 'open', child: Text('Menunggu')),
                    DropdownMenuItem(value: 'acknowledged', child: Text('Diterima')),
                    DropdownMenuItem(value: 'in_progress', child: Text('Dikerjakan')),
                    DropdownMenuItem(value: 'resolved', child: Text('Selesai')),
                  ],
                  onChanged: (v) => setDlgState(() => selectedStatus = v ?? 'open'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Pesan Balasan ke Jamaah',
                    hintText: 'Tulis tanggapan atau progres perbaikan...',
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                  label: Text(afterPhoto == null ? 'Upload Foto After (Selesai)' : 'Ganti Foto After'),
                  onPressed: () async {
                    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 82, maxWidth: 1600);
                    if (picked != null) {
                      setDlgState(() => afterPhoto = picked);
                    }
                  },
                ),
                if (afterPhoto != null) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(File(afterPhoto!.path), height: 110, width: double.infinity, fit: BoxFit.cover),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  final res = await ApiClient().dio.put(
                    '/admin/facility-reports/$rid/status',
                    data: {
                      'status': selectedStatus,
                      'notes': noteCtrl.text.trim().isNotEmpty ? noteCtrl.text.trim() : null,
                    },
                  );
                  if (afterPhoto != null) {
                    final form = dio_pkg.FormData.fromMap({
                      'kind': 'after',
                      'file': await dio_pkg.MultipartFile.fromFile(afterPhoto!.path, filename: afterPhoto!.name),
                    });
                    await ApiClient().dio.post('/facility-reports/$rid/photo', data: form);
                  }
                  if (mounted) {
                    messenger.showSnackBar(
                      SnackBar(content: Text(res.data['message'] ?? 'Status laporan diperbarui.'), backgroundColor: Colors.green),
                    );
                    _refreshAllData();
                  }
                } catch (_) {
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Gagal memperbarui status laporan.'), backgroundColor: Colors.red),
                    );
                  }
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFacilityReportsTab() {
    String statusLabel(String st) {
      switch (st) {
        case 'acknowledged':
          return 'Diterima';
        case 'in_progress':
          return 'Dikerjakan';
        case 'resolved':
          return 'Selesai';
        default:
          return 'Menunggu';
      }
    }

    return RefreshIndicator(
      onRefresh: _refreshAllData,
      child: _facilityReports.isEmpty
          ? const Center(child: Text('Belum ada laporan fasilitas.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _facilityReports.length,
              itemBuilder: (context, idx) {
                final rep = Map<String, dynamic>.from(_facilityReports[idx] as Map);
                final st = rep['status']?.toString() ?? 'open';
                final note = rep['notes']?.toString() ?? '';
                final beforeUrl = ApiConstants.resolveStorageUrl(rep['image_path']?.toString());
                final afterUrl = ApiConstants.resolveStorageUrl(rep['after_image_path']?.toString());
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
                              child: Text(rep['title'] ?? '-', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            ),
                            TextButton.icon(
                              onPressed: () => _showUpdateReportDialog(rep),
                              icon: const Icon(Icons.edit_outlined, size: 16),
                              label: const Text('Balas / Ubah'),
                            ),
                          ],
                        ),
                        Text(
                          '${rep['location'] ?? '-'} • Pelapor: ${rep['reporter_name'] ?? '-'}',
                          style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                        ),
                        if ((rep['description']?.toString() ?? '').isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(rep['description'].toString(), style: const TextStyle(fontSize: 12)),
                        ],
                        const SizedBox(height: 6),
                        Text(
                          'Status: ${statusLabel(st)}${note.isNotEmpty ? '\nPesan ke Jamaah: $note' : ''}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                        if (beforeUrl.isNotEmpty || afterUrl.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              if (beforeUrl.isNotEmpty)
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text('FOTO BEFORE (JAMAAH)', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey)),
                                      const SizedBox(height: 4),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.network(
                                          beforeUrl,
                                          height: 105,
                                          width: double.infinity,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => const SizedBox(
                                            height: 105,
                                            child: Center(child: Icon(Icons.broken_image_outlined)),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (beforeUrl.isNotEmpty && afterUrl.isNotEmpty) const SizedBox(width: 10),
                              if (afterUrl.isNotEmpty)
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text('FOTO AFTER (SELESAI)', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.primary)),
                                      const SizedBox(height: 4),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.network(
                                          afterUrl,
                                          height: 105,
                                          width: double.infinity,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => const SizedBox(
                                            height: 105,
                                            child: Center(child: Icon(Icons.broken_image_outlined)),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ] else ...[
                          const SizedBox(height: 6),
                          const Text('Tanpa foto Before dari jamaah.', style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: Colors.grey)),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildActivityLogsTab() {
    return RefreshIndicator(
      onRefresh: _refreshAllData,
      child: _activityLogs.isEmpty
          ? const Center(child: Text('Belum ada aktivitas tercatat.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _activityLogs.length,
              itemBuilder: (context, idx) {
                final log = _activityLogs[idx];
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const Icon(Icons.history, color: AppTheme.primary),
                    title: Text(log['description'] ?? '-', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      '${log['actor_name'] ?? 'Sistem'} • ${log['action'] ?? '-'} • ${log['created_at'] ?? ''}',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
