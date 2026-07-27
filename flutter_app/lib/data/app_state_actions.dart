import 'badge_rules.dart';
import 'models/app_state.dart';
import 'models/feed_post.dart';
import 'models/sky_capture.dart';

AppState recordSkyCapture({
  required AppState currentState,
  required SkyCapture capture,
}) {
  final badgeProgress = evaluateBadgeProgress(
    previousState: currentState,
    newCapture: capture,
  );
  final unseenBadgeIds = {
    ...currentState.unseenBadgeIds,
    for (final entry in badgeProgress.entries)
      if (entry.value.earned &&
          currentState.badgeProgress[entry.key]?.earned != true)
        entry.key,
  }.toList(growable: false);
  final unseenCloudTypeNames = {
    ...currentState.unseenCloudTypeNames,
    capture.cloudType.name,
  }.toList(growable: false);

  return currentState.copyWith(
    captures: [...currentState.captures, capture],
    badgeProgress: badgeProgress,
    unseenBadgeIds: unseenBadgeIds,
    unseenCloudTypeNames: unseenCloudTypeNames,
  );
}

AppState clearUnseenBadges({
  required AppState currentState,
  Iterable<String>? badgeIds,
}) {
  if (currentState.unseenBadgeIds.isEmpty) {
    return currentState;
  }
  if (badgeIds == null) {
    return currentState.copyWith(unseenBadgeIds: const []);
  }

  final seenIds = badgeIds.toSet();
  if (seenIds.isEmpty) {
    return currentState;
  }

  final nextUnseenBadgeIds = currentState.unseenBadgeIds
      .where((badgeId) => !seenIds.contains(badgeId))
      .toList(growable: false);
  return currentState.copyWith(unseenBadgeIds: nextUnseenBadgeIds);
}

AppState clearUnseenCloudTypes({
  required AppState currentState,
  Iterable<String>? cloudTypeNames,
}) {
  if (currentState.unseenCloudTypeNames.isEmpty) {
    return currentState;
  }
  if (cloudTypeNames == null) {
    return currentState.copyWith(unseenCloudTypeNames: const []);
  }

  final seenNames = cloudTypeNames.toSet();
  if (seenNames.isEmpty) {
    return currentState;
  }

  final nextUnseenCloudTypeNames = currentState.unseenCloudTypeNames
      .where((name) => !seenNames.contains(name))
      .toList(growable: false);
  return currentState.copyWith(unseenCloudTypeNames: nextUnseenCloudTypeNames);
}

AppState shareCaptureToFeed({
  required AppState currentState,
  required SkyCapture capture,
  required DateTime sharedAt,
  required String ownerId,
  required DateTime feedDate,
  String authorName = '나',
  String? caption,
  double cropX = 0,
  double cropY = 0,
}) {
  final normalizedFeedDate = _dateOnlyFrom(feedDate);
  final ownerPosts = currentState.sharedFeedPosts
      .where(
        (post) =>
            post.ownerId == ownerId &&
            _dateOnlyFrom(post.feedDate) == normalizedFeedDate,
      )
      .toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  final existingPost = ownerPosts.isEmpty ? null : ownerPosts.first;
  final nextCaption = caption ?? '마음에 남은 하늘을 피드에 남겼어요.';
  final otherPosts = currentState.sharedFeedPosts
      .where(
        (post) =>
            post.ownerId != ownerId ||
            _dateOnlyFrom(post.feedDate) != normalizedFeedDate,
      )
      .toList(growable: false);

  final nextPost = existingPost == null
      ? FeedPost(
          id: 'feed-${sharedAt.microsecondsSinceEpoch}',
          sourceCaptureId: capture.id,
          createdAt: sharedAt,
          feedDate: normalizedFeedDate,
          caption: nextCaption,
          ownerId: ownerId,
          authorName: authorName,
          cropX: cropX,
          cropY: cropY,
        )
      : existingPost.copyWith(
          sourceCaptureId: capture.id,
          createdAt: sharedAt,
          feedDate: normalizedFeedDate,
          caption: nextCaption,
          ownerId: ownerId,
          authorName: authorName,
          cropX: cropX,
          cropY: cropY,
        );

  return currentState.copyWith(
    sharedFeedPosts: [nextPost, ...otherPosts],
  );
}

AppState updateSharedFeedPostText({
  required AppState currentState,
  required String ownerId,
  required DateTime feedDate,
  required String caption,
  String? authorName,
}) {
  final normalizedFeedDate = _dateOnlyFrom(feedDate);
  return currentState.copyWith(
    sharedFeedPosts: [
      for (final post in currentState.sharedFeedPosts)
        if (post.ownerId == ownerId &&
            _dateOnlyFrom(post.feedDate) == normalizedFeedDate)
          post.copyWith(
            caption: caption,
            authorName: authorName,
          )
        else
          post,
    ],
  );
}

DateTime _dateOnlyFrom(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}
