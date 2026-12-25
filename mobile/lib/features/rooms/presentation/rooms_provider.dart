import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:private_connect/features/rooms/data/room_repository.dart';
import 'package:private_connect/features/rooms/domain/room_model.dart';

final myRoomsProvider = FutureProvider.autoDispose<List<RoomModel>>((ref) async {
  return ref.watch(roomRepositoryProvider).getMyRooms();
});

final roomDetailProvider =
    FutureProvider.autoDispose.family<RoomModel, String>((ref, roomId) async {
  return ref.watch(roomRepositoryProvider).getRoomDetails(roomId);
});
