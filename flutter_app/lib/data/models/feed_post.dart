class FeedPost {
  FeedPost({
    required this.id,
    required this.sourceCaptureId,
    required this.createdAt,
    required this.caption,
    DateTime? feedDate,
    this.ownerId = 'local-current-user',
    this.authorName = '나',
    this.likeCount = 0,
    this.likedByMe = false,
    this.cropX = 0,
    this.cropY = 0,
  }) : feedDate = feedDate ?? _dateOnlyFrom(createdAt);

  factory FeedPost.fromJson(Map<String, Object?> json) {
    final createdAt = DateTime.tryParse(json['createdAt'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0);
    return FeedPost(
      id: json['id'] as String? ?? '',
      sourceCaptureId: json['sourceCaptureId'] as String? ?? '',
      createdAt: createdAt,
      caption: json['caption'] as String? ?? '',
      feedDate: _readDateOnly(json['feedDate']) ?? _dateOnlyFrom(createdAt),
      ownerId: json['ownerId'] as String? ?? 'local-current-user',
      authorName: json['authorName'] as String? ?? '나',
      likeCount: json['likeCount'] as int? ?? 0,
      likedByMe: json['likedByMe'] as bool? ?? false,
      cropX: _readDouble(json['cropX']) ?? 0,
      cropY: _readDouble(json['cropY']) ?? 0,
    );
  }

  final String id;
  final String sourceCaptureId;
  final DateTime createdAt;
  final DateTime feedDate;
  final String caption;
  final String ownerId;
  final String authorName;
  final int likeCount;
  final bool likedByMe;
  final double cropX;
  final double cropY;

  FeedPost copyWith({
    String? sourceCaptureId,
    DateTime? createdAt,
    DateTime? feedDate,
    String? caption,
    String? ownerId,
    String? authorName,
    int? likeCount,
    bool? likedByMe,
    double? cropX,
    double? cropY,
  }) {
    return FeedPost(
      id: id,
      sourceCaptureId: sourceCaptureId ?? this.sourceCaptureId,
      createdAt: createdAt ?? this.createdAt,
      feedDate: feedDate ?? this.feedDate,
      caption: caption ?? this.caption,
      ownerId: ownerId ?? this.ownerId,
      authorName: authorName ?? this.authorName,
      likeCount: likeCount ?? this.likeCount,
      likedByMe: likedByMe ?? this.likedByMe,
      cropX: cropX ?? this.cropX,
      cropY: cropY ?? this.cropY,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'sourceCaptureId': sourceCaptureId,
      'createdAt': createdAt.toIso8601String(),
      'feedDate': _formatDateOnly(feedDate),
      'caption': caption,
      'ownerId': ownerId,
      'authorName': authorName,
      'likeCount': likeCount,
      'likedByMe': likedByMe,
      'cropX': cropX,
      'cropY': cropY,
    };
  }
}

DateTime _dateOnlyFrom(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}

DateTime? _readDateOnly(Object? value) {
  if (value is! String || value.isEmpty) {
    return null;
  }
  final date = DateTime.tryParse(value);
  if (date == null) {
    return null;
  }
  return _dateOnlyFrom(date);
}

String _formatDateOnly(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

double? _readDouble(Object? value) {
  if (value is double) {
    return value;
  }
  if (value is int) {
    return value.toDouble();
  }
  if (value is num) {
    return value.toDouble();
  }
  return null;
}
