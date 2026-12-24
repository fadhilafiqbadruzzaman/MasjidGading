// Klien HTTP berbasis Dio dengan interceptor token JWT dan penanganan error API.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get/get.dart';
import '../Konstanta/KonstantaApi.dart';
import 'EksepsiApi.dart';
import '../../Bersama/Pengendali/PengendaliAutentikasi.dart';

class ApiClient {
  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient() => _instance;

  late final Dio dio;
  final FlutterSecureStorage storage = const FlutterSecureStorage();
  bool _isHandlingUnauthorized = false;

  ApiClient._internal() {
    dio = Dio(
      BaseOptions(
        baseUrl: ApiConstants.baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await storage.read(key: ApiConstants.keyToken);
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
        onError: (DioException e, handler) async {
          final path = e.requestOptions.path;
          final isAuthEndpoint = path.contains('/login') ||
              path.contains('/register') ||
              path.contains('/auth/google');

          if (e.response?.statusCode == 401 && !isAuthEndpoint) {
            await _handleTokenExpired();
          }
          return handler.next(e);
        },
      ),
    );
  }

  Future<void> _handleTokenExpired() async {
    if (_isHandlingUnauthorized) return;
    _isHandlingUnauthorized = true;
    try {
      await storage.delete(key: ApiConstants.keyToken);
      await storage.delete(key: ApiConstants.keyUser);

      if (Get.isRegistered<AuthController>()) {
        await AuthController.to.handleSessionExpired();
      }

      if (Get.currentRoute != '/login') {
        Get.offAllNamed('/login');
        Get.snackbar(
          'Sesi Kedaluwarsa',
          'Token autentikasi telah berakhir. Silakan login kembali.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: const Color(0xFFDC2626),
          colorText: Colors.white,
          duration: const Duration(seconds: 4),
        );
      }
    } finally {
      _isHandlingUnauthorized = false;
    }
  }

  static String parseErrorMessage(dynamic error) {
    if (error is ApiException) return error.message;
    if (error is DioException) {
      return ApiException.fromDioException(error).message;
    }
    return error.toString();
  }
}
