// Halaman laporan ringkasan keuangan dan arus kas masjid.
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../Inti/Konstanta/KonstantaApi.dart';
import '../../../Inti/Jaringan/KlienApi.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';
import '../../../Inti/Utilitas/FormatMataUang.dart';
import '../../../Inti/Utilitas/FormatTanggal.dart';
import '../Model/ModelRingkasanKeuangan.dart';

class FinancialSummaryScreen extends StatefulWidget {
  const FinancialSummaryScreen({super.key});

  @override
  State<FinancialSummaryScreen> createState() => _FinancialSummaryScreenState();
}

class _FinancialSummaryScreenState extends State<FinancialSummaryScreen> {
  List<FinancialSummaryModel> _summaries = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchSummaries();
  }

  Future<void> _fetchSummaries() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await ApiClient().dio.get('/finance/summary');
      if (res.data['success'] == true) {
        final list = res.data['data'] as List? ?? [];
        setState(() {
          _summaries = list.map((e) => FinancialSummaryModel.fromJson(e)).toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _error = 'Gagal memuat ringkasan keuangan. Silakan periksa koneksi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Transparansi Keuangan'),
        actions: [
          IconButton(
            tooltip: 'Download PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: () => launchUrl(
              Uri.parse('${ApiConstants.baseUrl}/reports/export/pdf'),
              mode: LaunchMode.externalApplication,
            ),
          ),
          IconButton(
            tooltip: 'Download Excel',
            icon: const Icon(Icons.table_chart_outlined),
            onPressed: () => launchUrl(
              Uri.parse('${ApiConstants.baseUrl}/reports/export/excel'),
              mode: LaunchMode.externalApplication,
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _fetchSummaries,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(_error!),
                        const SizedBox(height: 12),
                        ElevatedButton(onPressed: _fetchSummaries, child: const Text('Coba Lagi')),
                      ],
                    ),
                  )
                : _summaries.isEmpty
                    ? const Center(child: Text('Belum ada ringkasan keuangan yang dipublikasikan.'))
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        itemCount: _summaries.length,
                        itemBuilder: (context, index) {
                          final item = _summaries[index];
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
                                        'Periode: ${item.periodLabel}',
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.primary,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: Colors.green.withOpacity(0.1),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: const Text(
                                          'Terverifikasi',
                                          style: TextStyle(color: Colors.green, fontSize: 11, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${DateFormatter.format(item.periodStart)} s/d ${DateFormatter.format(item.periodEnd)}',
                                    style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                                  ),
                                  const Divider(height: 24),
                                  _buildRow('Saldo Awal', CurrencyFormatter.format(item.openingBalance), Colors.black87),
                                  const SizedBox(height: 6),
                                  _buildRow('Total Pemasukan (+)', CurrencyFormatter.format(item.totalIncome), Colors.green),
                                  const SizedBox(height: 6),
                                  _buildRow('Total Pengeluaran (-)', CurrencyFormatter.format(item.totalExpense), Colors.red),
                                  const Divider(height: 20),
                                  _buildRow('Saldo Akhir Kas', CurrencyFormatter.format(item.closingBalance), AppTheme.primary, isBold: true),
                                  const SizedBox(height: 14),
                                  _buildKasBarChart(item.totalIncome, item.totalExpense, item.closingBalance),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
      ),
    );
  }

  Widget _buildRow(String label, String value, Color color, {bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontWeight: isBold ? FontWeight.bold : FontWeight.normal, fontSize: isBold ? 15 : 13)),
        Text(
          value,
          style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: isBold ? 16 : 14),
        ),
      ],
    );
  }

  Widget _buildKasBarChart(num income, num expense, num balance) {
    final maxVal = [income.abs(), expense.abs(), balance.abs(), 1].reduce((a, b) => a > b ? a : b).toDouble();
    final bars = [
      ('Masuk', income.toDouble(), Colors.green),
      ('Keluar', expense.toDouble(), Colors.red),
      ('Saldo Akhir', balance.toDouble(), Colors.amber.shade700),
    ];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Grafik Ringkasan Kas', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textMuted)),
          const SizedBox(height: 10),
          SizedBox(
            height: 90,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: bars.map((b) {
                final ratio = (b.$2.clamp(0, maxVal) / maxVal).toDouble();
                return Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: FractionallySizedBox(
                            heightFactor: ratio < 0.08 ? 0.08 : ratio,
                            widthFactor: 0.55,
                            child: Container(
                              decoration: BoxDecoration(
                                color: b.$3,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(b.$1, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600)),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
