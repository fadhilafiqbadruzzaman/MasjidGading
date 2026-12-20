// Titik masuk utama aplikasi Flutter: inisialisasi penyimpanan lokal dan jalankan aplikasi.
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'Aplikasi/AplikasiUtama.dart';
import 'Inti/Penyimpanan/LayananPenyimpananLokal.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID', null);
  // Inisialisasi penyimpanan lokal HP sebelum UI tampil
  await LocalStorageService.getInstance();

  runApp(const MasjidApp());
}
