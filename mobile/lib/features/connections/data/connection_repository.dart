import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:private_connect/core/network/api_client.dart';
import 'package:private_connect/features/connections/domain/connection_model.dart';

class ConnectionRepository {
  final ApiClient _apiClient;

  ConnectionRepository(this._apiClient);

  Future<List<UserSearchItem>> searchUsers(String query) async {
    final trimmed = query.trim();
    try {
      final resp = await _apiClient.dio.get(
        '/api/connections/search',
        queryParameters: {'q': trimmed},
      );
      final list = resp.data as List<dynamic>;
      return list
          .map((e) => UserSearchItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<ConnectionsOverview> getConnections() async {
    try {
      final resp = await _apiClient.dio.get('/api/connections');
      return ConnectionsOverview.fromJson(resp.data as Map<String, dynamic>);
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<ConnectionItem> sendRequest(String targetUserId) async {
    try {
      final resp = await _apiClient.dio.post(
        '/api/connections/request',
        data: {'target_user_id': targetUserId},
      );
      return ConnectionItem.fromJson(resp.data as Map<String, dynamic>);
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<ConnectionItem> acceptRequest(String connectionId) async {
    try {
      final resp = await _apiClient.dio.post('/api/connections/$connectionId/accept');
      return ConnectionItem.fromJson(resp.data as Map<String, dynamic>);
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<ConnectionItem> declineRequest(String connectionId) async {
    try {
      final resp = await _apiClient.dio.post('/api/connections/$connectionId/decline');
      return ConnectionItem.fromJson(resp.data as Map<String, dynamic>);
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<void> removeConnection(String connectionId) async {
    try {
      await _apiClient.dio.delete('/api/connections/$connectionId');
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<DirectRoomInfo> openDirectRoom(String peerUserId) async {
    try {
      final resp = await _apiClient.dio.post('/api/connections/$peerUserId/direct-room');
      return DirectRoomInfo.fromJson(resp.data as Map<String, dynamic>);
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }
}

final connectionRepositoryProvider = Provider<ConnectionRepository>((ref) {
  return ConnectionRepository(ref.watch(apiClientProvider));
});
