import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'feed_repository.dart';
import 'remote_feed_post.dart';

class SupabaseFeedRepository implements FeedRepository {
  const SupabaseFeedRepository({
    required SupabaseClient client,
    this.feedTable = 'feed_posts',
    this.feedImageBucket = 'feed-images',
  }) : _client = client;

  final SupabaseClient _client;
  final String feedTable;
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
  Future<void> hideMyFeedPost({
    required String userId,
  }) async {
    await _client.from(feedTable).update({
      'is_hidden': true,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('user_id', userId);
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
