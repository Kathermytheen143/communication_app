class RoomMemberModel {
  final String id;
  final String roomId;
  final String userId;
  final String username;
  final String displayName;
  final String? profileImage;
  final bool isOnline;
  final String role;
  final DateTime joinedAt;

  const RoomMemberModel({
    required this.id,
    required this.roomId,
    required this.userId,
    required this.username,
    required this.displayName,
    this.profileImage,
    required this.isOnline,
    required this.role,
    required this.joinedAt,
  });

  factory RoomMemberModel.fromJson(Map<String, dynamic> json) {
    return RoomMemberModel(
      id: json['id'] as String,
      roomId: json['room_id'] as String,
      userId: json['user_id'] as String,
      username: json['username'] as String,
      displayName: json['display_name'] as String,
      profileImage: json['profile_image'] as String?,
      isOnline: json['is_online'] as bool? ?? false,
      role: json['role'] as String? ?? 'member',
      joinedAt: DateTime.parse(json['joined_at'] as String),
    );
  }
}

class RoomModel {
  final String id;
  final String roomCode;
  final String roomName;
  final String ownerId;
  final String ownerName;
  final bool isPrivate;
  final bool isLocked;
  final bool isActive;
  final DateTime createdAt;
  final DateTime expiresAt;
  final int memberCount;
  final List<RoomMemberModel> members;

  const RoomModel({
    required this.id,
    required this.roomCode,
    required this.roomName,
    required this.ownerId,
    required this.ownerName,
    required this.isPrivate,
    required this.isLocked,
    required this.isActive,
    required this.createdAt,
    required this.expiresAt,
    required this.memberCount,
    this.members = const [],
  });

  factory RoomModel.fromJson(Map<String, dynamic> json) {
    final rawMembers = json['members'] as List<dynamic>? ?? [];
    return RoomModel(
      id: json['id'] as String,
      roomCode: json['room_code'] as String,
      roomName: json['room_name'] as String,
      ownerId: json['owner_id'] as String,
      ownerName: json['owner_name'] as String? ?? 'Owner',
      isPrivate: json['is_private'] as bool? ?? true,
      isLocked: json['is_locked'] as bool? ?? false,
      isActive: json['is_active'] as bool? ?? true,
      createdAt: DateTime.parse(json['created_at'] as String),
      expiresAt: DateTime.parse(json['expires_at'] as String),
      memberCount: json['member_count'] as int? ?? rawMembers.length,
      members: rawMembers
          .map((e) => RoomMemberModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class LiveKitCredentials {
  final String token;
  final String livekitUrl;
  final String roomName;
  final String identity;
  final String displayName;
  final List<Map<String, dynamic>> iceServers;

  const LiveKitCredentials({
    required this.token,
    required this.livekitUrl,
    required this.roomName,
    required this.identity,
    required this.displayName,
    required this.iceServers,
  });

  factory LiveKitCredentials.fromJson(Map<String, dynamic> json) {
    final rawIce = json['ice_servers'] as List<dynamic>? ?? [];
    return LiveKitCredentials(
      token: json['token'] as String,
      livekitUrl: json['livekit_url'] as String,
      roomName: json['room_name'] as String,
      identity: json['identity'] as String,
      displayName: json['display_name'] as String,
      iceServers: rawIce.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
    );
  }
}
