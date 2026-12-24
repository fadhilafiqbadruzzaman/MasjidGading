// Pemetaan rute GetX ke masing-masing halaman dan pengambilan argumen navigasi.
import 'package:get/get.dart';
import '../../Fitur/Admin/Tampilan/LayarPusatAdmin.dart';
import '../../Fitur/Pengumuman/Model/ModelPengumuman.dart';
import '../../Fitur/Pengumuman/Tampilan/LayarDetailPengumuman.dart';
import '../../Fitur/Pengumuman/Tampilan/LayarDaftarPengumuman.dart';
import '../../Fitur/Autentikasi/Tampilan/LayarMasuk.dart';
import '../../Fitur/Autentikasi/Tampilan/LayarDaftar.dart';
import '../../Fitur/Autentikasi/Tampilan/LayarLengkapiProfil.dart';
import '../../Fitur/Autentikasi/Tampilan/LayarKaitkanGoogle.dart';
import '../../Fitur/Donasi/Model/ModelKampanyeDonasi.dart';
import '../../Fitur/Donasi/Tampilan/LayarDonasi.dart';
import '../../Fitur/Donasi/Tampilan/LayarDaftarKampanyeDonasi.dart';
import '../../Fitur/Donasi/Tampilan/LayarDonasiSaya.dart';
import '../../Fitur/Kegiatan/Model/ModelKegiatan.dart';
import '../../Fitur/Kegiatan/Tampilan/LayarDetailKegiatan.dart';
import '../../Fitur/Kegiatan/Tampilan/LayarDaftarKegiatan.dart';
import '../../Fitur/Keuangan/Tampilan/LayarRingkasanKeuangan.dart';
import '../../Fitur/Pembuka/Tampilan/LayarPembuka.dart';
import '../../Fitur/Pemeliharaan/Tampilan/LayarLaporanFasilitas.dart';
import '../../Fitur/Pemeliharaan/Tampilan/LayarTugasMarbot.dart';
import '../../Fitur/Profil/Tampilan/LayarProfil.dart';
import '../../Fitur/Transparansi/Model/ModelTransparansi.dart';
import '../../Fitur/Transparansi/Tampilan/LayarDetailProgram.dart';
import '../../Fitur/Transparansi/Tampilan/LayarTransparansi.dart';
import '../../Fitur/ZakatQurbanSosial/Tampilan/LayarQurban.dart';
import '../../Fitur/ZakatQurbanSosial/Tampilan/LayarProgramSosial.dart';
import '../../Fitur/ZakatQurbanSosial/Tampilan/LayarZakat.dart';
import '../../Bersama/Komponen/KerangkaAplikasi.dart';
import 'DaftarRute.dart';

class AppPages {
  static final pages = <GetPage>[
    GetPage(
      name: AppRoutes.intro,
      page: () => const IntroScreen(),
    ),
    GetPage(
      name: AppRoutes.home,
      page: () => const AppScaffold(),
    ),
    GetPage(
      name: AppRoutes.login,
      page: () => const LoginScreen(),
    ),
    GetPage(
      name: AppRoutes.register,
      page: () => const RegisterScreen(),
    ),
    GetPage(
      name: AppRoutes.completeProfile,
      page: () => const CompleteProfileScreen(),
    ),
    GetPage(
      name: AppRoutes.linkGoogle,
      page: () => const LinkGoogleScreen(),
    ),
    GetPage(
      name: AppRoutes.announcements,
      page: () => const AnnouncementListScreen(),
    ),
    GetPage(
      name: AppRoutes.announcementDetail,
      page: () => AnnouncementDetailScreen(
        announcement: Get.arguments is AnnouncementModel ? Get.arguments as AnnouncementModel : null,
      ),
    ),
    GetPage(
      name: AppRoutes.events,
      page: () => const EventListScreen(),
    ),
    GetPage(
      name: AppRoutes.eventDetail,
      page: () => EventDetailScreen(
        event: Get.arguments is EventModel ? Get.arguments as EventModel : null,
      ),
    ),
    GetPage(
      name: AppRoutes.donations,
      page: () => const DonationCampaignListScreen(),
    ),
    GetPage(
      name: AppRoutes.donate,
      page: () => DonateScreen(
        campaign: Get.arguments is DonationCampaignModel ? Get.arguments as DonationCampaignModel : null,
      ),
    ),
    GetPage(
      name: AppRoutes.myDonations,
      page: () => const MyDonationsScreen(),
    ),
    GetPage(
      name: AppRoutes.finance,
      page: () => const FinancialSummaryScreen(),
    ),
    GetPage(
      name: AppRoutes.transparency,
      page: () => const TransparencyScreen(),
    ),
    GetPage(
      name: AppRoutes.transparencyDetail,
      page: () => ProgramDetailScreen(
        program: Get.arguments is ProgramAllocationModel ? Get.arguments as ProgramAllocationModel : null,
      ),
    ),
    GetPage(
      name: AppRoutes.marbotTasks,
      page: () => const MarbotTasksScreen(),
    ),
    GetPage(
      name: AppRoutes.facilityReport,
      page: () => const FacilityReportScreen(),
    ),
    GetPage(
      name: AppRoutes.adminHub,
      page: () => const AdminHubScreen(),
    ),
    GetPage(
      name: AppRoutes.profile,
      page: () => const ProfileScreen(),
    ),
    GetPage(
      name: AppRoutes.zakat,
      page: () => const ZakatScreen(),
    ),
    GetPage(
      name: AppRoutes.qurban,
      page: () => const QurbanScreen(),
    ),
    GetPage(
      name: AppRoutes.social,
      page: () => const SocialProgramScreen(),
    ),
  ];
}

