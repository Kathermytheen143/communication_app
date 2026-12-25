import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:private_connect/core/network/api_client.dart';
import 'package:private_connect/features/chat/domain/message_model.dart';

class ChatRepository {
  final ApiClient _apiClient;

  ChatRepository(this._apiClient);

  Future<List<MessageModel>> fetchMessages(String roomId, {int limit = 60}) async {
    try {
      final resp = await _apiClient.dio.get(
        '/api/rooms/$roomId/messages',
        queryParameters: {'limit': limit, 'offset': 0},
      );
      final list = resp.data['messages'] as List<dynamic>? ?? [];
      return list
          .map((e) => MessageModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }

  Future<MessageModel> sendMessage(String roomId, String text) async {
    try {
      final resp = await _apiClient.dio.post(
        '/api/rooms/$roomId/messages',
        data: {'message': text.trim(), 'message_type': 'text'},
      );
      return MessageModel.fromJson(resp.data as Map<String, dynamic>);
    } catch (e) {
      throw ApiClient.parseError(e);
    }
  }
}

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository(ref.watch(apiClientProvider));
});
