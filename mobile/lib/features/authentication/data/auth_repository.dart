import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:private_connect/core/network/api_client.dart';
import 'package:private_connect/core/storage/secure_storage_service.dart';
import 'package:private_connect/features/authentication/domain/user_model.dart';

class AuthRepository {
  final ApiClient _apiClient;
  final SecureStorageService _storage;

  AuthRepository(this._apiClient, this._storage);

  Future<UserModel> register({
    required String username,
    required String displayName,
    required String email,
    required String password,
    String? profileImage,
  }) async {
    try {
      final resp = await _apiClient.dio.post('/api/auth/register', data: {
        'username': username.trim().toLowerCase(),
        'display_name': displayName.trim(),
        'email': email.trim(),
        'password': password,
        if (profileImage != null && profileImage.trim().isNotEmpty)
          'profile_image': profileImage.trim(),
      });
      final token = resp.data['access_token'] as String;
      await _storage.saveToken(token);
      return UserModel.fromJson(resp.data['user'] as Map<String, dynamic>);
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<UserModel> login({
    required String usernameOrEmail,
    required String password,
  }) async {
    try {
      final resp = await _apiClient.dio.post('/api/auth/login', data: {
        'username_or_email': usernameOrEmail.trim(),
        'password': password,
      });
      final token = resp.data['access_token'] as String;
      await _storage.saveToken(token);
      return UserModel.fromJson(resp.data['user'] as Map<String, dynamic>);
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<UserModel?> restoreSession() async {
    final token = await _storage.getToken();
    if (token == null || token.isEmpty) return null;
    try {
      final resp = await _apiClient.dio.get('/api/auth/me');
      return UserModel.fromJson(resp.data as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<UserModel> updateProfile({
    String? displayName,
    String? profileImage,
  }) async {
    try {
      final resp = await _apiClient.dio.put('/api/auth/profile', data: {
        if (displayName != null) 'display_name': displayName.trim(),
        if (profileImage != null) 'profile_image': profileImage.trim(),
      });
      return UserModel.fromJson(resp.data as Map<String, dynamic>);
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<void> logout() async {
    try {
      await _apiClient.dio.post('/api/auth/logout');
    } catch (_) {
      // Clear local token even if server is temporarily unreachable
    } finally {
      await _storage.deleteToken();
    }
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    ref.watch(apiClientProvider),
    ref.watch(secureStorageProvider),
  );
});
