// Layanan simpan dan baca token JWT, data user, serta cache lokal di perangkat.
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Service untuk mengelola penyimpanan offline di memori/storage HP pengguna
/// Memastikan seluruh data warta, kegiatan, donasi, zakat, qurban, dan jejak amanah langsung tampil
/// saat aplikasi dibuka dan dapat digunakan secara offline tanpa blank/gagal render.
class LocalStorageService {
  static LocalStorageService? _instance;
  static SharedPreferences? _prefs;

  LocalStorageService._();

  static Future<LocalStorageService> getInstance() async {
    if (_instance == null) {
      _instance = LocalStorageService._();
      _prefs = await SharedPreferences.getInstance();
      if (_prefs!.getBool('offline_dummy_cleared_v2') != true) {
        for (final k in [
          keyAnnouncements,
          keyEvents,
          keyCampaigns,
          keyZakatPeriod,
          keyQurbanPackages,
          keyQurbanAnimals,
          keyQurbanDistributions,
          keyTransparencyPrograms,
        ]) {
          await _prefs!.remove(k);
        }
        await _prefs!.setBool('offline_dummy_cleared_v2', true);
      }
    }
    return _instance!;
  }

  static const String keyAnnouncements = 'offline_announcements_cache';
  static const String keyEvents = 'offline_events_cache';
  static const String keyCampaigns = 'offline_campaigns_cache';
  static const String keyZakatPeriod = 'offline_zakat_period_cache';
  static const String keyQurbanPackages = 'offline_qurban_packages_cache';
  static const String keyQurbanAnimals = 'offline_qurban_animals_cache';
  static const String keyQurbanDistributions = 'offline_qurban_distributions_cache';
  static const String keyTransparencyPrograms = 'offline_transparency_programs_cache';
  static const String keyBookmarks = 'offline_bookmarks';
  static const String keyLastSync = 'offline_last_sync_timestamp';
  static const String keyUserProfile = 'offline_user_profile_cache';

  /// Menyimpan data JSON ke penyimpanan lokal HP
  Future<bool> saveData(String key, dynamic data) async {
    if (_prefs == null) _prefs = await SharedPreferences.getInstance();
    final jsonString = jsonEncode(data);
    return await _prefs!.setString(key, jsonString);
  }

  /// Membaca data JSON dari penyimpanan lokal HP
  dynamic getData(String key) {
    if (_prefs == null) return null;
    final jsonString = _prefs!.getString(key);
    if (jsonString == null || jsonString.isEmpty) return null;
    try {
      return jsonDecode(jsonString);
    } catch (_) {
      return null;
    }
  }

  /// Membaca list dari penyimpanan lokal HP
  List<dynamic> getList(String key) {
    final data = getData(key);
    if (data is List) return data;
    return [];
  }

  /// Simpan timestamp sinkronisasi terakhir
  Future<void> updateLastSync() async {
    if (_prefs == null) _prefs = await SharedPreferences.getInstance();
    await _prefs!.setString(keyLastSync, DateTime.now().toIso8601String());
  }

  String? getLastSync() {
    return _prefs?.getString(keyLastSync);
  }

  /// Bookmark offline untuk warta/kegiatan
  List<int> getBookmarks() {
    final list = _prefs?.getStringList(keyBookmarks) ?? [];
    return list.map((e) => int.tryParse(e) ?? 0).where((id) => id > 0).toList();
  }

  Future<bool> toggleBookmark(int id) async {
    if (_prefs == null) _prefs = await SharedPreferences.getInstance();
    final bookmarks = _prefs!.getStringList(keyBookmarks) ?? [];
    final idStr = id.toString();
    if (bookmarks.contains(idStr)) {
      bookmarks.remove(idStr);
    } else {
      bookmarks.add(idStr);
    }
    return await _prefs!.setStringList(keyBookmarks, bookmarks);
  }

  bool isBookmarked(int id) {
    final bookmarks = _prefs?.getStringList(keyBookmarks) ?? [];
    return bookmarks.contains(id.toString());
  }

  /// Mengisi data awal ke penyimpanan HP jika baru pertama kali diinstall
  Future<void> _seedDefaultDataIfEmpty() async {
    if (_prefs == null) return;

    if (!_prefs!.containsKey(keyAnnouncements)) {
      final initialAnnouncements = [
        {
          "id": 1,
          "title": "Jadwal Kajian Rutin & Tarhib Ramadhan 1447 H",
          "content": "Assalamu'alaikum Warahmatullahi Wabarakatuh. DKM Masjid Bukit Gading Cisoka mengundang seluruh jamaah untuk menghadiri rangkaian kajian fiqih dan tarhib menyambut bulan suci Ramadhan bersama asatidz terkemuka.",
          "category": "kajian",
          "author": "DKM Masjid BGC",
          "created_at": DateTime.now().subtract(const Duration(hours: 4)).toIso8601String(),
        },
        {
          "id": 2,
          "title": "Laporan Penyaluran Santunan Dhuafa & Anak Yatim",
          "content": "Alhamdulillah dana santunan sebesar Rp 18.500.000 telah disalurkan kepada 45 mustahik di lingkungan RW 04 dan RW 05 Cisoka. Jazakumullah khairan kepada para muhsinin.",
          "category": "sosial",
          "author": "Bidang Sosial & Dakwah",
          "created_at": DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
        },
        {
          "id": 3,
          "title": "Gotong Royong Kebersihan & Pengecekan AC Masjid",
          "content": "Aksi bersih-bersih karpet utama dan filter AC dilaksanakan hari Ahad pagi bersama pengurus dan relawan marbot.",
          "category": "umum",
          "author": "Ketua Marbot BGC",
          "created_at": DateTime.now().subtract(const Duration(days: 3)).toIso8601String(),
        }
      ];
      await saveData(keyAnnouncements, initialAnnouncements);
    }

    if (!_prefs!.containsKey(keyEvents)) {
      final initialEvents = [
        {
          "id": 1,
          "title": "Kajian Akbar: Meneladani Akhlak Rasulullah",
          "description": "Kajian akbar bersama Ustadz Prof. Dr. Salim A. Fillah di Ruang Utama Masjid BGC. Disediakan snack dan doorprize buku islami.",
          "event_date": DateTime.now().add(const Duration(days: 2)).toIso8601String(),
          "event_time": "09:00:00",
          "location": "Ruang Sholat Utama Masjid BGC Cisoka",
          "organizer": "DKM Masjid Bukit Gading Cisoka",
          "capacity": 150,
          "registered_count": 2,
          "is_full": false,
          "is_registered": false,
        },
        {
          "id": 2,
          "title": "Tahsin Al-Qur'an & Tajwid Praktis Dewasa",
          "description": "Bimbingan makhraj dan tajwid bersama Ustadz Abdurrahman Al-Hafidz setiap Selasa malam ba'da Isya.",
          "event_date": DateTime.now().add(const Duration(days: 5)).toIso8601String(),
          "event_time": "19:45:00",
          "location": "Selasar Masjid BGC",
          "organizer": "Lembaga Tahsin BGC",
          "capacity": 40,
          "registered_count": 12,
          "is_full": false,
          "is_registered": false,
        },
        {
          "id": 3,
          "title": "Subuh Berjamaah & Sarapan Berkah",
          "description": "Kultum subuh fiqih ibadah dilanjutkan sarapan bubur ayam bersama seluruh jamaah dan musafir.",
          "event_date": DateTime.now().add(const Duration(days: 7)).toIso8601String(),
          "event_time": "04:30:00",
          "location": "Masjid BGC Cisoka",
          "organizer": "Pemuda Masjid BGC",
          "capacity": 200,
          "registered_count": 48,
          "is_full": false,
          "is_registered": false,
        }
      ];
      await saveData(keyEvents, initialEvents);
    }

    if (!_prefs!.containsKey(keyCampaigns)) {
      final initialCampaigns = [
        {
          "id": 1,
          "title": "Infaq Operasional & Listrik Masjid BGC",
          "description": "Dukungan operasional bulanan, kebersihan, perawatan AC, dan kenyamanan ibadah para jamaah.",
          "target_amount": 25000000,
          "collected_amount": 14850000,
          "status": "active",
          "end_date": DateTime.now().add(const Duration(days: 60)).toIso8601String(),
        },
        {
          "id": 2,
          "title": "Renovasi Area Wudhu & Sanitasi Ramah Lansia",
          "description": "Penggantian kran hemat air, pegangan tangan ramah lansia/disabilitas, dan perbaikan drainase.",
          "target_amount": 15000000,
          "collected_amount": 11200000,
          "status": "active",
          "end_date": DateTime.now().add(const Duration(days: 30)).toIso8601String(),
        },
        {
          "id": 3,
          "title": "Santunan Paket Sembako Yatim & Dhuafa",
          "description": "Pembagian 100 paket beras, minyak, gula, dan telur untuk keluarga prasejahtera sekitar Cisoka.",
          "target_amount": 20000000,
          "collected_amount": 9500000,
          "status": "active",
          "end_date": DateTime.now().add(const Duration(days: 45)).toIso8601String(),
        }
      ];
      await saveData(keyCampaigns, initialCampaigns);
    }

    if (!_prefs!.containsKey(keyZakatPeriod)) {
      final initialZakat = {
        "period": {
          "id": 1,
          "name": "Zakat Fitrah 1447 H / 2026 M",
          "hijri_year": "1447 H",
          "fitrah_rice_kg": 2.5,
          "fitrah_money_rate": 45000,
          "is_active": true,
        },
        "stats": {
          "total_fitrah_rice": 125.0,
          "total_fitrah_money": 8550000,
          "total_maal_money": 24800000,
        }
      };
      await saveData(keyZakatPeriod, initialZakat);
    }

    if (!_prefs!.containsKey(keyQurbanPackages)) {
      final initialQurban = [
        {
          "id": 1,
          "name": "Sapi Patungan (1/7 Bagian)",
          "animal_type": "sapi",
          "price": 3100000,
          "quota_shares": 14,
          "shares_taken": 6,
          "shares_remaining": 8,
          "is_available": true,
          "description": "Sapi jenis Limousin / Simmental berbobot 320-360 kg, bersertifikat sehat dari dinas peternakan.",
        },
        {
          "id": 2,
          "name": "Kambing Standar (1 Ekor)",
          "animal_type": "kambing",
          "price": 2800000,
          "quota_shares": 25,
          "shares_taken": 10,
          "shares_remaining": 15,
          "is_available": true,
          "description": "Kambing jantan bertanduk, usia di atas 1 tahun, bobot 25-28 kg.",
        },
        {
          "id": 3,
          "name": "Domba Premium (1 Ekor)",
          "animal_type": "domba",
          "price": 3500000,
          "quota_shares": 20,
          "shares_taken": 8,
          "shares_remaining": 12,
          "is_available": true,
          "description": "Domba Garut/Priangan gemuk, bulu bersih, bobot 32-37 kg.",
        }
      ];
      await saveData(keyQurbanPackages, initialQurban);
    }

    // Default data fisik hewan qurban agar tidak kosong saat offline
    if (!_prefs!.containsKey(keyQurbanAnimals)) {
      final initialAnimals = [
        {
          "id": 1,
          "identification_number": "SP-01",
          "animal_type": "sapi",
          "weight_kg": 350.0,
          "health_status": "healthy",
          "status": "ready",
          "notes": "Sapi Limousin jantan, gigi sudah poel, sertifikat sehat Dinas Pertanian & Peternakan.",
        },
        {
          "id": 2,
          "identification_number": "KB-04",
          "animal_type": "kambing",
          "weight_kg": 28.5,
          "health_status": "healthy",
          "status": "ready",
          "notes": "Kambing Jawa Randu bertanduk, sehat, aktif, lincah, bebas cacat fisik.",
        },
        {
          "id": 3,
          "identification_number": "DG-02",
          "animal_type": "domba",
          "weight_kg": 34.0,
          "health_status": "healthy",
          "status": "ready",
          "notes": "Domba Priangan gemuk, bulu bersih terawat, memenuhi ketentuan syariat.",
        }
      ];
      await saveData(keyQurbanAnimals, initialAnimals);
    }

    // Default data distribusi daging qurban agar tidak kosong saat offline
    if (!_prefs!.containsKey(keyQurbanDistributions)) {
      final initialDistributions = [
        {
          "id": 1,
          "recipient_name": "Mustahik Lingkungan RT 01 / RW 04",
          "recipient_address": "Perumahan Bukit Gading Cisoka RT 01",
          "weight_kg": 45.0,
          "package_count": 30,
          "distribution_date": DateTime.now().subtract(const Duration(days: 120)).toIso8601String(),
          "officer_name": "Ust. Hendra (Panitia Qurban BGC)",
        },
        {
          "id": 2,
          "recipient_name": "Mustahik Lingkungan RT 02 / RW 04",
          "recipient_address": "Perumahan Bukit Gading Cisoka RT 02",
          "weight_kg": 60.0,
          "package_count": 40,
          "distribution_date": DateTime.now().subtract(const Duration(days: 120)).toIso8601String(),
          "officer_name": "Bpk. Bambang (Panitia Qurban BGC)",
        }
      ];
      await saveData(keyQurbanDistributions, initialDistributions);
    }

    // Default data alokasi Jejak Amanah (Transparansi)
    if (!_prefs!.containsKey(keyTransparencyPrograms)) {
      final initialTransparency = [
        {
          "id": 1,
          "title": "Renovasi Kubah & Plafon Ruang Sholat Utama",
          "description": "Perbaikan kebocoran kubah tengah dan penggantian plafon gypsum serta lampu gantung LED hemat energi.",
          "total_allocated": 15000000.0,
          "total_realized": 14250000.0,
          "remaining_balance": 750000.0,
          "campaign_title": "Infaq Operasional & Renovasi",
          "status": "completed",
          "published_at": DateTime.now().subtract(const Duration(days: 10)).toIso8601String(),
          "realizations_count": 2,
        },
        {
          "id": 2,
          "title": "Penyediaan Sound System & Mic Wireless Sholat",
          "description": "Penggantian mixer audio dan 4 unit wireless microphone imam & muadzin untuk kejernihan suara saat sholat berjamaah.",
          "total_allocated": 8500000.0,
          "total_realized": 8100000.0,
          "remaining_balance": 400000.0,
          "campaign_title": "Sedekah Perlengkapan Ibadah",
          "status": "completed",
          "published_at": DateTime.now().subtract(const Duration(days: 20)).toIso8601String(),
          "realizations_count": 1,
        },
        {
          "id": 3,
          "title": "Santunan Paket Pangan Bulanan 45 Anak Yatim",
          "description": "Distribusi beras premium 5kg, telur 1kg, minyak goreng 2L, dan uang santunan pendidikan untuk 45 anak yatim di Cisoka.",
          "total_allocated": 12000000.0,
          "total_realized": 12000000.0,
          "remaining_balance": 0.0,
          "campaign_title": "Program Santunan Anak Yatim",
          "status": "completed",
          "published_at": DateTime.now().subtract(const Duration(days: 5)).toIso8601String(),
          "realizations_count": 1,
        }
      ];
      await saveData(keyTransparencyPrograms, initialTransparency);
    }
  }
}
