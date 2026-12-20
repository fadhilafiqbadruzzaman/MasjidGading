// Halaman pembuka/splash dengan video profil singkat sebelum masuk beranda.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:video_player/video_player.dart';
import '../../../Aplikasi/Rute/DaftarRute.dart';
import '../../../Inti/Tema/TemaAplikasi.dart';
import '../../../Bersama/Komponen/InteraksiMikro.dart';

class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key});

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _hasNavigated = false;
  Timer? _fallbackTimer;

  @override
  void initState() {
    super.initState();
    // Set status bar transparan saat intro
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
    );
    _initVideo();
  }

  Future<void> _initVideo() async {
    // Safety fallback: jika 8 detik video belum selesai/error, langsung masuk ke beranda
    _fallbackTimer = Timer(const Duration(seconds: 12), () {
      if (mounted && !_hasNavigated) {
        _navigateHome();
      }
    });

    try {
      _controller = VideoPlayerController.asset('Aset/Video/Pembuka.mp4');
      await _controller!.initialize();
      if (!mounted) return;

      setState(() {
        _isInitialized = true;
      });

      _controller!.play();

      _controller!.addListener(() {
        if (!mounted || _hasNavigated) return;
        final position = _controller!.value.position;
        final duration = _controller!.value.duration;

        if (duration > Duration.zero && position >= duration) {
          _navigateHome();
        }
      });
    } catch (e) {
      debugPrint('Gagal memutar video intro: $e');
      if (mounted && !_hasNavigated) {
        _navigateHome();
      }
    }
  }

  void _navigateHome() {
    if (_hasNavigated) return;
    _hasNavigated = true;
    _fallbackTimer?.cancel();
    _controller?.pause();

    if (mounted) {
      Get.offAllNamed(AppRoutes.home);
    }
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF064E3B),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background Video / Loader
          if (_isInitialized && _controller != null)
            Center(
              child: AspectRatio(
                aspectRatio: _controller!.value.aspectRatio,
                child: VideoPlayer(_controller!),
              ),
            )
          else
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFFFBBF24), width: 2),
                    ),
                    child: const Icon(
                      Icons.mosque_rounded,
                      size: 46,
                      color: Color(0xFFFBBF24),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Masjid Bukit Gading Cisoka',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Memakmurkan Masjid, Merekatkan Umat',
                    style: TextStyle(
                      color: Color(0xFFD1FAE5),
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 28),
                  const CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Color(0xFFFBBF24),
                  ),
                ],
              ),
            ),

          // Tombol Lewati / Skip di Pojok Kanan Atas
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 16, right: 16),
                child: BouncyPress(
                  onTap: _navigateHome,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.3),
                        width: 1,
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Lewati',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(width: 4),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          color: Colors.white,
                          size: 12,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
