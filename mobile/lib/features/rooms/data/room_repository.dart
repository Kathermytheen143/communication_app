import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:private_connect/core/network/api_client.dart';
import 'package:private_connect/features/rooms/domain/room_model.dart';

class RoomRepository {
  final ApiClient _apiClient;

  RoomRepository(this._apiClient);

  Future<RoomModel> createRoom({
    required String roomName,
    required bool isPrivate,
  }) async {
    try {
      final resp = await _apiClient.dio.post('/api/rooms/create', data: {
        'room_name': roomName.trim(),
        'is_private': isPrivate,
      });
      return RoomModel.fromJson(resp.data as Map<String, dynamic>);
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<RoomModel> joinRoom(String roomCode) async {
    try {
      final resp = await _apiClient.dio.post('/api/rooms/join', data: {
        'room_code': roomCode.trim(),
      });
      return RoomModel.fromJson(resp.data as Map<String, dynamic>);
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<List<RoomModel>> getMyRooms() async {
    try {
      final resp = await _apiClient.dio.get('/api/rooms/my-rooms');
      final list = resp.data as List<dynamic>;
      return list
          .map((e) => RoomModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<RoomModel> getRoomDetails(String roomId) async {
    try {
      final resp = await _apiClient.dio.get('/api/rooms/$roomId');
      return RoomModel.fromJson(resp.data as Map<String, dynamic>);
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<void> leaveRoom(String roomId) async {
    try {
      await _apiClient.dio.post('/api/rooms/$roomId/leave');
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<RoomModel> endRoom(String roomId) async {
    try {
      final resp = await _apiClient.dio.post('/api/rooms/$roomId/end');
      return RoomModel.fromJson(resp.data as Map<String, dynamic>);
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<RoomModel> lockRoom(String roomId, bool isLocked) async {
    try {
      final resp = await _apiClient.dio.post('/api/rooms/$roomId/lock', data: {
        'is_locked': isLocked,
      });
      return RoomModel.fromJson(resp.data as Map<String, dynamic>);
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<void> removeParticipant(String roomId, String userId) async {
    try {
      await _apiClient.dio.post('/api/rooms/$roomId/remove-participant', data: {
        'user_id': userId,
      });
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<LiveKitCredentials> getLiveKitToken(String roomId) async {
    try {
      final resp = await _apiClient.dio.post('/api/livekit/join', data: {
        'room_id': roomId,
      });
      return LiveKitCredentials.fromJson(resp.data as Map<String, dynamic>);
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<void> notifyLeaveLiveKit(String roomId) async {
    try {
      await _apiClient.dio.post('/api/livekit/leave', data: {
        'room_id': roomId,
      });
    } catch (_) {}
  }
}

final roomRepositoryProvider = Provider<RoomRepository>((ref) {
  return RoomRepository(ref.watch(apiClientProvider));
});
