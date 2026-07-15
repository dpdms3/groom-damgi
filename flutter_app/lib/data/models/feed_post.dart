class FeedPost {
  const FeedPost({
    required this.id,
    required this.sourceCaptureId,
    required this.createdAt,
    required this.caption,
    this.ownerId = 'local-current-user',
    this.authorName = '나',
    this.likeCount = 0,
    this.likedByMe = false,
  });

  factory FeedPost.fromJson(Map<String, Object?> json) {
    return FeedPost(
      id: json['id'] as String? ?? '',
      sourceCaptureId: json['sourceCaptureId'] as String? ?? '',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      caption: json['caption'] as String? ?? '',
      ownerId: json['ownerId'] as String? ?? 'local-current-user',
      authorName: json['authorName'] as String? ?? '나',
      likeCount: json['likeCount'] as int? ?? 0,
      likedByMe: json['likedByMe'] as bool? ?? false,
    );
  }

  final String id;
  final String sourceCaptureId;
  final DateTime createdAt;
  final String caption;
  final String ownerId;
  final String authorName;
  final int likeCount;
  final bool likedByMe;

  FeedPost copyWith({
    String? sourceCaptureId,
    DateTime? createdAt,
    String? caption,
    String? ownerId,
    String? authorName,
    int? likeCount,
    bool? likedByMe,
  }) {
    return FeedPost(
      id: id,
      sourceCaptureId: sourceCaptureId ?? this.sourceCaptureId,
      createdAt: createdAt ?? this.createdAt,
      caption: caption ?? this.caption,
      ownerId: ownerId ?? this.ownerId,
      authorName: authorName ?? this.authorName,
      likeCount: likeCount ?? this.likeCount,
      likedByMe: likedByMe ?? this.likedByMe,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'sourceCaptureId': sourceCaptureId,
      'createdAt': createdAt.toIso8601String(),
      'caption': caption,
      'ownerId': ownerId,
      'authorName': authorName,
      'likeCount': likeCount,
      'likedByMe': likedByMe,
    };
  }
}
