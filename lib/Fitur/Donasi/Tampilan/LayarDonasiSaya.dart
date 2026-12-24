// Halaman riwayat donasi milik pengguna yang sedang login.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../Aplikasi/Rute/DaftarRute.dart';
import '../../../Inti/Jaringan/KlienApi.dart';
import '../../../Inti/Konstanta/KonstantaApi.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';
import '../../../Inti/Utilitas/FormatMataUang.dart';
import '../../../Inti/Utilitas/FormatTanggal.dart';
import '../../../Bersama/Komponen/InteraksiMikro.dart';
import '../Model/ModelDonasi.dart';
import '../../Pembayaran/Tampilan/LayarPembayaranMidtrans.dart';

class MyDonationsScreen extends StatefulWidget {
  const MyDonationsScreen({super.key});

  @override
  State<MyDonationsScreen> createState() => _MyDonationsScreenState();
}

class _MyDonationsScreenState extends State<MyDonationsScreen> {
  List<DonationModel> _donations = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchMyDonations();
  }

  Future<void> _fetchMyDonations() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await ApiClient().dio.get('/donations/my-donations');
      if (res.data['success'] == true) {
        final rawData = res.data['data'];
        final list = rawData is List
            ? rawData
            : (rawData is Map && rawData['data'] is List ? rawData['data'] as List : const []);
        setState(() {
          _donations = list.map((e) => DonationModel.fromJson(Map<String, dynamic>.from(e as Map))).toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _error = 'Gagal memuat riwayat donasi.';
      });
    }
  }

  Future<void> _syncDonationStatus(String orderId) async {
    try {
      final res = await ApiClient().dio.post('/donations/$orderId/sync-status');
      final st = res.data['data']?['payment_status']?.toString().toLowerCase() ?? 'pending';
      if (mounted) {
        final isSuccess = st == 'success' || st == 'paid';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isSuccess
                  ? 'Alhamdulillah! Pembayaran donasi terverifikasi.'
                  : 'Status saat ini: ${st == 'pending' ? 'Menunggu Pembayaran' : st}',
            ),
            backgroundColor: isSuccess ? Colors.green : Colors.orange,
          ),
        );
      }
      await _fetchMyDonations();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal mengecek status pembayaran.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _continuePayment(DonationModel item) async {
    final url = item.paymentUrl?.trim() ?? '';
    if (url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tautan pembayaran tidak tersedia.'), backgroundColor: Colors.orange),
      );
      return;
    }

    // Ekstrak snap token dari URL Midtrans jika tersedia, agar bisa dibuka di WebView
    final tokenMatch = RegExp(r'/vtweb/([A-Za-z0-9\-]+)').firstMatch(url);
    if (tokenMatch != null) {
      final token = tokenMatch.group(1)!;
      await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (_) => MidtransSnapScreen(
            snapToken: token,
            orderId: item.midtransOrderId,
            title: 'Lanjutkan Pembayaran Donasi',
          ),
        ),
      );
      await _syncDonationStatus(item.midtransOrderId);
      return;
    }

    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      await launchUrl(uri);
    }
  }

  Future<void> _cancelDonation(DonationModel item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan Donasi?'),
        content: Text(
          'Transaksi ${item.midtransOrderId} sebesar ${CurrencyFormatter.format(item.amount)} akan diubah menjadi Dibatalkan.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Kembali')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Batalkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ApiClient().dio.post('/donations/${item.midtransOrderId}/cancel');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Transaksi donasi dibatalkan.'), backgroundColor: Colors.grey),
        );
      }
      await _fetchMyDonations();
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
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (Navigator.of(context).canPop()) {
          Get.back();
        } else {
          Get.offAllNamed(AppRoutes.home);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Riwayat Donasi Saya'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () {
              if (Navigator.of(context).canPop()) {
                Get.back();
              } else {
                Get.offAllNamed(AppRoutes.home);
              }
            },
          ),
          actions: [
            AnimatedRefreshButton(
              onRefresh: _fetchMyDonations,
            ),
          ],
        ),
        body: TactileRefreshIndicator(
        onRefresh: _fetchMyDonations,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Text(_error!))
                : _donations.isEmpty
                    ? const Center(
                        child: Text('Anda belum memiliki catatan donasi online.'),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: _donations.length,
                        itemBuilder: (context, index) {
                          final item = _donations[index];
                          final st = item.paymentStatus.toLowerCase();
                          final isSuccess = st == 'success' || st == 'paid';
                          final isPending = st == 'pending';
                          final Color accentColor = isSuccess
                              ? AppTheme.primary
                              : (isPending ? Colors.orange.shade800 : Colors.red.shade700);
                          final Color bgColor = isSuccess
                              ? Colors.green.shade50
                              : (isPending ? Colors.orange.shade50 : Colors.red.shade50);
                          final Color borderColor = isSuccess
                              ? Colors.green.shade200
                              : (isPending ? Colors.orange.shade200 : Colors.red.shade200);

                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        CurrencyFormatter.format(item.amount),
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                          color: accentColor,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: bgColor,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(color: borderColor),
                                        ),
                                        child: Text(
                                          item.statusDisplay,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: accentColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    item.campaignTitle ?? 'Donasi Infaq Masjid BGC',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Order ID: ${item.midtransOrderId}',
                                    style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                                  ),
                                    if (item.createdAt != null) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        'Tanggal: ${DateFormatter.formatWithTime(item.createdAt)}',
                                        style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                                      ),
                                    ],
                                    if (isPending && item.midtransOrderId.isNotEmpty) ...[
                                      const SizedBox(height: 12),
                                      Row(
                                        children: [
                                          if (item.paymentUrl != null && item.paymentUrl!.trim().isNotEmpty)
                                            Expanded(
                                              child: ElevatedButton.icon(
                                                onPressed: () => _continuePayment(item),
                                                icon: const Icon(Icons.payment, size: 15),
                                                label: const Text('Lanjut Bayar', style: TextStyle(fontSize: 12)),
                                              ),
                                            ),
                                          if (item.paymentUrl != null && item.paymentUrl!.trim().isNotEmpty)
                                            const SizedBox(width: 8),
                                          Expanded(
                                            child: OutlinedButton.icon(
                                              onPressed: () => _syncDonationStatus(item.midtransOrderId),
                                              icon: const Icon(Icons.sync, size: 15),
                                              label: const Text('Cek Status', style: TextStyle(fontSize: 12)),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      SizedBox(
                                        width: double.infinity,
                                        child: TextButton.icon(
                                          onPressed: () => _cancelDonation(item),
                                          style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
                                          icon: const Icon(Icons.cancel_outlined, size: 15),
                                          label: const Text('Batalkan Transaksi', style: TextStyle(fontSize: 12)),
                                        ),
                                      ),
                                    ],
                                    if (item.midtransOrderId.isNotEmpty && isSuccess) ...[
                                      const SizedBox(height: 10),
                                      SizedBox(
                                        width: double.infinity,
                                        child: OutlinedButton.icon(
                                          onPressed: () async {
                                            final uri = Uri.parse('${ApiConstants.baseUrl}/donations/${item.midtransOrderId}/invoice');
                                            try {
                                              final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
                                              if (!launched) {
                                                await launchUrl(uri, mode: LaunchMode.platformDefault);
                                              }
                                            } catch (_) {
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  const SnackBar(
                                                    content: Text('Gagal membuka invoice PDF. Pastikan browser tersedia.'),
                                                    backgroundColor: Colors.red,
                                                  ),
                                                );
                                              }
                                            }
                                          },
                                          icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                                          label: const Text('Download Invoice (PDF)', style: TextStyle(fontSize: 12)),
                                        ),
                                      ),
                                    ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
        ),
      ),
    );
  }
}
