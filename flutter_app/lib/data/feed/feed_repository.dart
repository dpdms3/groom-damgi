import 'dart:typed_data';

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
  Future<List<RemoteFeedPost>> fetchPublicFeed();

  Future<RemoteFeedPost?> fetchMyFeedPost({
    required String userId,
  });

  Future<RemoteFeedPost> upsertMyFeedPost({
    required String userId,
    required String imagePath,
    required String caption,
    String? cloudType,
    String? cloudName,
    String? locationLabel,
    int? scoreTotal,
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

  Future<String> uploadFeedImage({
    required String userId,
    required String fileName,
    required Uint8List bytes,
    String contentType = 'image/jpeg',
  });
}
