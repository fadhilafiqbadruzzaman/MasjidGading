// Model data kampanye/program donasi masjid, progres target, penyaluran, dan dokumentasi before/after.
class DonationCampaignModel {
  final int id;
  final String title;
  final String description;
  final num? targetAmount;
  final num collectedAmount;
  final num disbursedAmount;
  final num remainingAmount;
  final String startDate;
  final String? endDate;
  final String status;
  final bool isCompleted;
  final String? beforeImagePath;
  final String? afterImagePath;
  final double progressPercentage;

  DonationCampaignModel({
    required this.id,
    required this.title,
    required this.description,
    this.targetAmount,
    required this.collectedAmount,
    this.disbursedAmount = 0,
    this.remainingAmount = 0,
    required this.startDate,
    this.endDate,
    required this.status,
    this.isCompleted = false,
    this.beforeImagePath,
    this.afterImagePath,
    required this.progressPercentage,
  });

  static num? _parseNum(dynamic val) {
    if (val == null) return null;
    if (val is num) return val;
    if (val is String) return num.tryParse(val);
    return null;
  }

  factory DonationCampaignModel.fromJson(Map<String, dynamic> json) {
    final collected = _parseNum(json['collected_amount']) ?? 0;
    final disbursed = _parseNum(json['disbursed_amount']) ?? 0;
    final remaining = _parseNum(json['remaining_amount']) ?? (collected - disbursed).clamp(0, double.infinity);
    final target = _parseNum(json['target_amount']);
    double progress = 0;
    if (target != null && target > 0) {
      progress = ((collected / target) * 100).clamp(0, 100).toDouble();
    }

    final rawProgress = _parseNum(json['progress_percentage']);
    final statusStr = json['status'] as String? ?? 'active';
    final done = json['is_completed'] == true || json['is_completed'] == 1 || statusStr.toLowerCase() != 'active';

    return DonationCampaignModel(
      id: json['id'] is int ? json['id'] as int : int.tryParse(json['id'].toString()) ?? 0,
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      targetAmount: target,
      collectedAmount: collected,
      disbursedAmount: disbursed,
      remainingAmount: remaining,
      startDate: json['start_date'] as String? ?? '',
      endDate: json['end_date'] as String?,
      status: statusStr,
      isCompleted: done,
      beforeImagePath: json['before_image_path']?.toString(),
      afterImagePath: json['after_image_path']?.toString(),
      progressPercentage: rawProgress?.toDouble() ?? progress,
    );
  }
}
