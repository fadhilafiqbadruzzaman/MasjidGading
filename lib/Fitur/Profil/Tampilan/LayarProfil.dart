// Halaman profil akun pengguna, pintasan menu, dan tombol logout.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart' hide FormData, MultipartFile;
import 'package:image_picker/image_picker.dart';
import '../../../Aplikasi/Rute/DaftarRute.dart';
import '../../../Inti/Konstanta/KonstantaApi.dart';
import '../../../Inti/Jaringan/KlienApi.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';
import '../../../Bersama/Pengendali/PengendaliAutentikasi.dart';
import '../../../Bersama/Pengendali/PengendaliNavigasi.dart';
import '../../../Bersama/Komponen/InteraksiMikro.dart';
import '../../../Bersama/Komponen/KomponenAntarmuka.dart';
import '../../Autentikasi/Model/ModelPengguna.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  void _showChangeAvatarSheet(BuildContext context, UserModel user) {
    final urlCtrl = TextEditingController(text: user.avatar ?? '');

    final presets = [
      {'name': 'Ustadz', 'seed': 'UstadzBGC', 'url': 'https://api.dicebear.com/7.x/bottts/png?seed=UstadzBGC'},
      {'name': 'Ikhwan', 'seed': 'IkhwanBGC', 'url': 'https://api.dicebear.com/7.x/bottts/png?seed=IkhwanBGC'},
      {'name': 'Akhwat', 'seed': 'AkhwatBGC', 'url': 'https://api.dicebear.com/7.x/bottts/png?seed=AkhwatBGC'},
      {'name': 'Pemuda', 'seed': 'PemudaBGC', 'url': 'https://api.dicebear.com/7.x/bottts/png?seed=PemudaBGC'},
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Ubah Foto Profil Jamaah',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Tombol Unggah dari Galeri HP (Paling Utama)
            BouncyPress(
              onTap: () async {
                HapticFeedback.mediumImpact();
                Navigator.pop(ctx);
                await _pickAndUploadFromGallery(context, user);
              },
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF064E3B), Color(0xFF047857)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF064E3B).withOpacity(0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.photo_library_rounded, color: Colors.white, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Pilih dari Galeri / Album HP',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),
            const Text(
              'Atau pilih salah satu karakter avatar islami masjid:',
              style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
            ),
            const SizedBox(height: 12),

            // Presets grid
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: presets.map((p) {
                return BouncyPress(
                  onTap: () async {
                    HapticFeedback.lightImpact();
                    Navigator.pop(ctx);
                    await _saveAvatar(context, user, p['url']!);
                  },
                  child: Column(
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withValues(alpha: 0.08),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: user.avatar == p['url'] ? AppTheme.primary : Colors.grey.shade300,
                            width: 2,
                          ),
                        ),
                        child: ClipOval(
                          child: Image.network(
                            p['url']!,
                            errorBuilder: (_, __, ___) => const Icon(Icons.person, color: AppTheme.primary),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        p['name']!,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: 20),
            TextField(
              controller: urlCtrl,
              decoration: InputDecoration(
                labelText: 'Atau Masukkan URL Gambar (https://...)',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.check_circle, color: AppTheme.primary),
                  onPressed: () async {
                    if (urlCtrl.text.trim().isNotEmpty) {
                      Navigator.pop(ctx);
                      await _saveAvatar(context, user, urlCtrl.text.trim());
                    }
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _resolveAvatarUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.isEmpty) return '';
    if (rawUrl.startsWith('/storage/')) {
      final base = ApiConstants.baseUrl.replaceAll('/api', '');
      return '$base$rawUrl';
    }
    if (rawUrl.contains('127.0.0.1:8000')) {
      final base = ApiConstants.baseUrl.replaceAll('/api', '');
      return rawUrl.replaceAll('http://127.0.0.1:8000', base);
    }
    return rawUrl;
  }

  Future<void> _pickAndUploadFromGallery(BuildContext context, UserModel user) async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );

      if (pickedFile == null) return;

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                ),
                SizedBox(width: 12),
                Text('Mengunggah foto profil dari galeri...'),
              ],
            ),
            duration: Duration(seconds: 4),
          ),
        );
      }

      final formData = FormData.fromMap({
        'photo': await MultipartFile.fromFile(
          pickedFile.path,
          filename: pickedFile.name,
        ),
      });

      final res = await ApiClient().dio.post('/profile/avatar', data: formData);

      if (res.data['success'] == true) {
        String newAvatar = res.data['data']?['avatar'] ?? '';
        final updatedUser = user.copyWith(avatar: newAvatar);
        await AuthController.to.updateUser(updatedUser);

        if (context.mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Alhamdulillah! Foto profil berhasil diperbarui dari galeri.'),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengunggah foto profil: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _saveAvatar(BuildContext context, UserModel user, String avatarUrl) async {
    try {
      final res = await ApiClient().dio.put('/profile', data: {
        'avatar': avatarUrl,
      });

      if (res.data['success'] == true) {
        final updatedUser = res.data['data'] is Map<String, dynamic>
            ? UserModel.fromJson(res.data['data'] as Map<String, dynamic>)
            : user.copyWith(avatar: avatarUrl);
        await AuthController.to.updateUser(updatedUser);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Foto profil berhasil diperbarui.')),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memperbarui foto profil: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authCtrl = AuthController.to;

    return Obx(() {
    final user = authCtrl.user.value;

    if (!authCtrl.isAuthenticated || user == null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.spaceLG),
            child: FadeSlideIn(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppTheme.spaceLG),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.person_outline_rounded, size: 56, color: AppTheme.primary),
                  ),
                  const SizedBox(height: AppTheme.spaceMD),
                  Text('Anda Belum Masuk',
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppTheme.spaceXS),
                  Text(
                    'Masuk atau buat akun untuk melihat profil, riwayat donasi, dan mengakses layanan jamaah.',
                    style: Theme.of(context).textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppTheme.spaceLG),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Get.toNamed(AppRoutes.login),
                      child: const Text('Masuk ke Akun'),
                    ),
                  ),
                  const SizedBox(height: AppTheme.spaceSM),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () => Get.toNamed(AppRoutes.register),
                      child: const Text('Daftar Akun Baru'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          // ─── SliverAppBar / Profile Header ───────────────────────
          SliverAppBar(
            expandedHeight: 230,
            pinned: true,
            backgroundColor: AppTheme.primary,
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppTheme.primaryDark, AppTheme.primary],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
                child: SafeArea(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(height: AppTheme.spaceMD),
                      // Avatar Interaktif dengan Badge Kamera
                      Stack(
                        children: [
                          BouncyPress(
                            onTap: () => _showChangeAvatarSheet(context, user),
                            child: Container(
                              width: 80,
                              height: 80,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white.withValues(alpha: 0.8), width: 3),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.15),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                child: (user.avatar != null && user.avatar!.isNotEmpty)
                                    ? Image.network(
                                        _resolveAvatarUrl(user.avatar),
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => Center(
                                          child: Text(
                                            user.name.isNotEmpty ? user.name[0].toUpperCase() : 'U',
                                            style: const TextStyle(
                                              fontSize: 32,
                                              fontWeight: FontWeight.w800,
                                              color: AppTheme.primary,
                                            ),
                                          ),
                                        ),
                                      )
                                    : Center(
                                        child: Text(
                                          user.name.isNotEmpty ? user.name[0].toUpperCase() : 'U',
                                          style: const TextStyle(
                                            fontSize: 32,
                                            fontWeight: FontWeight.w800,
                                            color: AppTheme.primary,
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: BouncyPress(
                              onTap: () => _showChangeAvatarSheet(context, user),
                              child: Container(
                                padding: const EdgeInsets.all(5),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFFBBF24),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.camera_alt_rounded, size: 16, color: Colors.black87),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppTheme.spaceSM),
                      Text(
                        user.name,
                        style: Theme.of(context).textTheme.titleLarge!.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppTheme.spaceXXS),
                      Text(
                        user.email,
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          color: Colors.white.withValues(alpha: 0.78),
                        ),
                      ),
                      const SizedBox(height: AppTheme.spaceSM),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTheme.spaceSM + 4,
                          vertical: AppTheme.spaceXS,
                        ),
                        decoration: BoxDecoration(
                          color: user.isAdmin
                              ? AppTheme.accentGold
                              : (user.isMarbot ? Colors.orange.shade400 : Colors.white.withValues(alpha: 0.2)),
                          borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                        ),
                        child: Text(
                          user.roleDisplay,
                          style: TextStyle(
                            color: (user.isAdmin || user.isMarbot) ? Colors.black87 : Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.logout_rounded, color: Colors.white),
                tooltip: 'Keluar',
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      title: const Text('Konfirmasi Keluar'),
                      content: const Text('Apakah Anda yakin ingin keluar dari akun ini?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Batal'),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.error,
                          ),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Keluar'),
                        ),
                      ],
                    ),
                  );
                  if (confirm == true) {
                    HapticFeedback.mediumImpact();
                    await AuthController.to.logout();
                    NavigationController.to.goToHomeTab(0);
                  }
                },
              ),
            ],
          ),

          // ─── Info Card ────────────────────────────────────────────
          SliverToBoxAdapter(
            child: StaggeredSlideFade(
              index: 1,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.spaceMD,
                  AppTheme.spaceMD,
                  AppTheme.spaceMD,
                  0,
                ),
                child: BouncyCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _InfoTile(
                        icon: Icons.phone_outlined,
                        label: 'Nomor Telepon / WhatsApp',
                        value: user.phone ?? 'Belum diisi',
                        isFirst: true,
                      ),
                      const Divider(height: 1, indent: AppTheme.spaceLG + AppTheme.spaceXXL),
                      _InfoTile(
                        icon: Icons.home_outlined,
                        label: 'Alamat Domisili',
                        value: user.address ?? 'Belum diisi',
                      ),
                      const Divider(height: 1, indent: AppTheme.spaceLG + AppTheme.spaceXXL),
                      _InfoTile(
                        icon: Icons.verified_user_outlined,
                        label: 'Status Akun',
                        value: user.isActive ? 'Aktif ✓' : 'Dinonaktifkan',
                        valueColor: user.isActive ? AppTheme.secondary : AppTheme.error,
                        isLast: true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // ─── Navigation Shortcuts ─────────────────────────────────
          SliverToBoxAdapter(
            child: StaggeredSlideFade(
              index: 2,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.spaceMD,
                  AppTheme.spaceSM,
                  AppTheme.spaceMD,
                  0,
                ),
                child: BouncyCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _NavTile(
                        icon: Icons.camera_alt_outlined,
                        title: 'Ganti Foto Profil',
                        subtitle: 'Pilih avatar karakter islami atau masukkan URL',
                        onTap: () => _showChangeAvatarSheet(context, user),
                        isFirst: true,
                      ),
                      const Divider(height: 1, indent: AppTheme.spaceLG + AppTheme.spaceXXL),
                      _NavTile(
                        icon: Icons.favorite_outline_rounded,
                        title: 'Riwayat Donasi Saya',
                        subtitle: 'Daftar infaq & sedekah yang pernah disalurkan',
                        onTap: () => Get.toNamed(AppRoutes.myDonations),
                      ),
                      const Divider(height: 1, indent: AppTheme.spaceLG + AppTheme.spaceXXL),
                      if (user.isMarbot || user.isAdmin) ...[
                        _NavTile(
                          icon: Icons.assignment_turned_in_outlined,
                          title: 'Daftar Tugas Marbot',
                          subtitle: 'Pantau dan perbarui status tugas pemeliharaan masjid',
                          onTap: () => Get.toNamed(AppRoutes.marbotTasks),
                        ),
                        const Divider(height: 1, indent: AppTheme.spaceLG + AppTheme.spaceXXL),
                      ],
                      _NavTile(
                        icon: Icons.rice_bowl_outlined,
                        title: 'Riwayat Zakat Saya',
                        subtitle: 'Lihat status pembayaran & invoice zakat Anda',
                        onTap: () => Get.toNamed(AppRoutes.zakat),
                      ),
                      const Divider(height: 1, indent: AppTheme.spaceLG + AppTheme.spaceXXL),
                      _NavTile(
                        icon: Icons.pets_outlined,
                        title: 'Riwayat Qurban Saya',
                        subtitle: 'Lihat pendaftaran, kuota & invoice qurban Anda',
                        onTap: () => Get.toNamed(AppRoutes.qurban),
                      ),
                      const Divider(height: 1, indent: AppTheme.spaceLG + AppTheme.spaceXXL),
                      _NavTile(
                        icon: Icons.volunteer_activism_outlined,
                        title: 'Riwayat Pengajuan Bansos',
                        subtitle: 'Pantau status permohonan bantuan sosial Anda',
                        onTap: () => Get.toNamed(AppRoutes.social),
                      ),
                      const Divider(height: 1, indent: AppTheme.spaceLG + AppTheme.spaceXXL),
                      _NavTile(
                        icon: Icons.build_rounded,
                        title: 'Lapor Kerusakan Fasilitas',
                        subtitle: 'Laporkan kerusakan & pantau pesan admin',
                        onTap: () => Get.toNamed(AppRoutes.facilityReport),
                        isLast: true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          const SliverToBoxAdapter(
            child: SizedBox(height: AppTheme.spaceXXL),
          ),
        ],
      ),
    );
    });
  }
}

class _InfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;
  final bool isFirst;
  final bool isLast;

  const _InfoTile({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
    this.isFirst = false,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppTheme.spaceMD,
        isFirst ? AppTheme.spaceMD : AppTheme.spaceSM,
        AppTheme.spaceMD,
        isLast ? AppTheme.spaceMD : AppTheme.spaceSM,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AppTheme.spaceSM),
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(AppTheme.radiusSM),
            ),
            child: Icon(icon, color: AppTheme.primary, size: 20),
          ),
          const SizedBox(width: AppTheme.spaceMD),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.labelSmall),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                    fontWeight: FontWeight.w600,
                    color: valueColor ?? AppTheme.textDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool isFirst;
  final bool isLast;

  const _NavTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.isFirst = false,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return BouncyPress(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppTheme.spaceMD,
          isFirst ? AppTheme.spaceMD : AppTheme.spaceSM,
          AppTheme.spaceMD,
          isLast ? AppTheme.spaceMD : AppTheme.spaceSM,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppTheme.spaceSM),
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AppTheme.radiusSM),
              ),
              child: Icon(icon, color: AppTheme.primary, size: 20),
            ),
            const SizedBox(width: AppTheme.spaceMD),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(subtitle, style: Theme.of(context).textTheme.labelSmall),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
          ],
        ),
      ),
    );
  }
}
