import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'feed_repository.dart';
import 'remote_feed_comment.dart';
import 'remote_feed_post.dart';

DateTime _dateOnlyFrom(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}

String _formatDateOnly(DateTime date) {
  final value = _dateOnlyFrom(date);
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  return '${value.year}-$month-$day';
}

class SupabaseFeedRepository implements FeedRepository {
  const SupabaseFeedRepository({
    required SupabaseClient client,
    this.feedTable = 'feed_posts',
    this.feedLikeTable = 'feed_post_likes',
    this.feedCommentTable = 'feed_comments',
    this.feedImageBucket = 'feed-images',
  }) : _client = client;

  final SupabaseClient _client;
  final String feedTable;
  final String feedLikeTable;
  final String feedCommentTable;
  final String feedImageBucket;

  String publicImageUrl(String imagePath) {
    final uri = Uri.tryParse(imagePath);
    if (uri != null && uri.hasScheme) {
      return imagePath;
    }
    return _client.storage.from(feedImageBucket).getPublicUrl(imagePath);
  }

  @override
  Future<List<RemoteFeedPost>> fetchPublicFeed({
    required DateTime feedDate,
  }) async {
    final rows = await _client
        .from(feedTable)
        .select()
        .eq('is_hidden', false)
        .eq('feed_date', _formatDateOnly(feedDate))
        .order('created_at', ascending: false);

    return rows
        .whereType<Map<String, Object?>>()
        .map(RemoteFeedPost.fromJson)
        .where((post) => post.id.isNotEmpty)
        .toList(growable: false);
  }

  @override
  Future<RemoteFeedPost?> fetchMyFeedPost({
    required String userId,
    required DateTime feedDate,
  }) async {
    final row = await _client
        .from(feedTable)
        .select()
        .eq('user_id', userId)
        .eq('feed_date', _formatDateOnly(feedDate))
        .maybeSingle();

    if (row == null) {
      return null;
    }
    return RemoteFeedPost.fromJson(row);
  }

  @override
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
  }) async {
    final now = DateTime.now().toUtc();
    final post = RemoteFeedPost(
      id: '',
      userId: userId,
      caption: caption,
      imagePath: imagePath,
      feedDate: _dateOnlyFrom(feedDate),
      authorName: authorName,
      cloudType: cloudType,
      cloudName: cloudName,
      locationLabel: locationLabel,
      scoreTotal: scoreTotal,
      cropX: cropX,
      cropY: cropY,
      createdAt: now,
      updatedAt: now,
    );

    final row = await _client
        .from(feedTable)
        .upsert(
          post.toUpsertJson(),
          onConflict: 'user_id,feed_date',
        )
        .select()
        .single();

    return RemoteFeedPost.fromJson(row);
  }

  @override
  Future<RemoteFeedPost?> updateMyFeedPostText({
    required String userId,
    required DateTime feedDate,
    required String caption,
    required String authorName,
  }) async {
    final row = await _client
        .from(feedTable)
        .update({
          'caption': caption,
          'author_name': authorName,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('user_id', userId)
        .eq('feed_date', _formatDateOnly(feedDate))
        .select()
        .maybeSingle();

    if (row == null) {
      return null;
    }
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
  Future<Map<String, int>> fetchFeedCommentCounts({
    required List<String> postIds,
  }) async {
    if (postIds.isEmpty) {
      return const {};
    }

    final uniquePostIds = postIds.toSet().toList(growable: false);
    final rows = await _client
        .from(feedCommentTable)
        .select('post_id')
        .eq('is_hidden', false)
        .inFilter('post_id', uniquePostIds);

    final countsByPostId = <String, int>{
      for (final postId in uniquePostIds) postId: 0,
    };
    for (final row in rows.whereType<Map<String, Object?>>()) {
      final postId = row['post_id'] as String?;
      if (postId == null || !countsByPostId.containsKey(postId)) {
        continue;
      }
      countsByPostId[postId] = countsByPostId[postId]! + 1;
    }
    return countsByPostId;
  }

  @override
  Future<List<RemoteFeedComment>> fetchFeedComments({
    required String postId,
  }) async {
    final rows = await _client
        .from(feedCommentTable)
        .select()
        .eq('post_id', postId)
        .eq('is_hidden', false)
        .order('created_at', ascending: true);

    return rows
        .whereType<Map<String, Object?>>()
        .map(RemoteFeedComment.fromJson)
        .where((comment) => comment.id.isNotEmpty && comment.body.isNotEmpty)
        .toList(growable: false);
  }

  @override
  Future<RemoteFeedComment> createFeedComment({
    required String postId,
    required String userId,
    required String authorName,
    required String body,
  }) async {
    final comment = RemoteFeedComment(
      id: '',
      postId: postId,
      userId: userId,
      authorName: authorName,
      body: body,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    final row = await _client
        .from(feedCommentTable)
        .insert(comment.toInsertJson())
        .select()
        .single();

    return RemoteFeedComment.fromJson(row);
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
