// Controller GetX untuk status login, register, logout, dan profil pengguna aktif.
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:get/get.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../Inti/Konstanta/KonstantaApi.dart';
import '../../Inti/Jaringan/KlienApi.dart';
import '../../Inti/Jaringan/EksepsiApi.dart';
import '../../Fitur/Autentikasi/Model/ModelPengguna.dart';

class AuthController extends GetxController {
  static AuthController get to => Get.find<AuthController>();

  final ApiClient _apiClient = ApiClient();
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: const ['email', 'profile'],
    clientId: kIsWeb ? ApiConstants.googleWebClientId : null,
    serverClientId: kIsWeb ? null : ApiConstants.googleWebClientId,
  );

  final Rxn<UserModel> user = Rxn<UserModel>();
  final RxBool isLoading = false.obs;
  final RxnString errorMessage = RxnString();

  bool get isAuthenticated => user.value != null;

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

        // Refresh profile from server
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
      errorMessage.value = ApiException.fromDioException(e).message;
      isLoading.value = false;
      return false;
    } catch (e) {
      errorMessage.value = e.toString();
      isLoading.value = false;
      return false;
    }
  }

  Future<bool> loginWithGoogle() async {
    isLoading.value = true;
    errorMessage.value = null;
    try {
      final account = await _googleSignIn.signIn();
      if (account == null) {
        isLoading.value = false;
        return false;
      }

      final auth = await account.authentication;
      if (auth.idToken == null && auth.accessToken == null) {
        errorMessage.value = 'Gagal mendapatkan token autentikasi Google.';
        isLoading.value = false;
        return false;
      }

      final response = await _apiClient.dio.post('/auth/google', data: {
        if (auth.idToken != null) 'id_token': auth.idToken,
        if (auth.accessToken != null) 'access_token': auth.accessToken,
      });

      if (response.data['success'] == true) {
        await _saveAuthSession(Map<String, dynamic>.from(response.data['data']));
        isLoading.value = false;
        return true;
      } else {
        errorMessage.value = response.data['message'] ?? 'Login Google gagal';
        isLoading.value = false;
        return false;
      }
    } on DioException catch (e) {
      errorMessage.value = ApiException.fromDioException(e).message;
      isLoading.value = false;
      return false;
    } catch (e) {
      final raw = e.toString();
      if (raw.contains('people.googleapis.com') || raw.contains('SERVICE_DISABLED')) {
        errorMessage.value =
            'Google People API belum aktif di Google Cloud Console project Anda. Aktifkan People API lalu coba lagi.';
      } else {
        errorMessage.value = raw.length > 160 ? '${raw.substring(0, 160)}...' : raw;
      }
      isLoading.value = false;
      return false;
    }
  }

  Future<bool> register({
    required String name,
    required String email,
    required String password,
    String? phone,
    String? address,
  }) async {
    isLoading.value = true;
    errorMessage.value = null;
    try {
      final response = await _apiClient.dio.post('/register', data: {
        'name': name,
        'email': email,
        'password': password,
        'password_confirmation': password,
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
      errorMessage.value = ApiException.fromDioException(e).message;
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
    user.value = null;
    isLoading.value = false;
    errorMessage.value = null;
  }
}

