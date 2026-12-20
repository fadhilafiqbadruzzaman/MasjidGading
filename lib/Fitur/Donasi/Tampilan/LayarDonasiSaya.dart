// Halaman riwayat donasi milik pengguna yang sedang login.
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
        final list = res.data['data']['data'] as List? ?? [];
        setState(() {
          _donations = list.map((e) => DonationModel.fromJson(e)).toList();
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
        body: RefreshIndicator(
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
                          final isSuccess = item.paymentStatus == 'success';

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
                                          color: isSuccess ? AppTheme.primary : Colors.orange.shade800,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: isSuccess ? Colors.green.shade50 : Colors.orange.shade50,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: isSuccess ? Colors.green.shade200 : Colors.orange.shade200,
                                          ),
                                        ),
                                        child: Text(
                                          item.statusDisplay,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: isSuccess ? Colors.green.shade800 : Colors.orange.shade800,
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
                                    if (item.midtransOrderId.isNotEmpty) ...[
                                      const SizedBox(height: 10),
                                      SizedBox(
                                        width: double.infinity,
                                        child: OutlinedButton.icon(
                                          onPressed: () async {
                                            final uri = Uri.parse('${ApiConstants.baseUrl}/donations/${item.midtransOrderId}/invoice');
                                            if (await canLaunchUrl(uri)) {
                                              await launchUrl(uri, mode: LaunchMode.externalApplication);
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
