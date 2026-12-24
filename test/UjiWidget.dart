// Pengujian unit dan widget untuk model, utilitas, tampilan, dan error API.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:masjidgading/Inti/Jaringan/EksepsiApi.dart';
import 'package:masjidgading/Inti/Tema/TemaAplikasi.dart';
import 'package:masjidgading/Inti/Utilitas/FormatMataUang.dart';
import 'package:masjidgading/Fitur/Pengumuman/Model/ModelPengumuman.dart';
import 'package:masjidgading/Fitur/Pengumuman/Tampilan/LayarDetailPengumuman.dart';
import 'package:masjidgading/Fitur/Autentikasi/Model/ModelPengguna.dart';
import 'package:masjidgading/Fitur/Kegiatan/Model/ModelKegiatan.dart';
import 'package:masjidgading/Fitur/Keuangan/Model/ModelRingkasanKeuangan.dart';
import 'package:masjidgading/Fitur/Transparansi/Model/ModelTransparansi.dart';
import 'package:masjidgading/Fitur/Transparansi/Tampilan/LayarDetailProgram.dart';
import 'package:masjidgading/Bersama/Pengendali/PengendaliAutentikasi.dart';
import 'package:masjidgading/Bersama/Pengendali/PengendaliNavigasi.dart';

void main() {
  group('Unit Tests - Domain Models & Utilities', () {
    test('CurrencyFormatter formats IDR correctly', () {
      expect(CurrencyFormatter.format(50000), 'Rp 50.000');
      expect(CurrencyFormatter.format(12500000), 'Rp 12.500.000');
      expect(CurrencyFormatter.format('7500000.00'), 'Rp 7.500.000');
      expect(CurrencyFormatter.format('0.00'), 'Rp 0');
      expect(CurrencyFormatter.format(null), 'Rp 0');
    });

    test('UserModel handles roles and permissions correctly', () {
      final jamaah = UserModel(
        id: 1,
        name: 'Ahmad Jamaah',
        email: 'jamaah@bgc.com',
        role: 'jamaah',
      );
      expect(jamaah.isJamaah, true);
      expect(jamaah.isAdmin, false);
      expect(jamaah.isMarbot, false);
      expect(jamaah.roleDisplay, 'Jamaah');

      final marbot = UserModel(
        id: 2,
        name: 'Pak Joko Marbot',
        email: 'marbot@bgc.com',
        role: 'marbot',
      );
      expect(marbot.isMarbot, true);
      expect(marbot.isAdmin, false);
      expect(marbot.roleDisplay, 'Marbot Masjid');

      final admin = UserModel(
        id: 3,
        name: 'H. Dahlan Admin',
        email: 'admin@bgc.com',
        role: 'super_admin',
      );
      expect(admin.isAdmin, true);
      expect(admin.isMarbot, false);
      expect(admin.roleDisplay, 'Super Admin');
    });

    test('AuthController phone08Regex and emailRegex validate rules accurately', () {
      expect(AuthController.phone08Regex.hasMatch('081234567890'), true);
      expect(AuthController.phone08Regex.hasMatch('6281234567890'), false);
      expect(AuthController.phone08Regex.hasMatch('08123'), false);
      expect(AuthController.emailRegex.hasMatch('jamaah@masjid-bgc.com'), true);
      expect(AuthController.emailRegex.hasMatch('dukes@gmail'), false);
    });

    test('EventModel calculates capacity and full status accurately', () {
      final eventWithSlots = EventModel(
        id: 1,
        title: 'Kajian Subuh',
        description: 'Tafsir Surat Al-Kahfi',
        location: 'Ruang Sholat Utama',
        eventDate: '2026-10-30',
        eventTime: '05:00:00',
        capacity: 100,
        activeRegistrationsCount: 45,
        isRegistrationOpen: true,
        status: 'planned',
      );
      expect(eventWithSlots.isFull, false);
      expect(eventWithSlots.remainingSlots, 55);

      final fullEvent = EventModel(
        id: 2,
        title: 'Kajian Akbar',
        description: 'Kajian Spesial Akhir Tahun',
        location: 'Aula Serbaguna',
        eventDate: '2026-11-01',
        eventTime: '09:00:00',
        capacity: 50,
        activeRegistrationsCount: 50,
        isRegistrationOpen: true,
        status: 'planned',
      );
      expect(fullEvent.isFull, true);
      expect(fullEvent.remainingSlots, 0);
    });

    test('FinancialSummaryModel handles balance data properly', () {
      final summary = FinancialSummaryModel.fromJson({
        'period_label': 'Oktober 2026',
        'period_start': '2026-10-01',
        'period_end': '2026-10-31',
        'opening_balance': 25000000,
        'total_income': 10000000,
        'total_expense': 4000000,
        'closing_balance': 31000000,
      });

      expect(summary.periodLabel, 'Oktober 2026');
      expect(summary.openingBalance, 25000000);
      expect(summary.totalIncome, 10000000);
      expect(summary.totalExpense, 4000000);
      // BR-05: Saldo Akhir = Saldo Awal + Pemasukan - Pengeluaran
      expect(summary.closingBalance, summary.openingBalance + summary.totalIncome - summary.totalExpense);
    });
  });

  group('Widget Presentation Tests', () {
    testWidgets('AnnouncementDetailScreen renders title and content correctly', (WidgetTester tester) async {
      final announcement = AnnouncementModel(
        id: 1,
        title: 'Kajian Akbar Spesial',
        content: 'Mari hadiri kajian akbar bersama Ustadz Salim.',
        status: 'published',
        publishedAt: '2026-10-24T10:00:00Z',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AnnouncementDetailScreen(announcement: announcement),
        ),
      );

      expect(find.text('Kajian Akbar Spesial'), findsOneWidget);
      expect(find.text('Mari hadiri kajian akbar bersama Ustadz Salim.'), findsOneWidget);
      expect(find.text('Detail Pengumuman'), findsOneWidget);
    });

    testWidgets('ProgramDetailScreen renders Jejak Amanah allocations and realizations', (WidgetTester tester) async {
      final program = ProgramAllocationModel(
        id: 1,
        title: 'Renovasi Kamar Mandi Difabel',
        description: 'Pengadaan kloset duduk dan pegangan stainless.',
        totalAllocated: 5000000,
        totalRealized: 2000000,
        remainingBalance: 3000000,
        status: 'active',
        realizations: [
          ProgramRealizationModel(
            id: 101,
            description: 'Pembelian 2 unit kloset duduk TOTO',
            amountUsed: 2000000,
            realizationDate: '2026-10-20',
            notes: 'Faktur toko TB Berkah',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: ProgramDetailScreen(program: program),
        ),
      );

      expect(find.text('Renovasi Kamar Mandi Difabel'), findsOneWidget);
      expect(find.text('Pembelian 2 unit kloset duduk TOTO'), findsOneWidget);
      expect(find.text('Rp 2.000.000'), findsNWidgets(2)); // Total terealisasi & item realization
    });
  });

  group('GetX & REST API Error Handling Tests', () {
    test('ApiException parses connectionError, timeout, 401, 422, and 500 properly', () {
      final req = RequestOptions(path: '/profile');

      final noConn = ApiException.fromDioException(
        DioException(requestOptions: req, type: DioExceptionType.connectionError),
      );
      expect(noConn.type, ApiErrorType.noConnection);

      final timeout = ApiException.fromDioException(
        DioException(requestOptions: req, type: DioExceptionType.connectionTimeout),
      );
      expect(timeout.type, ApiErrorType.timeout);

      final unauthorized = ApiException.fromDioException(
        DioException(
          requestOptions: req,
          type: DioExceptionType.badResponse,
          response: Response(requestOptions: req, statusCode: 401),
        ),
      );
      expect(unauthorized.type, ApiErrorType.unauthorized);
      expect(unauthorized.statusCode, 401);

      final validation = ApiException.fromDioException(
        DioException(
          requestOptions: req,
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: req,
            statusCode: 422,
            data: {
              'message': 'Email sudah terdaftar',
              'errors': {'email': 'Email sudah digunakan.', 'phone': 'Format nomor HP tidak valid.'},
            },
          ),
        ),
      );
      expect(validation.type, ApiErrorType.validation);
      expect(validation.message, 'Email sudah terdaftar');
      expect(validation.fieldErrors['email'], 'Email sudah digunakan.');
      expect(validation.fieldErrors['phone'], 'Format nomor HP tidak valid.');

      final serverErr = ApiException.fromDioException(
        DioException(
          requestOptions: req,
          type: DioExceptionType.badResponse,
          response: Response(requestOptions: req, statusCode: 500),
        ),
      );
      expect(serverErr.type, ApiErrorType.serverError);
      expect(serverErr.statusCode, 500);
    });

    test('NavigationController updates reactive tab index', () {
      Get.testMode = true;
      final nav = Get.put(NavigationController());
      expect(nav.currentIndex.value, 0);
      nav.setTab(2);
      expect(nav.currentIndex.value, 2);
      nav.onItemTapped(3, false);
      expect(nav.currentIndex.value, 3);
      Get.reset();
    });
  });
}
