class SkyConversation {
  const SkyConversation({
    required this.id,
    required this.type,
    required this.directKey,
    required this.createdAt,
    required this.updatedAt,
  });

  factory SkyConversation.fromJson(Map<String, Object?> json) {
    return SkyConversation(
      id: json['id'] as String? ?? '',
      type: json['type'] as String? ?? 'direct',
      directKey: json['direct_key'] as String? ?? '',
      createdAt: _readDate(json['created_at']),
      updatedAt: _readDate(json['updated_at']),
    );
  }

  final String id;
  final String type;
  final String directKey;
  final DateTime createdAt;
  final DateTime updatedAt;
}

class SkyMessage {
  const SkyMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.body,
    required this.createdAt,
    this.imagePath,
    this.imageUrl,
    this.cloudType,
    this.cloudName,
    this.sourceCaptureId,
    this.isDeleted = false,
  });

  factory SkyMessage.fromJson(Map<String, Object?> json) {
    return SkyMessage(
      id: json['id'] as String? ?? '',
      conversationId: json['conversation_id'] as String? ?? '',
      senderId: json['sender_id'] as String? ?? '',
      body: json['body'] as String? ?? '',
      imagePath: json['image_path'] as String?,
      cloudType: json['cloud_type'] as String?,
      cloudName: json['cloud_name'] as String?,
      sourceCaptureId: json['source_capture_id'] as String?,
      isDeleted: json['is_deleted'] as bool? ?? false,
      createdAt: _readDate(json['created_at']),
    );
  }

  final String id;
  final String conversationId;
  final String senderId;
  final String body;
  final String? imagePath;
  final String? imageUrl;
  final String? cloudType;
  final String? cloudName;
  final String? sourceCaptureId;
  final bool isDeleted;
  final DateTime createdAt;

  SkyMessage copyWith({
    String? imageUrl,
  }) {
    return SkyMessage(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      body: body,
      imagePath: imagePath,
      imageUrl: imageUrl ?? this.imageUrl,
      cloudType: cloudType,
      cloudName: cloudName,
      sourceCaptureId: sourceCaptureId,
      isDeleted: isDeleted,
      createdAt: createdAt,
    );
  }
}

DateTime _readDate(Object? value) {
  return DateTime.tryParse(value as String? ?? '') ??
      DateTime.fromMillisecondsSinceEpoch(0);
}
