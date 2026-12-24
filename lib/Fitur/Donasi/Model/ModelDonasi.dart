// Model data riwayat transaksi donasi pengguna.
num? _parseNum(dynamic val) {
  if (val == null) return null;
  if (val is num) return val;
  if (val is String) return num.tryParse(val);
  return null;
}

class DonationModel {
  final int id;
  final int campaignId;
  final num amount;
  final String paymentStatus;
  final String midtransOrderId;
  final String? paymentUrl;
  final String? campaignTitle;
  final String? createdAt;

  DonationModel({
    required this.id,
    required this.campaignId,
    required this.amount,
    required this.paymentStatus,
    required this.midtransOrderId,
    this.paymentUrl,
    this.campaignTitle,
    this.createdAt,
  });

  String get statusDisplay {
    switch (paymentStatus.toLowerCase()) {
      case 'success':
      case 'paid':
        return 'Berhasil';
      case 'pending':
        return 'Menunggu Pembayaran';
      case 'cancelled':
      case 'cancel':
        return 'Dibatalkan';
      case 'failed':
      case 'expire':
      case 'expired':
      case 'deny':
        return 'Gagal / Kedaluwarsa';
      default:
        return paymentStatus;
    }
  }

  factory DonationModel.fromJson(Map<String, dynamic> json) {
    final campaignTitle = (json['campaign_title'] as String?) ?? (json['campaign']?['title'] as String?);
    return DonationModel(
      id: json['id'] is int ? json['id'] as int : int.tryParse(json['id'].toString()) ?? 0,
      campaignId: json['campaign_id'] is int ? json['campaign_id'] as int : int.tryParse(json['campaign_id']?.toString() ?? '0') ?? 0,
      amount: _parseNum(json['amount']) ?? 0,
      paymentStatus: json['payment_status'] as String? ?? 'pending',
      midtransOrderId: json['midtrans_order_id'] as String? ?? '',
      paymentUrl: json['payment_url'] as String?,
      campaignTitle: (campaignTitle != null && campaignTitle.trim().isNotEmpty) ? campaignTitle.trim() : null,
      createdAt: json['created_at'] as String?,
    );
  }
}
