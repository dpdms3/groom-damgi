import 'dart:typed_data';

import 'remote_feed_comment.dart';
import 'remote_feed_post.dart';

class FeedPostLikeState {
  const FeedPostLikeState({
    required this.likeCount,
    required this.likedByMe,
  });

  final int likeCount;
  final bool likedByMe;
}

abstract class FeedRepository {
  Future<List<RemoteFeedPost>> fetchPublicFeed({
    required DateTime feedDate,
  });

  Future<RemoteFeedPost?> fetchMyFeedPost({
    required String userId,
    required DateTime feedDate,
  });

  Future<RemoteFeedPost> upsertMyFeedPost({
    required String userId,
    required DateTime feedDate,
    required String imagePath,
    required String caption,
    required String authorName,
    String? cloudType,
    String? cloudName,
    String? locationLabel,
    int? scoreTotal,
    double cropX = 0,
    double cropY = 0,
  });

  Future<RemoteFeedPost?> updateMyFeedPostText({
    required String userId,
    required DateTime feedDate,
    required String caption,
    required String authorName,
  });

  Future<Map<String, FeedPostLikeState>> fetchFeedPostLikeStates({
    required List<String> postIds,
    required String userId,
  });

  Future<FeedPostLikeState> setFeedPostLiked({
    required String postId,
    required String userId,
    required bool liked,
  });

  Future<Map<String, int>> fetchFeedCommentCounts({
    required List<String> postIds,
  });

  Future<List<RemoteFeedComment>> fetchFeedComments({
    required String postId,
  });

  Future<RemoteFeedComment> createFeedComment({
    required String postId,
    required String userId,
    required String authorName,
    required String body,
  });

  Future<String> uploadFeedImage({
    required String userId,
    required String fileName,
    required Uint8List bytes,
    String contentType = 'image/jpeg',
  });
}
