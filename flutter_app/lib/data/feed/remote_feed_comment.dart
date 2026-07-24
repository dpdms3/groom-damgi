class RemoteFeedComment {
  const RemoteFeedComment({
    required this.id,
    required this.postId,
    required this.userId,
    required this.authorName,
    required this.body,
    required this.createdAt,
    required this.updatedAt,
    this.isHidden = false,
  });

  factory RemoteFeedComment.fromJson(Map<String, Object?> json) {
    return RemoteFeedComment(
      id: json['id'] as String? ?? '',
      postId: json['post_id'] as String? ?? '',
      userId: json['user_id'] as String? ?? '',
      authorName: json['author_name'] as String? ?? '하늘님',
      body: json['body'] as String? ?? '',
      isHidden: json['is_hidden'] as bool? ?? false,
      createdAt: _readDate(json['created_at']),
      updatedAt: _readDate(json['updated_at']),
    );
  }

  final String id;
  final String postId;
  final String userId;
  final String authorName;
  final String body;
  final bool isHidden;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toInsertJson() {
    return {
      'post_id': postId,
      'user_id': userId,
      'author_name': authorName,
      'body': body,
      'is_hidden': false,
    };
  }
}

DateTime _readDate(Object? value) {
  return DateTime.tryParse(value as String? ?? '') ??
      DateTime.fromMillisecondsSinceEpoch(0);
}
