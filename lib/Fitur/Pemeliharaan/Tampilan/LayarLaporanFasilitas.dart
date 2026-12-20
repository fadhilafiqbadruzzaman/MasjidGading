// Halaman untuk membuat dan memantau laporan kerusakan fasilitas masjid.
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../Inti/Jaringan/KlienApi.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';

class FacilityReportScreen extends StatefulWidget {
  const FacilityReportScreen({super.key});

  @override
  State<FacilityReportScreen> createState() => _FacilityReportScreenState();
}

class _FacilityReportScreenState extends State<FacilityReportScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _locationController = TextEditingController();
  String _condition = 'needs_repair';
  bool _isLoading = false;
  List<dynamic> _myReports = [];

  @override
  void initState() {
    super.initState();
    _loadMyReports();
  }

  Future<void> _loadMyReports() async {
    try {
      final res = await ApiClient().dio.get('/marbot/facility-reports');
      if (mounted && res.data['success'] == true) {
        setState(() {
          _myReports = res.data['data'] as List? ?? [];
        });
      }
    } catch (_) {}
  }

  String _statusLabel(String st) {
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

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  void _submitReport() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final res = await ApiClient().dio.post('/marbot/facility-reports', data: {
        'title': _titleController.text.trim(),
        'description': _descriptionController.text.trim(),
        'location': _locationController.text.trim(),
        'condition': _condition,
      });

      if (mounted) {
        setState(() => _isLoading = false);
        if (res.data['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Laporan kerusakan berhasil dikirimkan ke Admin Masjid.'),
              backgroundColor: Colors.green,
            ),
          );
          Get.back();
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal mengirim laporan.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lapor Kerusakan Fasilitas'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Formulir Pelaporan Kondisi Fasilitas',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.primary),
              ),
              const SizedBox(height: 6),
              const Text(
                'Laporan ini akan langsung ditinjau oleh Admin Masjid untuk pengadaan perbaikan atau pembelian suku cadang.',
                style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Nama Fasilitas / Kerusakan',
                  hintText: 'Misal: Kran Tempat Wudhu Ikhwan Patah',
                ),
                validator: (v) => v == null || v.trim().isEmpty ? 'Wajib diisi' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _locationController,
                decoration: const InputDecoration(
                  labelText: 'Lokasi Spesifik',
                  hintText: 'Misal: Tempat Wudhu Pria Samping Kiri',
                ),
                validator: (v) => v == null || v.trim().isEmpty ? 'Lokasi wajib diisi' : null,
              ),
              const SizedBox(height: 16),
              const Text('Tingkat Kerusakan:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              DropdownButtonFormField<String>(
                value: _condition,
                items: const [
                  DropdownMenuItem(value: 'needs_repair', child: Text('Perlu Perbaikan / Servis')),
                  DropdownMenuItem(value: 'damaged', child: Text('Rusak Berat / Harus Diganti')),
                  DropdownMenuItem(value: 'fair', child: Text('Cukup Baik (Perlu Dipantau)')),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _condition = val);
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _descriptionController,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Deskripsi Detail Kerusakan & Kebutuhan',
                  hintText: 'Jelaskan kondisi fisik kerusakan, apakah air bocor, dan estimasi komponen yang dibutuhkan...',
                ),
                validator: (v) => v == null || v.trim().isEmpty ? 'Deskripsi wajib diisi' : null,
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _submitReport,
                  child: _isLoading
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Kirim Laporan ke Pengurus', style: TextStyle(fontSize: 16)),
                ),
              ),
              if (_myReports.isNotEmpty) ...[
                const SizedBox(height: 28),
                const Text(
                  'Riwayat Laporan Saya',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppTheme.primary),
                ),
                const SizedBox(height: 10),
                ..._myReports.map((r) {
                  final st = r['status']?.toString() ?? 'open';
                  final note = r['notes']?.toString() ?? '';
                  final isDone = st == 'resolved';
                  return Opacity(
                    opacity: isDone ? 0.6 : 1.0,
                    child: Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        title: Text(r['title'] ?? '-', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        subtitle: Text(
                          'Status: ${_statusLabel(st)}${note.isNotEmpty ? '\nPesan Super Admin: $note' : ''}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: isDone
                            ? const Chip(label: Text('Selesai', style: TextStyle(fontSize: 10)))
                            : null,
                        isThreeLine: note.isNotEmpty,
                      ),
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
