// Halaman laporan transparansi keuangan kas, dana terikat (ISAK 35), dan unduh PDF/Excel resmi.
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../Inti/Konstanta/KonstantaApi.dart';
import '../../../Inti/Jaringan/KlienApi.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';
import '../../../Inti/Utilitas/FormatMataUang.dart';
import '../../../Bersama/Komponen/InteraksiMikro.dart';

class FinancialSummaryScreen extends StatefulWidget {
  const FinancialSummaryScreen({super.key});

  @override
  State<FinancialSummaryScreen> createState() => _FinancialSummaryScreenState();
}

class _FinancialSummaryScreenState extends State<FinancialSummaryScreen> {
  Map<String, dynamic> _data = {};
  bool _isLoading = true;
  String? _error;

  String _periodKey = 'all'; // all, this_month, last_month, this_year
  String _txType = 'all'; // all, income, expense

  @override
  void initState() {
    super.initState();
    _fetchFinance();
  }

  String _fmtDate(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$day';
  }

  Map<String, String> _buildQueryParams() {
    final params = <String, String>{};
    if (_txType == 'income' || _txType == 'expense') {
      params['type'] = _txType;
    }
    final now = DateTime.now();
    if (_periodKey == 'this_month') {
      params['date_from'] = _fmtDate(DateTime(now.year, now.month, 1));
      params['date_to'] = _fmtDate(DateTime(now.year, now.month + 1, 0));
    } else if (_periodKey == 'last_month') {
      params['date_from'] = _fmtDate(DateTime(now.year, now.month - 1, 1));
      params['date_to'] = _fmtDate(DateTime(now.year, now.month, 0));
    } else if (_periodKey == 'this_year') {
      params['date_from'] = _fmtDate(DateTime(now.year, 1, 1));
      params['date_to'] = _fmtDate(DateTime(now.year, 12, 31));
    }
    return params;
  }

  Future<void> _fetchFinance() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await ApiClient().dio.get(
        '/finance/live',
        queryParameters: _buildQueryParams(),
      );
      if (res.data['success'] == true && res.data['data'] is Map) {
        setState(() {
          _data = Map<String, dynamic>.from(res.data['data'] as Map);
          _isLoading = false;
        });
      } else {
        setState(() {
          _isLoading = false;
          _error = res.data['message']?.toString() ?? 'Gagal memuat data keuangan.';
        });
      }
    } catch (_) {
      setState(() {
        _isLoading = false;
        _error = 'Gagal memuat laporan keuangan. Silakan periksa koneksi.';
      });
    }
  }

  Future<void> _downloadExport(String format) async {
    final qp = _buildQueryParams();
    final uri = Uri.parse('${ApiConstants.baseUrl}/finance/export/$format')
        .replace(queryParameters: qp.isEmpty ? null : qp);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _summaryCard(String label, num value, Color color, {bool highlight = false}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: highlight ? const Color(0xFFECFDF5) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: highlight ? const Color(0xFFA7F3D0) : Colors.grey.shade200),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.textMuted, fontWeight: FontWeight.w500)),
            const SizedBox(height: 4),
            Text(
              CurrencyFormatter.format(value),
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: color),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalIn = (_data['total_income'] as num?) ?? 0;
    final totalOut = (_data['total_expense'] as num?) ?? 0;
    final ending = (_data['ending_balance'] as num?) ?? 0;
    final periodLabel = _data['period_label']?.toString() ?? 'Semua Periode';
    final transactions = (_data['transactions'] as List?) ?? [];
    final rf = (_data['restricted_funds'] as Map?) ?? {};
    final rfDon = (rf['donations'] as Map?) ?? {};
    final rfZakat = (rf['zakat'] as Map?) ?? {};
    final rfQurban = (rf['qurban'] as Map?) ?? {};

    return Scaffold(
      appBar: AppBar(
        title: const Text('Transparansi Keuangan'),
        actions: [
          IconButton(
            tooltip: 'Download PDF Resmi',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: () => _downloadExport('pdf'),
          ),
          IconButton(
            tooltip: 'Download Excel',
            icon: const Icon(Icons.table_chart_outlined),
            onPressed: () => _downloadExport('excel'),
          ),
          AnimatedRefreshButton(onRefresh: _fetchFinance),
        ],
      ),
      body: TactileRefreshIndicator(
        onRefresh: _fetchFinance,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          ElevatedButton(onPressed: _fetchFinance, child: const Text('Coba Lagi')),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final item in const [
                            {'k': 'all', 'l': 'Semua'},
                            {'k': 'this_month', 'l': 'Bulan Ini'},
                            {'k': 'last_month', 'l': 'Bulan Lalu'},
                            {'k': 'this_year', 'l': 'Tahun Ini'},
                          ])
                            ChoiceChip(
                              label: Text(item['l']!, style: const TextStyle(fontSize: 12)),
                              selected: _periodKey == item['k'],
                              onSelected: (_) {
                                setState(() => _periodKey = item['k']!);
                                _fetchFinance();
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final item in const [
                            {'k': 'all', 'l': 'Semua Jenis'},
                            {'k': 'income', 'l': 'Pemasukan'},
                            {'k': 'expense', 'l': 'Pengeluaran'},
                          ])
                            ChoiceChip(
                              label: Text(item['l']!, style: const TextStyle(fontSize: 12)),
                              selected: _txType == item['k'],
                              onSelected: (_) {
                                setState(() => _txType = item['k']!);
                                _fetchFinance();
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Periode aktif: $periodLabel',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.primary),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => _downloadExport('pdf'),
                              icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                              label: const Text('Download PDF'),
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F172A)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => _downloadExport('excel'),
                              icon: const Icon(Icons.table_chart_rounded, size: 18),
                              label: const Text('Download Excel'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          _summaryCard('Pemasukan', totalIn, const Color(0xFF059669)),
                          const SizedBox(width: 10),
                          _summaryCard('Pengeluaran', totalOut, const Color(0xFFDC2626)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _summaryCard('Saldo Akhir Kas', ending, const Color(0xFF065F46), highlight: true),
                        ],
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Dana Terikat / Amanah (Terpisah dari Kas)',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(
                          children: [
                            _rfRow(
                              'Kampanye Donasi',
                              CurrencyFormatter.format((rfDon['total_collected'] as num?) ?? 0),
                              'Tersalurkan: ${CurrencyFormatter.format((rfDon['total_distributed'] as num?) ?? 0)} • Sisa: ${CurrencyFormatter.format((rfDon['remaining_amount'] as num?) ?? 0)}',
                            ),
                            const Divider(height: 16),
                            _rfRow(
                              'Dana Zakat',
                              CurrencyFormatter.format((rfZakat['total_collected'] as num?) ?? 0),
                              'Tersalurkan: ${CurrencyFormatter.format((rfZakat['total_distributed'] as num?) ?? 0)} • Beras sisa: ${((rfZakat['rice_remaining_kg'] as num?) ?? 0).toStringAsFixed(1)} kg',
                            ),
                            const Divider(height: 16),
                            _rfRow(
                              'Dana & Daging Qurban',
                              CurrencyFormatter.format((rfQurban['total_collected'] as num?) ?? 0),
                              'Daging: ${((rfQurban['total_meat_kg'] as num?) ?? 0).toStringAsFixed(1)} kg • Tersalurkan: ${((rfQurban['total_distributed_kg'] as num?) ?? 0).toStringAsFixed(1)} kg • Sisa: ${((rfQurban['remaining_meat_kg'] as num?) ?? 0).toStringAsFixed(1)} kg',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Riwayat Mutasi Kas (${transactions.length})',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      if (transactions.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(24),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: const Text(
                            'Belum ada transaksi kas terverifikasi pada periode ini.',
                            style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
                          ),
                        )
                      else
                        ...transactions.map((t) {
                          final isIncome = (t['type'] ?? '') == 'income';
                          final amt = (t['amount'] as num?) ?? 0;
                          final cat = (t['category_name'] ?? t['category'] ?? '-').toString();
                          final date = (t['transaction_date'] ?? '').toString();
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: isIncome
                                    ? const Color(0xFFECFDF5)
                                    : const Color(0xFFFEF2F2),
                                child: Icon(
                                  isIncome ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                                  color: isIncome ? const Color(0xFF059669) : const Color(0xFFDC2626),
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                (t['description'] ?? '-').toString(),
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                              ),
                              subtitle: Text('$cat • $date', style: const TextStyle(fontSize: 11.5)),
                              trailing: Text(
                                '${isIncome ? '+' : '-'}${CurrencyFormatter.format(amt)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                  color: isIncome ? const Color(0xFF059669) : const Color(0xFFDC2626),
                                ),
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
      ),
    );
  }

  Widget _rfRow(String title, String amount, String subtitle) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              Text(subtitle, style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
            ],
          ),
        ),
        Text(
          amount,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF065F46)),
        ),
      ],
    );
  }
}
