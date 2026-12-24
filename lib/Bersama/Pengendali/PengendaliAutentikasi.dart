// Controller GetX untuk status login, register, Google linking, lengkapi profil, dan logout.
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:get/get.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../Inti/Konstanta/KonstantaApi.dart';
import '../../Inti/Jaringan/KlienApi.dart';
import '../../Inti/Jaringan/EksepsiApi.dart';
import '../../Fitur/Autentikasi/Model/ModelPengguna.dart';

enum GoogleAuthResult {
  success,
  needsProfileCompletion,
  needsLinking,
  cancelled,
  failed,
}

class AuthController extends GetxController {
  static AuthController get to => Get.find<AuthController>();

  static final RegExp phone08Regex = RegExp(r'^08[0-9]{8,13}$');
  static final RegExp emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final ApiClient _apiClient = ApiClient();
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: const ['email', 'profile'],
    clientId: kIsWeb ? ApiConstants.googleWebClientId : null,
    serverClientId: kIsWeb ? null : ApiConstants.googleWebClientId,
  );

  final Rxn<UserModel> user = Rxn<UserModel>();
  final RxBool isLoading = false.obs;
  final RxnString errorMessage = RxnString();
  final RxMap<String, String> fieldErrors = <String, String>{}.obs;
  final Rxn<Map<String, dynamic>> pendingGoogleLink = Rxn<Map<String, dynamic>>();

  bool get isAuthenticated => user.value != null;

  bool needsProfileCompletion([UserModel? target]) {
    final u = target ?? user.value;
    if (u == null) return false;
    final phone = (u.phone ?? '').trim();
    final address = (u.address ?? '').trim();
    return !phone08Regex.hasMatch(phone) || address.isEmpty;
  }

  @override
  void onInit() {
    super.onInit();
    checkAuth();
  }

  Future<void> checkAuth() async {
    final token = await _apiClient.storage.read(key: ApiConstants.keyToken);
    final userJson = await _apiClient.storage.read(key: ApiConstants.keyUser);

    if (token != null && userJson != null) {
      try {
        final cachedUser = UserModel.fromJson(jsonDecode(userJson));
        user.value = cachedUser;

        final response = await _apiClient.dio.get('/profile');
        if (response.data['success'] == true) {
          final refreshedUser = UserModel.fromJson(response.data['data']);
          await _apiClient.storage.write(
            key: ApiConstants.keyUser,
            value: jsonEncode(refreshedUser.toJson()),
          );
          user.value = refreshedUser;
        }
      } on DioException catch (e) {
        final apiError = ApiException.fromDioException(e);
        if (apiError.type == ApiErrorType.unauthorized) {
          await handleSessionExpired();
        }
      } catch (_) {
        // Offline: keep cached user until online
      }
    }
  }

  Future<void> _saveAuthSession(Map<String, dynamic> data) async {
    final token = data['token'] as String;
    final loggedInUser = UserModel.fromJson(data['user']);

    await _apiClient.storage.write(key: ApiConstants.keyToken, value: token);
    await _apiClient.storage.write(
      key: ApiConstants.keyUser,
      value: jsonEncode(loggedInUser.toJson()),
    );
    user.value = loggedInUser;
  }

  Future<bool> login(String email, String password) async {
    isLoading.value = true;
    errorMessage.value = null;
    fieldErrors.clear();
    try {
      final response = await _apiClient.dio.post('/login', data: {
        'email': email,
        'password': password,
      });

      if (response.data['success'] == true) {
        await _saveAuthSession(Map<String, dynamic>.from(response.data['data']));
        isLoading.value = false;
        return true;
      } else {
        errorMessage.value = response.data['message'] ?? 'Login gagal';
        isLoading.value = false;
        return false;
      }
    } on DioException catch (e) {
      final apiError = ApiException.fromDioException(e);
      errorMessage.value = apiError.message;
      fieldErrors.assignAll(apiError.fieldErrors);
      isLoading.value = false;
      return false;
    } catch (e) {
      errorMessage.value = e.toString();
      isLoading.value = false;
      return false;
    }
  }

  Future<GoogleAuthResult> loginWithGoogle() async {
    isLoading.value = true;
    errorMessage.value = null;
    fieldErrors.clear();
    try {
      final account = await _googleSignIn.signIn();
      if (account == null) {
        isLoading.value = false;
        return GoogleAuthResult.cancelled;
      }

      final auth = await account.authentication;
      if (auth.idToken == null && auth.accessToken == null) {
        errorMessage.value = 'Gagal mendapatkan token autentikasi Google.';
        isLoading.value = false;
        return GoogleAuthResult.failed;
      }

      final response = await _apiClient.dio.post('/auth/google', data: {
        if (auth.idToken != null) 'id_token': auth.idToken,
        if (auth.accessToken != null) 'access_token': auth.accessToken,
      });

      if (response.data['success'] == true) {
        pendingGoogleLink.value = null;
        final data = Map<String, dynamic>.from(response.data['data']);
        await _saveAuthSession(data);
        final needComplete = (data['needs_profile_completion'] == true) || needsProfileCompletion();
        isLoading.value = false;
        return needComplete ? GoogleAuthResult.needsProfileCompletion : GoogleAuthResult.success;
      } else {
        errorMessage.value = response.data['message'] ?? 'Login Google gagal';
        isLoading.value = false;
        return GoogleAuthResult.failed;
      }
    } on DioException catch (e) {
      final resData = e.response?.data;
      if (e.response?.statusCode == 409 &&
          resData is Map &&
          resData['code'] == 'ACCOUNT_LINK_REQUIRED' &&
          resData['data'] is Map) {
        pendingGoogleLink.value = Map<String, dynamic>.from(resData['data'] as Map);
        errorMessage.value = resData['message']?.toString();
        isLoading.value = false;
        return GoogleAuthResult.needsLinking;
      }
      errorMessage.value = ApiException.fromDioException(e).message;
      isLoading.value = false;
      return GoogleAuthResult.failed;
    } catch (e) {
      final raw = e.toString();
      if (raw.contains('people.googleapis.com') || raw.contains('SERVICE_DISABLED')) {
        errorMessage.value =
            'Google People API belum aktif di Google Cloud Console project Anda. Aktifkan People API lalu coba lagi.';
      } else {
        errorMessage.value = raw.length > 160 ? '${raw.substring(0, 160)}...' : raw;
      }
      isLoading.value = false;
      return GoogleAuthResult.failed;
    }
  }

  Future<bool> linkGoogleAccount({
    required String password,
    required bool consent,
  }) async {
    final pending = pendingGoogleLink.value;
    if (pending == null || pending['link_ticket'] == null) {
      errorMessage.value = 'Sesi verifikasi Google tidak ditemukan. Silakan ulangi login Google.';
      return false;
    }

    isLoading.value = true;
    errorMessage.value = null;
    fieldErrors.clear();
    try {
      final response = await _apiClient.dio.post('/auth/google/link', data: {
        'link_ticket': pending['link_ticket'],
        'password': password,
        'consent': consent,
      });

      if (response.data['success'] == true) {
        pendingGoogleLink.value = null;
        await _saveAuthSession(Map<String, dynamic>.from(response.data['data']));
        isLoading.value = false;
        return true;
      } else {
        errorMessage.value = response.data['message'] ?? 'Gagal mengaitkan akun Google.';
        isLoading.value = false;
        return false;
      }
    } on DioException catch (e) {
      final apiError = ApiException.fromDioException(e);
      errorMessage.value = apiError.message;
      fieldErrors.assignAll(apiError.fieldErrors);
      isLoading.value = false;
      return false;
    } catch (e) {
      errorMessage.value = e.toString();
      isLoading.value = false;
      return false;
    }
  }

  void cancelPendingGoogleLink() {
    pendingGoogleLink.value = null;
    fieldErrors.clear();
    errorMessage.value = null;
  }

  Future<bool> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
    required String phone,
    required String address,
  }) async {
    isLoading.value = true;
    errorMessage.value = null;
    fieldErrors.clear();
    try {
      final response = await _apiClient.dio.post('/register', data: {
        'name': name,
        'email': email,
        'password': password,
        'password_confirmation': passwordConfirmation,
        'phone': phone,
        'address': address,
      });

      if (response.data['success'] == true) {
        await _saveAuthSession(Map<String, dynamic>.from(response.data['data']));
        isLoading.value = false;
        return true;
      } else {
        errorMessage.value = response.data['message'] ?? 'Registrasi gagal';
        isLoading.value = false;
        return false;
      }
    } on DioException catch (e) {
      final apiError = ApiException.fromDioException(e);
      errorMessage.value = apiError.message;
      fieldErrors.assignAll(apiError.fieldErrors);
      isLoading.value = false;
      return false;
    } catch (e) {
      errorMessage.value = e.toString();
      isLoading.value = false;
      return false;
    }
  }

  Future<bool> completeProfile({
    required String phone,
    required String address,
  }) async {
    isLoading.value = true;
    errorMessage.value = null;
    fieldErrors.clear();
    try {
      final response = await _apiClient.dio.put('/profile', data: {
        'phone': phone,
        'address': address,
      });

      if (response.data['success'] == true && response.data['data'] != null) {
        final updated = UserModel.fromJson(response.data['data']);
        await updateUser(updated);
        isLoading.value = false;
        return true;
      } else {
        errorMessage.value = response.data['message'] ?? 'Gagal menyimpan profil.';
        isLoading.value = false;
        return false;
      }
    } on DioException catch (e) {
      final apiError = ApiException.fromDioException(e);
      errorMessage.value = apiError.message;
      fieldErrors.assignAll(apiError.fieldErrors);
      isLoading.value = false;
      return false;
    } catch (e) {
      errorMessage.value = e.toString();
      isLoading.value = false;
      return false;
    }
  }

  Future<void> updateUser(UserModel updatedUser) async {
    await _apiClient.storage.write(
      key: ApiConstants.keyUser,
      value: jsonEncode(updatedUser.toJson()),
    );
    user.value = updatedUser;
  }

  Future<void> handleSessionExpired() async {
    user.value = null;
    isLoading.value = false;
    errorMessage.value = 'Sesi Anda telah berakhir. Silakan login kembali.';
  }

  Future<void> logout() async {
    try {
      await _apiClient.dio.post('/logout');
    } catch (_) {}
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    await _apiClient.storage.delete(key: ApiConstants.keyToken);
    await _apiClient.storage.delete(key: ApiConstants.keyUser);
    pendingGoogleLink.value = null;
    fieldErrors.clear();
    user.value = null;
    isLoading.value = false;
    errorMessage.value = null;
  }
}
