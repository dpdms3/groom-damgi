import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'feed_repository.dart';
import 'remote_feed_post.dart';

class SupabaseFeedRepository implements FeedRepository {
  const SupabaseFeedRepository({
    required SupabaseClient client,
    this.feedTable = 'feed_posts',
    this.feedLikeTable = 'feed_post_likes',
    this.feedImageBucket = 'feed-images',
  }) : _client = client;

  final SupabaseClient _client;
  final String feedTable;
  final String feedLikeTable;
  final String feedImageBucket;

  String publicImageUrl(String imagePath) {
    final uri = Uri.tryParse(imagePath);
    if (uri != null && uri.hasScheme) {
      return imagePath;
    }
    return _client.storage.from(feedImageBucket).getPublicUrl(imagePath);
  }

  @override
  Future<List<RemoteFeedPost>> fetchPublicFeed() async {
    final rows = await _client
        .from(feedTable)
        .select()
        .eq('is_hidden', false)
        .order('updated_at', ascending: false);

    return rows
        .whereType<Map<String, Object?>>()
        .map(RemoteFeedPost.fromJson)
        .where((post) => post.id.isNotEmpty)
        .toList(growable: false);
  }

  @override
  Future<RemoteFeedPost?> fetchMyFeedPost({
    required String userId,
  }) async {
    final row = await _client
        .from(feedTable)
        .select()
        .eq('user_id', userId)
        .maybeSingle();

    if (row == null) {
      return null;
    }
    return RemoteFeedPost.fromJson(row);
  }

  @override
  Future<RemoteFeedPost> upsertMyFeedPost({
    required String userId,
    required String imagePath,
    required String caption,
    String? cloudType,
    String? cloudName,
    String? locationLabel,
    int? scoreTotal,
  }) async {
    final now = DateTime.now();
    final post = RemoteFeedPost(
      id: '',
      userId: userId,
      caption: caption,
      imagePath: imagePath,
      cloudType: cloudType,
      cloudName: cloudName,
      locationLabel: locationLabel,
      scoreTotal: scoreTotal,
      createdAt: now,
      updatedAt: now,
    );

    final row = await _client
        .from(feedTable)
        .upsert(
          post.toUpsertJson(),
          onConflict: 'user_id',
        )
        .select()
        .single();

    return RemoteFeedPost.fromJson(row);
  }

  @override
  Future<Map<String, FeedPostLikeState>> fetchFeedPostLikeStates({
    required List<String> postIds,
    required String userId,
  }) async {
    if (postIds.isEmpty) {
      return const {};
    }

    final uniquePostIds = postIds.toSet().toList(growable: false);
    final rows = await _client
        .from(feedLikeTable)
        .select('post_id,user_id')
        .inFilter('post_id', uniquePostIds);

    final countsByPostId = <String, int>{
      for (final postId in uniquePostIds) postId: 0,
    };
    final likedByMePostIds = <String>{};

    for (final row in rows.whereType<Map<String, Object?>>()) {
      final postId = row['post_id'] as String?;
      if (postId == null || !countsByPostId.containsKey(postId)) {
        continue;
      }
      countsByPostId[postId] = countsByPostId[postId]! + 1;
      if (row['user_id'] == userId) {
        likedByMePostIds.add(postId);
      }
    }

    return {
      for (final postId in uniquePostIds)
        postId: FeedPostLikeState(
          likeCount: countsByPostId[postId] ?? 0,
          likedByMe: likedByMePostIds.contains(postId),
        ),
    };
  }

  @override
  Future<FeedPostLikeState> setFeedPostLiked({
    required String postId,
    required String userId,
    required bool liked,
  }) async {
    if (liked) {
      await _client.from(feedLikeTable).upsert(
        {
          'post_id': postId,
          'user_id': userId,
        },
        onConflict: 'post_id,user_id',
        ignoreDuplicates: true,
      );
    } else {
      await _client
          .from(feedLikeTable)
          .delete()
          .eq('post_id', postId)
          .eq('user_id', userId);
    }

    final states = await fetchFeedPostLikeStates(
      postIds: [postId],
      userId: userId,
    );
    return states[postId] ??
        const FeedPostLikeState(
          likeCount: 0,
          likedByMe: false,
        );
  }

  @override
  Future<String> uploadFeedImage({
    required String userId,
    required String fileName,
    required Uint8List bytes,
    String contentType = 'image/jpeg',
  }) async {
    final normalizedName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final path = '$userId/$normalizedName';
    await _client.storage.from(feedImageBucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: contentType,
            upsert: true,
          ),
        );
    return path;
  }
}
