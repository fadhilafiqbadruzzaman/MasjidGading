// Kartu "Salat berikutnya" bergaya hijau zamrud modern dengan:
// - Perhitungan waktu salat astronomis akurat wilayah Cisoka, Tangerang (-6.264, 106.424, WIB)
// - Hitung mundur real-time dengan Rolling Numbers [HH] : [MM] : [SS]
// - Ilustrasi vektor line-art Masjid (kubah, bulan sabit, menara kembar & halo geometris)
// - Tombol "Jadwal salat ->" yang membuka modal jadwal lengkap dengan animasi Spring & Exit.
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../Inti/Tema/TemaAplikasi.dart';
import 'InteraksiMikro.dart';

class PrayerScheduleDay {
  final Map<String, String> allTimes; // Imsak, Subuh, Terbit, Dzuhur, Ashar, Maghrib, Isya
  final Map<String, DateTime> fardhuDateTimes; // Subuh, Dzuhur, Ashar, Maghrib, Isya

  const PrayerScheduleDay({
    required this.allTimes,
    required this.fardhuDateTimes,
  });

  /// Hitung jadwal salat harian metode Kemenag RI (Subuh -20°, Isya -18°, ihtiyath +2 menit)
  /// untuk koordinat Masjid Bukit Gading Cisoka, Tangerang (-6.2640, 106.4240, UTC+7).
  factory PrayerScheduleDay.forDate(DateTime date) {
    const double lat = -6.2640;
    const double lng = 106.4240;
    const double tz = 7.0;

    final int dayOfYear = date.difference(DateTime(date.year, 1, 1)).inDays + 1;
    final double gamma = (2.0 * math.pi / 365.0) * (dayOfYear - 1);

    // Equation of time (menit) & deklinasi matahari (radian)
    final double eqTime = 229.18 *
        (0.000075 +
            0.001868 * math.cos(gamma) -
            0.032077 * math.sin(gamma) -
            0.014615 * math.cos(2 * gamma) -
            0.040849 * math.sin(2 * gamma));
    final double decl = 0.006918 -
        0.399912 * math.cos(gamma) +
        0.070257 * math.sin(gamma) -
        0.006758 * math.cos(2 * gamma) +
        0.000907 * math.sin(2 * gamma) -
        0.002697 * math.cos(3 * gamma) +
        0.00148 * math.sin(3 * gamma);

    final double latRad = lat * math.pi / 180.0;
    final double noonHours = 12.0 + tz - (lng / 15.0) - (eqTime / 60.0);

    double hourAngleForAltitude(double altDeg) {
      final double altRad = altDeg * math.pi / 180.0;
      final double cosH = (math.sin(altRad) - math.sin(latRad) * math.sin(decl)) /
          (math.cos(latRad) * math.cos(decl));
      return math.acos(cosH.clamp(-1.0, 1.0)) * 180.0 / math.pi / 15.0;
    }

    // Sudut Ashar Syafi'i (bayangan = 1x tinggi benda + bayangan dzuhur)
    final double asrAltRad = math.atan(1.0 / (1.0 + math.tan((latRad - decl).abs())));
    final double asrH = hourAngleForAltitude(asrAltRad * 180.0 / math.pi);

    const double ihtiyat = 2.0 / 60.0; // +2 menit Kemenag
    final double subuhH = noonHours - hourAngleForAltitude(-20.0) + ihtiyat;
    final double imsakH = subuhH - (10.0 / 60.0);
    final double terbitH = noonHours - hourAngleForAltitude(-0.833);
    final double dzuhurH = noonHours + (3.0 / 60.0);
    final double asharH = noonHours + asrH + ihtiyat;
    final double maghribH = noonHours + hourAngleForAltitude(-0.833) + ihtiyat;
    final double isyaH = noonHours + hourAngleForAltitude(-18.0) + ihtiyat;

    DateTime toDt(double hours) {
      int totalMin = (hours * 60.0).round().clamp(0, 23 * 60 + 59);
      return DateTime(date.year, date.month, date.day, totalMin ~/ 60, totalMin % 60);
    }

    String fmt(DateTime dt) =>
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

    final dtImsak = toDt(imsakH);
    final dtSubuh = toDt(subuhH);
    final dtTerbit = toDt(terbitH);
    final dtDzuhur = toDt(dzuhurH);
    final dtAshar = toDt(asharH);
    final dtMaghrib = toDt(maghribH);
    final dtIsya = toDt(isyaH);

    return PrayerScheduleDay(
      allTimes: {
        'Imsak': fmt(dtImsak),
        'Subuh': fmt(dtSubuh),
        'Terbit': fmt(dtTerbit),
        'Dzuhur': fmt(dtDzuhur),
        'Ashar': fmt(dtAshar),
        'Maghrib': fmt(dtMaghrib),
        'Isya': fmt(dtIsya),
      },
      fardhuDateTimes: {
        'Subuh': dtSubuh,
        'Dzuhur': dtDzuhur,
        'Ashar': dtAshar,
        'Maghrib': dtMaghrib,
        'Isya': dtIsya,
      },
    );
  }
}

class NextPrayerCard extends StatefulWidget {
  const NextPrayerCard({super.key});

  @override
  State<NextPrayerCard> createState() => _NextPrayerCardState();
}

class _NextPrayerCardState extends State<NextPrayerCard> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  ({String name, String timeStr, Duration remaining, PrayerScheduleDay today}) _computeNext() {
    final today = PrayerScheduleDay.forDate(_now);
    for (final entry in today.fardhuDateTimes.entries) {
      if (entry.value.isAfter(_now)) {
        final hh = entry.value.hour.toString().padLeft(2, '0');
        final mm = entry.value.minute.toString().padLeft(2, '0');
        return (
          name: entry.key,
          timeStr: '$hh:$mm WIB',
          remaining: entry.value.difference(_now),
          today: today,
        );
      }
    }
    final tomorrow = PrayerScheduleDay.forDate(_now.add(const Duration(days: 1)));
    final subuhTomorrow = tomorrow.fardhuDateTimes['Subuh']!;
    final hh = subuhTomorrow.hour.toString().padLeft(2, '0');
    final mm = subuhTomorrow.minute.toString().padLeft(2, '0');
    return (
      name: 'Subuh',
      timeStr: '$hh:$mm WIB',
      remaining: subuhTomorrow.difference(_now),
      today: today,
    );
  }

  void _openScheduleSheet(PrayerScheduleDay schedule, String nextName) {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.divider,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.softGreen,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.softGreenBorder),
                    ),
                    child: const Icon(Icons.mosque_rounded, color: AppTheme.primary, size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Jadwal Salat Hari Ini',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textDark,
                          ),
                        ),
                        Text(
                          'Masjid Bukit Gading Cisoka • Tangerang (WIB)',
                          style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, color: AppTheme.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ...schedule.allTimes.entries.toList().asMap().entries.map((entry) {
                final idx = entry.key;
                final pName = entry.value.key;
                final pTime = entry.value.value;
                final isNext = pName == nextName;
                return StaggeredSlideFade(
                  index: idx,
                  child: MorphContainer(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                    color: isNext ? AppTheme.primary : AppTheme.surfaceSubtle,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isNext ? AppTheme.primary : AppTheme.divider,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              isNext ? Icons.access_time_filled_rounded : Icons.schedule_rounded,
                              size: 18,
                              color: isNext ? Colors.white : AppTheme.primary,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              pName,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: isNext ? FontWeight.w800 : FontWeight.w600,
                                color: isNext ? Colors.white : AppTheme.textDark,
                              ),
                            ),
                            if (isNext) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: const Text(
                                  'Berikutnya',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        Text(
                          '$pTime WIB',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: isNext ? Colors.white : AppTheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }

  Widget _countdownBox(String twoDigits) {
    return Container(
      width: 40,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: Colors.white.withValues(alpha: 0.28), width: 1.1),
      ),
      child: RollingDigitText(
        text: twoDigits,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final info = _computeNext();
    final totalSecs = math.max(0, info.remaining.inSeconds);
    final hh = (totalSecs ~/ 3600).toString().padLeft(2, '0');
    final mm = ((totalSecs % 3600) ~/ 60).toString().padLeft(2, '0');
    final ss = (totalSecs % 60).toString().padLeft(2, '0');

    return BouncyPress(
      onTap: () => _openScheduleSheet(info.today, info.name),
      scaleFactor: 0.985,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 152),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF155D34), Color(0xFF114B29)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16), width: 1),
          ),
          child: Stack(
            children: [
              // Ilustrasi Masjid Line-Art di sisi kanan seperti referensi gambar
              Positioned(
                right: -6,
                top: 4,
                bottom: 0,
                width: 195,
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _MosqueLineArtPainter(),
                  ),
                ),
              ),

              // Konten utama kartu
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 15,
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Salat berikutnya',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.92),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: 8,
                      children: [
                        ExitAnimatedSwitcher(
                          child: Text(
                            info.name,
                            key: ValueKey<String>(info.name),
                            style: const TextStyle(
                              fontFamily: 'Georgia',
                              color: Colors.white,
                              fontSize: 31,
                              fontWeight: FontWeight.w700,
                              height: 1.08,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text(
                            info.timeStr,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.95),
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FractionallySizedBox(
                      widthFactor: 0.58,
                      child: Container(
                        height: 1,
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _countdownBox(hh),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 5),
                              child: Text(
                                ':',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            _countdownBox(mm),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 5),
                              child: Text(
                                ':',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            _countdownBox(ss),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              decoration: const BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(color: Colors.white, width: 1.1),
                                ),
                              ),
                              padding: const EdgeInsets.only(bottom: 1),
                              child: const Text(
                                'Jadwal salat',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 5),
                            const Icon(
                              Icons.arrow_forward_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ilustrasi line-art arsitektur Masjid (kubah bawang bergaris, bulan sabit,
/// halo geometris, menara kembar & pintu lengkung mihrab) sesuai gambar referensi.
class _MosqueLineArtPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final strokeMain = Paint()
      ..color = Colors.white.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..strokeCap = StrokeCap.round;

    final strokeFaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.11)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;

    final double cx = size.width * 0.56;
    final double baseY = size.height * 0.90;

    // 1. Halo lingkaran geometris di belakang kubah
    final Offset haloCenter = Offset(cx, size.height * 0.44);
    final double haloR = size.height * 0.42;
    canvas.drawCircle(haloCenter, haloR, strokeFaint);
    canvas.drawCircle(haloCenter, haloR * 0.84, strokeFaint);
    for (int i = 0; i < 12; i++) {
      final double ang = (i * math.pi) / 6;
      canvas.drawLine(
        haloCenter + Offset(math.cos(ang) * haloR * 0.5, math.sin(ang) * haloR * 0.5),
        haloCenter + Offset(math.cos(ang) * haloR, math.sin(ang) * haloR),
        strokeFaint,
      );
    }

    // Bintang kecil kiri-atas kubah
    void drawStar(Offset c, double r) {
      canvas.drawLine(Offset(c.dx - r, c.dy), Offset(c.dx + r, c.dy), strokeFaint);
      canvas.drawLine(Offset(c.dx, c.dy - r), Offset(c.dx, c.dy + r), strokeFaint);
    }

    drawStar(Offset(cx - 48, size.height * 0.28), 3.5);
    drawStar(Offset(cx + 46, size.height * 0.24), 3.0);

    // 2. Kubah utama (onion dome) + rusuk vertikal kubah
    final double domeBaseY = size.height * 0.48;
    final double domeTopY = size.height * 0.18;
    final double domeHalfW = 34.0;

    Path buildDomePath(double scaleX) {
      final double hw = domeHalfW * scaleX;
      return Path()
        ..moveTo(cx - hw, domeBaseY)
        ..cubicTo(
          cx - hw * 1.12,
          domeBaseY - 16,
          cx - hw * 0.35,
          domeTopY + 8,
          cx,
          domeTopY,
        )
        ..cubicTo(
          cx + hw * 0.35,
          domeTopY + 8,
          cx + hw * 1.12,
          domeBaseY - 16,
          cx + hw,
          domeBaseY,
        );
    }

    canvas.drawPath(buildDomePath(1.0), strokeMain);
    canvas.drawPath(buildDomePath(0.68), strokeFaint);
    canvas.drawPath(buildDomePath(0.35), strokeFaint);
    canvas.drawLine(Offset(cx, domeTopY), Offset(cx, domeBaseY), strokeFaint);

    // Tiang puncak & bulan sabit di atas kubah
    canvas.drawLine(Offset(cx, domeTopY), Offset(cx, domeTopY - 8), strokeMain);
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, domeTopY - 11), radius: 3.2),
      0.4,
      math.pi * 1.35,
      false,
      strokeMain,
    );

    // Leher kubah
    canvas.drawRect(
      Rect.fromLTRB(cx - domeHalfW + 3, domeBaseY, cx + domeHalfW - 3, domeBaseY + 7),
      strokeMain,
    );

    // 3. Bangunan utama masjid
    final double bodyTopY = domeBaseY + 7;
    final double bodyHalfW = 54.0;
    canvas.drawRect(
      Rect.fromLTRB(cx - bodyHalfW, bodyTopY, cx + bodyHalfW, baseY),
      strokeMain,
    );
    // Sayap tengah lebih menonjol
    canvas.drawRect(
      Rect.fromLTRB(cx - 24, bodyTopY - 3, cx + 24, baseY),
      strokeMain,
    );

    // Pintu lengkung mihrab tengah
    final Path doorPath = Path()
      ..moveTo(cx - 12, baseY)
      ..lineTo(cx - 12, bodyTopY + 24)
      ..quadraticBezierTo(cx, bodyTopY + 11, cx + 12, bodyTopY + 24)
      ..lineTo(cx + 12, baseY);
    canvas.drawPath(doorPath, strokeMain);
    canvas.drawLine(Offset(cx, bodyTopY + 14), Offset(cx, baseY), strokeFaint);

    // Jendela lengkung kiri & kanan
    for (final double wx in [cx - 42, cx - 31, cx + 31, cx + 42]) {
      final Path win = Path()
        ..moveTo(wx - 3.8, bodyTopY + 28)
        ..lineTo(wx - 3.8, bodyTopY + 17)
        ..quadraticBezierTo(wx, bodyTopY + 12, wx + 3.8, bodyTopY + 17)
        ..lineTo(wx + 3.8, bodyTopY + 28)
        ..close();
      canvas.drawPath(win, strokeMain);
    }

    // 4. Menara kembar kiri & kanan
    void drawMinaret(double mx) {
      const double mw = 6.0;
      final double mTop = size.height * 0.25;
      canvas.drawRect(Rect.fromLTRB(mx - mw, mTop + 14, mx + mw, baseY), strokeMain);
      // Balkon menara
      canvas.drawRect(Rect.fromLTRB(mx - mw - 2.5, mTop + 26, mx + mw + 2.5, mTop + 30), strokeMain);
      // Kubah kecil menara
      final Path md = Path()
        ..moveTo(mx - mw, mTop + 14)
        ..quadraticBezierTo(mx, mTop, mx + mw, mTop + 14);
      canvas.drawPath(md, strokeMain);
      canvas.drawLine(Offset(mx, mTop + 2), Offset(mx, mTop - 5), strokeMain);
    }

    drawMinaret(cx - bodyHalfW - 9);
    drawMinaret(cx + bodyHalfW + 9);

    // 5. Garis dasar halaman masjid
    canvas.drawLine(Offset(8, baseY), Offset(size.width - 4, baseY), strokeMain);
    canvas.drawLine(Offset(20, baseY + 4), Offset(size.width - 12, baseY + 4), strokeFaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
