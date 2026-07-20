import 'dart:typed_data';

import 'remote_feed_post.dart';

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

  Future<void> hideMyFeedPost({
    required String userId,
  });

  Future<String> uploadFeedImage({
    required String userId,
    required String fileName,
    required Uint8List bytes,
    String contentType = 'image/jpeg',
  });
}
