// Halaman untuk membuat dan memantau laporan kerusakan fasilitas masjid.
import 'dart:io';
import 'package:dio/dio.dart' as dio_pkg;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../Inti/Jaringan/KlienApi.dart';
import '../../../Inti/Konstanta/KonstantaApi.dart';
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
  XFile? _beforePhoto;
  List<dynamic> _myReports = [];

  @override
  void initState() {
    super.initState();
    _loadMyReports();
  }

  Future<void> _loadMyReports() async {
    try {
      final res = await ApiClient().dio.get('/my-facility-reports');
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

  Future<void> _pickBeforePhoto(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(source: source, imageQuality: 82, maxWidth: 1600);
      if (picked != null && mounted) {
        setState(() => _beforePhoto = picked);
      }
    } catch (_) {}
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

      if (res.data['success'] == true) {
        final repId = res.data['data']?['id'];
        if (repId != null && _beforePhoto != null) {
          final formData = dio_pkg.FormData.fromMap({
            'kind': 'before',
            'file': await dio_pkg.MultipartFile.fromFile(
              _beforePhoto!.path,
              filename: _beforePhoto!.name,
            ),
          });
          await ApiClient().dio.post('/facility-reports/$repId/photo', data: formData);
        }
        if (mounted) {
          _titleController.clear();
          _locationController.clear();
          _descriptionController.clear();
          setState(() {
            _beforePhoto = null;
            _isLoading = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Laporan kerusakan berhasil dikirimkan ke Admin Masjid.'),
              backgroundColor: Colors.green,
            ),
          );
          await _loadMyReports();
        }
      } else if (mounted) {
        setState(() => _isLoading = false);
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
              const SizedBox(height: 16),
              const Text('Foto Kondisi Awal (Before):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _pickBeforePhoto(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: const Text('Pilih Galeri'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _pickBeforePhoto(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined, size: 18),
                    label: const Text('Kamera'),
                  ),
                  if (_beforePhoto != null)
                    TextButton.icon(
                      onPressed: () => setState(() => _beforePhoto = null),
                      icon: const Icon(Icons.close, size: 16, color: Colors.red),
                      label: const Text('Hapus Foto', style: TextStyle(color: Colors.red)),
                    ),
                ],
              ),
              if (_beforePhoto != null) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(
                    File(_beforePhoto!.path),
                    height: 150,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
              ],
              const SizedBox(height: 24),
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
                  'Riwayat Laporan & Pesan Pengurus',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppTheme.primary),
                ),
                const SizedBox(height: 10),
                ..._myReports.map((r) {
                  final st = r['status']?.toString() ?? 'open';
                  final note = r['notes']?.toString() ?? '';
                  final beforeUrl = ApiConstants.resolveStorageUrl(r['image_path']?.toString());
                  final afterUrl = ApiConstants.resolveStorageUrl(r['after_image_path']?.toString());
                  final isDone = st == 'resolved';
                  return Opacity(
                    opacity: isDone ? 0.85 : 1.0,
                    child: Card(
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
                                    r['title'] ?? '-',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                                ),
                                Chip(
                                  label: Text(_statusLabel(st), style: const TextStyle(fontSize: 11)),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ],
                            ),
                            Text('Lokasi: ${r['location'] ?? '-'}', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                            if ((r['description']?.toString() ?? '').isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(r['description'].toString(), style: const TextStyle(fontSize: 12)),
                            ],
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: note.isNotEmpty ? Colors.green.shade50 : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: note.isNotEmpty ? Colors.green.shade200 : Colors.grey.shade300),
                              ),
                              child: Text(
                                note.isNotEmpty
                                    ? 'Pesan Super Admin: $note'
                                    : 'Belum ada pesan balasan dari pengurus masjid.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: note.isNotEmpty ? Colors.green.shade900 : Colors.grey.shade700,
                                  fontWeight: note.isNotEmpty ? FontWeight.w600 : FontWeight.normal,
                                ),
                              ),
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
                                          const Text('FOTO BEFORE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey)),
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
                                          const Text('FOTO AFTER', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.primary)),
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
                            ],
                          ],
                        ),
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
