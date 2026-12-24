// Model error API untuk mengubah DioException dan kode HTTP jadi pesan yang jelas.
import 'package:dio/dio.dart';

enum ApiErrorType {
  noConnection,
  timeout,
  unauthorized,
  validation,
  serverError,
  unknown,
}

class ApiException implements Exception {
  final ApiErrorType type;
  final String message;
  final int? statusCode;
  final Map<String, String> fieldErrors;

  const ApiException({
    required this.type,
    required this.message,
    this.statusCode,
    this.fieldErrors = const {},
  });

  factory ApiException.fromDioException(DioException e) {
    final statusCode = e.response?.statusCode;
    final serverMessage = _extractServerMessage(e.response?.data);
    final errors = _extractFieldErrors(e.response?.data);

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException(
          type: ApiErrorType.timeout,
          message: 'Koneksi ke server melebihi batas waktu. Periksa jaringan Anda dan coba lagi.',
          statusCode: statusCode,
        );
      case DioExceptionType.connectionError:
        return ApiException(
          type: ApiErrorType.noConnection,
          message: 'Tidak dapat terhubung ke server. Pastikan koneksi internet aktif.',
          statusCode: statusCode,
        );
      case DioExceptionType.badResponse:
        if (statusCode == 401) {
          return ApiException(
            type: ApiErrorType.unauthorized,
            message: serverMessage ?? 'Token tidak valid atau sesi telah kedaluwarsa. Silakan login kembali.',
            statusCode: statusCode,
          );
        }
        if (statusCode == 422 || statusCode == 400) {
          return ApiException(
            type: ApiErrorType.validation,
            message: serverMessage ?? 'Data yang dikirim tidak valid.',
            statusCode: statusCode,
            fieldErrors: errors,
          );
        }
        if (statusCode != null && statusCode >= 500) {
          return ApiException(
            type: ApiErrorType.serverError,
            message: serverMessage ?? 'Terjadi gangguan pada server ($statusCode). Silakan coba beberapa saat lagi.',
            statusCode: statusCode,
          );
        }
        return ApiException(
          type: ApiErrorType.serverError,
          message: serverMessage ?? 'Permintaan gagal diproses oleh server (${statusCode ?? 'error'}).',
          statusCode: statusCode,
        );
      case DioExceptionType.cancel:
        return const ApiException(
          type: ApiErrorType.unknown,
          message: 'Permintaan ke server dibatalkan.',
        );
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
      default:
        if (e.message != null && e.message!.contains('SocketException')) {
          return const ApiException(
            type: ApiErrorType.noConnection,
            message: 'Tidak ada koneksi internet. Periksa Wi-Fi atau data seluler Anda.',
          );
        }
        return ApiException(
          type: ApiErrorType.unknown,
          message: serverMessage ?? 'Terjadi kesalahan jaringan yang tidak terduga.',
          statusCode: statusCode,
        );
    }
  }

  static Map<String, String> _extractFieldErrors(dynamic data) {
    final out = <String, String>{};
    if (data is Map<String, dynamic> && data['errors'] is Map) {
      final raw = data['errors'] as Map;
      raw.forEach((key, value) {
        if (value is List && value.isNotEmpty) {
          out[key.toString()] = value.first.toString();
        } else if (value != null) {
          out[key.toString()] = value.toString();
        }
      });
    }
    return out;
  }

  static String? _extractServerMessage(dynamic data) {
    if (data is Map<String, dynamic>) {
      if (data['message'] is String && (data['message'] as String).isNotEmpty) {
        return data['message'] as String;
      }
      if (data['errors'] is Map) {
        final errors = data['errors'] as Map;
        if (errors.isNotEmpty) {
          final firstValue = errors.values.first;
          if (firstValue is List && firstValue.isNotEmpty) {
            return firstValue.first.toString();
          }
          return firstValue.toString();
        }
      }
    }
    return null;
  }

  @override
  String toString() => message;
}
