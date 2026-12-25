class MessageModel {
  final String id;
  final String roomId;
  final String senderId;
  final String senderUsername;
  final String senderDisplayName;
  final String? senderProfileImage;
  final String message;
  final String messageType;
  final DateTime createdAt;
  final bool isDelivered;

  const MessageModel({
    required this.id,
    required this.roomId,
    required this.senderId,
    required this.senderUsername,
    required this.senderDisplayName,
    this.senderProfileImage,
    required this.message,
    required this.messageType,
    required this.createdAt,
    this.isDelivered = true,
  });

  factory MessageModel.fromJson(Map<String, dynamic> json) {
    return MessageModel(
      id: json['id'] as String,
      roomId: json['room_id'] as String,
      senderId: json['sender_id'] as String,
      senderUsername: json['sender_username'] as String,
      senderDisplayName: json['sender_display_name'] as String,
      senderProfileImage: json['sender_profile_image'] as String?,
      message: json['message'] as String,
      messageType: json['message_type'] as String? ?? 'text',
      createdAt: DateTime.parse(json['created_at'] as String),
      isDelivered: true,
    );
  }
}
