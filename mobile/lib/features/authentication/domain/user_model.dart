class UserModel {
  final String id;
  final String username;
  final String displayName;
  final String email;
  final String? profileImage;
  final bool isOnline;
  final DateTime lastSeenAt;
  final DateTime createdAt;

  const UserModel({
    required this.id,
    required this.username,
    required this.displayName,
    required this.email,
    this.profileImage,
    required this.isOnline,
    required this.lastSeenAt,
    required this.createdAt,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] as String,
      username: json['username'] as String,
      displayName: json['display_name'] as String,
      email: json['email'] as String,
      profileImage: json['profile_image'] as String?,
      isOnline: json['is_online'] as bool? ?? false,
      lastSeenAt: DateTime.parse(json['last_seen_at'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}
