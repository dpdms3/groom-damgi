class RemoteFeedPost {
  const RemoteFeedPost({
    required this.id,
    required this.userId,
    required this.caption,
    required this.imagePath,
    required this.createdAt,
    required this.updatedAt,
    this.sourceCaptureId,
    this.cloudType,
    this.cloudName,
    this.locationLabel,
    this.scoreTotal,
    this.authorName = '하늘님',
    this.likeCount = 0,
    this.likedByMe = false,
    this.isHidden = false,
  });

  factory RemoteFeedPost.fromJson(Map<String, Object?> json) {
    return RemoteFeedPost(
      id: json['id'] as String? ?? '',
      userId: json['user_id'] as String? ?? '',
      caption: json['caption'] as String? ?? '',
      imagePath: json['image_path'] as String? ?? '',
      sourceCaptureId: json['source_capture_id'] as String? ??
          _sourceCaptureIdFromImagePath(json['image_path'] as String?),
      cloudType: json['cloud_type'] as String?,
      cloudName: json['cloud_name'] as String?,
      locationLabel: json['location_label'] as String?,
      scoreTotal: _readInt(json['score_total']),
      authorName: json['author_name'] as String? ?? '하늘님',
      likeCount: _readInt(json['like_count']) ?? 0,
      likedByMe: json['liked_by_me'] as bool? ?? false,
      isHidden: json['is_hidden'] as bool? ?? false,
      createdAt: _readDate(json['created_at']),
      updatedAt: _readDate(json['updated_at']),
    );
  }

  final String id;
  final String userId;
  final String caption;
  final String imagePath;
  final String? sourceCaptureId;
  final String? cloudType;
  final String? cloudName;
  final String? locationLabel;
  final int? scoreTotal;
  final String authorName;
  final int likeCount;
  final bool likedByMe;
  final bool isHidden;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toUpsertJson() {
    return {
      'user_id': userId,
      'caption': caption,
      'image_path': imagePath,
      'cloud_type': cloudType,
      'cloud_name': cloudName,
      'location_label': locationLabel,
      'score_total': scoreTotal,
      'is_hidden': false,
      'updated_at': updatedAt.toIso8601String(),
    };
  }
}

String? _sourceCaptureIdFromImagePath(String? imagePath) {
  final value = imagePath?.trim();
  if (value == null || value.isEmpty) {
    return null;
  }

  final uri = Uri.tryParse(value);
  final lastSegment = uri != null && uri.pathSegments.isNotEmpty
      ? uri.pathSegments.last
      : value;
  final dotIndex = lastSegment.lastIndexOf('.');
  final fileName =
      dotIndex <= 0 ? lastSegment : lastSegment.substring(0, dotIndex);
  if (fileName.startsWith('feed_capture-')) {
    return fileName.substring('feed_'.length);
  }
  if (fileName.startsWith('capture-')) {
    return fileName;
  }
  return null;
}

DateTime _readDate(Object? value) {
  return DateTime.tryParse(value as String? ?? '') ??
      DateTime.fromMillisecondsSinceEpoch(0);
}

int? _readInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return null;
}
