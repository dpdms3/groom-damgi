import 'badge_progress.dart';
import 'cloud_dex_entry.dart';
import 'feed_post.dart';
import 'sky_capture.dart';

class AppState {
  const AppState({
    required this.captures,
    required this.badgeProgress,
    required this.sharedFeedPosts,
  });

  factory AppState.empty() {
    return const AppState(
      captures: [],
      badgeProgress: {},
      sharedFeedPosts: [],
    );
  }

  factory AppState.fromJson(Map<String, Object?> json) {
    final capturesJson = json['captures'];
    final badgesJson = json['badgeProgress'];
    final sharedFeedPostsJson = json['sharedFeedPosts'];

    return AppState(
      captures: capturesJson is List
          ? capturesJson
              .whereType<Map<String, Object?>>()
              .map(SkyCapture.fromJson)
              .toList(growable: false)
          : const [],
      badgeProgress: badgesJson is Map<String, Object?>
          ? badgesJson.map(
              (key, value) => MapEntry(
                key,
                value is Map<String, Object?>
                    ? BadgeProgress.fromJson(value)
                    : BadgeProgress(badgeId: key, earned: false),
              ),
            )
          : const {},
      sharedFeedPosts: sharedFeedPostsJson is List
          ? sharedFeedPostsJson
              .whereType<Map<String, Object?>>()
              .map(FeedPost.fromJson)
              .where((post) => post.id.isNotEmpty)
              .toList(growable: false)
          : const [],
    );
  }

  final List<SkyCapture> captures;
  final Map<String, BadgeProgress> badgeProgress;
  final List<FeedPost> sharedFeedPosts;

  int get capturedSkyCount => captures.length;

  Set<CloudType> get collectedCloudTypes {
    return captures.map((capture) => capture.cloudType).toSet();
  }

  int get collectedCloudCount => collectedCloudTypes.length;

  AppState copyWith({
    List<SkyCapture>? captures,
    Map<String, BadgeProgress>? badgeProgress,
    List<FeedPost>? sharedFeedPosts,
  }) {
    return AppState(
      captures: captures ?? this.captures,
      badgeProgress: badgeProgress ?? this.badgeProgress,
      sharedFeedPosts: sharedFeedPosts ?? this.sharedFeedPosts,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'captures': captures.map((capture) => capture.toJson()).toList(),
      'badgeProgress': badgeProgress.map(
        (key, value) => MapEntry(key, value.toJson()),
      ),
      'sharedFeedPosts': sharedFeedPosts.map((post) => post.toJson()).toList(),
    };
  }
}
