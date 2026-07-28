import 'badge_progress.dart';
import 'cloud_dex_entry.dart';
import 'feed_post.dart';
import 'sky_capture.dart';
import 'timelapse_record.dart';

class AppState {
  const AppState({
    required this.captures,
    required this.badgeProgress,
    required this.sharedFeedPosts,
    this.timelapseRecords = const [],
    this.unseenBadgeIds = const [],
    this.unseenCloudTypeNames = const [],
  });

  factory AppState.empty() {
    return const AppState(
      captures: [],
      badgeProgress: {},
      sharedFeedPosts: [],
      timelapseRecords: [],
    );
  }

  factory AppState.fromJson(Map<String, Object?> json) {
    final capturesJson = json['captures'];
    final badgesJson = json['badgeProgress'];
    final sharedFeedPostsJson = json['sharedFeedPosts'];
    final timelapseRecordsJson = json['timelapseRecords'];
    final unseenBadgeIdsJson = json['unseenBadgeIds'];
    final unseenCloudTypeNamesJson = json['unseenCloudTypeNames'];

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
      timelapseRecords: timelapseRecordsJson is List
          ? timelapseRecordsJson
              .whereType<Map<String, Object?>>()
              .map(TimelapseRecord.fromJson)
              .where(
                (record) =>
                    record.id.isNotEmpty &&
                    record.framePhotoDataUrls.isNotEmpty,
              )
              .toList(growable: false)
          : const [],
      unseenBadgeIds: unseenBadgeIdsJson is List
          ? unseenBadgeIdsJson
              .whereType<String>()
              .where((id) => id.isNotEmpty)
              .toSet()
              .toList(growable: false)
          : const [],
      unseenCloudTypeNames: unseenCloudTypeNamesJson is List
          ? unseenCloudTypeNamesJson
              .whereType<String>()
              .where((name) => name.isNotEmpty)
              .toSet()
              .toList(growable: false)
          : const [],
    );
  }

  final List<SkyCapture> captures;
  final Map<String, BadgeProgress> badgeProgress;
  final List<FeedPost> sharedFeedPosts;
  final List<TimelapseRecord> timelapseRecords;
  final List<String> unseenBadgeIds;
  final List<String> unseenCloudTypeNames;

  int get capturedSkyCount => captures.length;

  Set<CloudType> get collectedCloudTypes {
    return captures.map((capture) => capture.cloudType).toSet();
  }

  int get collectedCloudCount => collectedCloudTypes.length;

  AppState copyWith({
    List<SkyCapture>? captures,
    Map<String, BadgeProgress>? badgeProgress,
    List<FeedPost>? sharedFeedPosts,
    List<TimelapseRecord>? timelapseRecords,
    List<String>? unseenBadgeIds,
    List<String>? unseenCloudTypeNames,
  }) {
    return AppState(
      captures: captures ?? this.captures,
      badgeProgress: badgeProgress ?? this.badgeProgress,
      sharedFeedPosts: sharedFeedPosts ?? this.sharedFeedPosts,
      timelapseRecords: timelapseRecords ?? this.timelapseRecords,
      unseenBadgeIds: unseenBadgeIds ?? this.unseenBadgeIds,
      unseenCloudTypeNames: unseenCloudTypeNames ?? this.unseenCloudTypeNames,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'captures': captures.map((capture) => capture.toJson()).toList(),
      'badgeProgress': badgeProgress.map(
        (key, value) => MapEntry(key, value.toJson()),
      ),
      'sharedFeedPosts': sharedFeedPosts.map((post) => post.toJson()).toList(),
      'timelapseRecords':
          timelapseRecords.map((record) => record.toJson()).toList(),
      'unseenBadgeIds': unseenBadgeIds,
      'unseenCloudTypeNames': unseenCloudTypeNames,
    };
  }
}
