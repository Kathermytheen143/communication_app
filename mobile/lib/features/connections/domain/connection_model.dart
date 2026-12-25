class PeerUserSummary {
  final String id;
  final String username;
  final String displayName;
  final String? profileImage;
  final bool isOnline;

  const PeerUserSummary({
    required this.id,
    required this.username,
    required this.displayName,
    this.profileImage,
    required this.isOnline,
  });

  factory PeerUserSummary.fromJson(Map<String, dynamic> json) {
    return PeerUserSummary(
      id: json['id'] as String,
      username: json['username'] as String,
      displayName: json['display_name'] as String,
      profileImage: json['profile_image'] as String?,
      isOnline: json['is_online'] as bool? ?? false,
    );
  }
}

class UserSearchItem {
  final String id;
  final String username;
  final String displayName;
  final String? profileImage;
  final bool isOnline;
  final String connectionStatus; // none | pending_sent | pending_received | accepted
  final String? connectionId;
  final String? directRoomId;

  const UserSearchItem({
    required this.id,
    required this.username,
    required this.displayName,
    this.profileImage,
    required this.isOnline,
    required this.connectionStatus,
    this.connectionId,
    this.directRoomId,
  });

  factory UserSearchItem.fromJson(Map<String, dynamic> json) {
    return UserSearchItem(
      id: json['id'] as String,
      username: json['username'] as String,
      displayName: json['display_name'] as String,
      profileImage: json['profile_image'] as String?,
      isOnline: json['is_online'] as bool? ?? false,
      connectionStatus: json['connection_status'] as String? ?? 'none',
      connectionId: json['connection_id'] as String?,
      directRoomId: json['direct_room_id'] as String?,
    );
  }
}

class ConnectionItem {
  final String id;
  final String status;
  final String direction;
  final PeerUserSummary peer;
  final String? directRoomId;
  final DateTime createdAt;

  const ConnectionItem({
    required this.id,
    required this.status,
    required this.direction,
    required this.peer,
    this.directRoomId,
    required this.createdAt,
  });

  factory ConnectionItem.fromJson(Map<String, dynamic> json) {
    return ConnectionItem(
      id: json['id'] as String,
      status: json['status'] as String,
      direction: json['direction'] as String,
      peer: PeerUserSummary.fromJson(json['peer'] as Map<String, dynamic>),
      directRoomId: json['direct_room_id'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class ConnectionsOverview {
  final List<ConnectionItem> contacts;
  final List<ConnectionItem> incomingRequests;
  final List<ConnectionItem> outgoingRequests;

  const ConnectionsOverview({
    required this.contacts,
    required this.incomingRequests,
    required this.outgoingRequests,
  });

  factory ConnectionsOverview.fromJson(Map<String, dynamic> json) {
    return ConnectionsOverview(
      contacts: (json['contacts'] as List<dynamic>? ?? [])
          .map((e) => ConnectionItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      incomingRequests: (json['incoming_requests'] as List<dynamic>? ?? [])
          .map((e) => ConnectionItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      outgoingRequests: (json['outgoing_requests'] as List<dynamic>? ?? [])
          .map((e) => ConnectionItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class DirectRoomInfo {
  final String roomId;
  final String roomCode;
  final PeerUserSummary peer;

  const DirectRoomInfo({
    required this.roomId,
    required this.roomCode,
    required this.peer,
  });

  factory DirectRoomInfo.fromJson(Map<String, dynamic> json) {
    return DirectRoomInfo(
      roomId: json['room_id'] as String,
      roomCode: json['room_code'] as String,
      peer: PeerUserSummary.fromJson(json['peer'] as Map<String, dynamic>),
    );
  }
}
