// Halaman detail kegiatan/kajian dan tombol pendaftaran peserta.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../Aplikasi/Rute/DaftarRute.dart';
import '../../../Inti/Jaringan/KlienApi.dart';
import '../../../Inti/Konstanta/KonstantaApi.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';
import '../../../Inti/Utilitas/FormatTanggal.dart';
import '../../../Bersama/Komponen/InteraksiMikro.dart';
import '../../../Bersama/Pengendali/PengendaliAutentikasi.dart';
import '../Model/ModelKegiatan.dart';

class EventDetailScreen extends StatefulWidget {
  final EventModel? event;
  final int? eventId;

  const EventDetailScreen({super.key, this.event, this.eventId});

  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen> {
  bool _isRegistering = false;
  int? _overrideActiveCount;
  bool _isUserRegistered = false;
  EventModel? _freshEvent;

  @override
  void initState() {
    super.initState();
    _freshEvent = widget.event;
    _isUserRegistered = widget.event?.isRegistered ?? false;
    _refreshEventDetail();
  }

  Future<void> _refreshEventDetail() async {
    final id = widget.event?.id ?? widget.eventId;
    if (id == null || id <= 0) return;
    try {
      final res = await ApiClient().dio.get('/events/$id');
      if (res.data['success'] == true && res.data['data'] is Map && mounted) {
        final updated = EventModel.fromJson(Map<String, dynamic>.from(res.data['data'] as Map));
        setState(() {
          _freshEvent = updated;
          _isUserRegistered = updated.isRegistered;
          _overrideActiveCount = updated.activeRegistrationsCount;
        });
      }
    } catch (_) {}
  }

  void _handleRegister(EventModel event) async {
    final authCtrl = AuthController.to;

    if (!authCtrl.isAuthenticated) {
      final shouldLogin = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Login Diperlukan'),
          content: const Text('Anda harus masuk sebagai Jamaah terlebih dahulu untuk mendaftar kegiatan ini.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Masuk Sekarang')),
          ],
        ),
      );
      if (shouldLogin == true && mounted) {
        Get.toNamed(AppRoutes.login);
      }
      return;
    }

    setState(() => _isRegistering = true);

    try {
      final res = await ApiClient().dio.post('/events/${event.id}/register');
      if (mounted) {
        setState(() {
          _isRegistering = false;
          if (res.data['success'] == true) {
            _isUserRegistered = true;
            if (res.data['data']?['active_count'] != null) {
              _overrideActiveCount = res.data['data']['active_count'];
            }
          }
        });
        if (res.data['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Alhamdulillah! Anda berhasil mendaftar ke kegiatan ini.'),
              backgroundColor: Colors.green,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(res.data['message']), backgroundColor: Colors.orange),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isRegistering = false);
        String errMsg = 'Gagal mendaftar atau kapasitas kegiatan sudah penuh.';
        if (e is DioException && e.response?.data != null) {
          final resData = e.response!.data;
          if (resData is Map && resData['message'] != null) {
            errMsg = resData['message'].toString();
          }
        }
        if (errMsg.toLowerCase().contains('sudah terdaftar')) {
          setState(() => _isUserRegistered = true);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errMsg),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showParticipants(EventModel event) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final res = await ApiClient().dio.get('/admin/events/${event.id}/participants');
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
                  'Daftar Jamaah Terdaftar',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.primary),
                ),
                Text(event.title, style: const TextStyle(fontSize: 14, color: AppTheme.textMuted)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(8)),
                  child: Text(
                    'Total Pendaftar: ${participants.length} / ${event.capacity ?? '-'} Kuota',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.green.shade800),
                  ),
                ),
                const Divider(height: 20),
                Expanded(
                  child: participants.isEmpty
                      ? const Center(child: Text('Belum ada jamaah yang mendaftar pada kegiatan ini.'))
                      : ListView.separated(
                          controller: controller,
                          itemCount: participants.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, idx) {
                            final p = participants[idx];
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
                                  Text('No. HP: ${user['phone'] ?? '-'}', style: const TextStyle(fontSize: 12, color: AppTheme.primary)),
                                  Text('Daftar: ${DateFormatter.formatWithTime(p['registered_at'])}', style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                                ],
                              ),
                              trailing: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(color: Colors.green.shade100, borderRadius: BorderRadius.circular(8)),
                                child: const Text('Terdaftar', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.green)),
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
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal memuat data pendaftar.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final event = _freshEvent ?? widget.event;

    if (event == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Detail Kegiatan')),
        body: const Center(child: Text('Data kegiatan tidak ditemukan')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail Kegiatan'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SharedHero(
              tag: 'evt_title_${event.id}',
              child: Text(
                event.title,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              color: AppTheme.primary.withOpacity(0.04),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.calendar_month, color: AppTheme.primary, size: 20),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            DateFormatter.format(event.eventDate),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(Icons.schedule, color: AppTheme.primary, size: 20),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            'Pukul: ${event.eventTime.length >= 5 ? event.eventTime.substring(0, 5) : event.eventTime} WIB',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.place, color: AppTheme.primary, size: 20),
                        const SizedBox(width: 10),
                        Expanded(child: Text(event.location)),
                      ],
                    ),
                    if (event.organizer != null) ...[
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.group, color: AppTheme.primary, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Penyelenggara: ${event.organizer}',
                              style: const TextStyle(fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (event.capacity != null) ...[
              Builder(
                builder: (context) {
                  final activeCount = _overrideActiveCount ?? event.activeRegistrationsCount;
                  final isFull = activeCount >= event.capacity!;
                  return Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Kuota Peserta', style: TextStyle(fontWeight: FontWeight.bold)),
                          Text(
                            '$activeCount / ${event.capacity} Terdaftar',
                            style: TextStyle(
                              color: isFull ? Colors.red : AppTheme.secondary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: event.capacity! > 0 ? (activeCount / event.capacity!).clamp(0.0, 1.0) : 0,
                        color: isFull ? Colors.red : AppTheme.secondary,
                        backgroundColor: Colors.grey.shade200,
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),
            ],
            const Text(
              'Deskripsi Kegiatan',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              event.description,
              style: const TextStyle(fontSize: 15, height: 1.6, color: AppTheme.textDark),
            ),
            Builder(
              builder: (context) {
                final beforeUrl = ApiConstants.resolveStorageUrl(event.beforeImagePath);
                final afterUrl = ApiConstants.resolveStorageUrl(event.afterImagePath);
                if (beforeUrl.isEmpty && afterUrl.isEmpty) {
                  return const SizedBox.shrink();
                }
                Widget buildPhotoCard(String label, String url, Color badgeColor) {
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => showDialog(
                        context: context,
                        builder: (_) => Dialog(
                          backgroundColor: Colors.black,
                          insetPadding: const EdgeInsets.all(12),
                          child: Stack(
                            children: [
                              InteractiveViewer(
                                child: Image.network(url, fit: BoxFit.contain),
                              ),
                              Positioned(
                                top: 8,
                                right: 8,
                                child: IconButton(
                                  icon: const Icon(Icons.close, color: Colors.white),
                                  onPressed: () => Navigator.pop(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: badgeColor.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              label,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: badgeColor),
                            ),
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: AspectRatio(
                              aspectRatio: 4 / 3,
                              child: Image.network(
                                url,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  color: Colors.grey.shade200,
                                  alignment: Alignment.center,
                                  child: const Icon(Icons.broken_image_outlined, color: Colors.grey),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Dokumentasi Before & After',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if (beforeUrl.isNotEmpty) buildPhotoCard('Foto Before', beforeUrl, Colors.blueGrey),
                          if (beforeUrl.isNotEmpty && afterUrl.isNotEmpty) const SizedBox(width: 12),
                          if (afterUrl.isNotEmpty) buildPhotoCard('Foto After', afterUrl, AppTheme.primary),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 32),
            Obx(() {
              if (AuthController.to.user.value?.isAdmin != true) {
                return const SizedBox.shrink();
              }
              return Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.primary,
                        side: const BorderSide(color: AppTheme.primary, width: 1.5),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(Icons.people_alt_outlined),
                      label: const Text('Lihat Daftar Jamaah Terdaftar (Admin)', style: TextStyle(fontWeight: FontWeight.bold)),
                      onPressed: () => _showParticipants(event),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              );
            }),
            if (_isUserRegistered)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.green.shade300),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.check_circle, color: Colors.green),
                    SizedBox(width: 8),
                    Text(
                      'Alhamdulillah, Anda Telah Terdaftar',
                      style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              )
            else if (event.isRegistrationOpen && !((_overrideActiveCount != null && _overrideActiveCount! >= (event.capacity ?? 9999)) || event.isFull))
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isRegistering ? null : () => _handleRegister(event),
                  child: _isRegistering
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Daftar Sekarang (Gratis)', style: TextStyle(fontSize: 16)),
                ),
              )
            else if ((_overrideActiveCount != null && _overrideActiveCount! >= (event.capacity ?? 9999)) || event.isFull)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: const Text(
                  'Mohon maaf, kuota pendaftaran kegiatan ini sudah penuh.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                ),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'Pendaftaran belum dibuka atau sudah ditutup oleh pengurus.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.textMuted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
