import 'badge_rules.dart';
import 'models/app_state.dart';
import 'models/feed_post.dart';
import 'models/sky_capture.dart';

AppState recordSkyCapture({
  required AppState currentState,
  required SkyCapture capture,
}) {
  return currentState.copyWith(
    captures: [...currentState.captures, capture],
    badgeProgress: evaluateBadgeProgress(
      previousState: currentState,
      newCapture: capture,
    ),
  );
}

AppState shareCaptureToFeed({
  required AppState currentState,
  required SkyCapture capture,
  required DateTime sharedAt,
  required String ownerId,
  String? caption,
}) {
  final ownerPosts = currentState.sharedFeedPosts
      .where((post) => post.ownerId == ownerId)
      .toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  final existingPost = ownerPosts.isEmpty ? null : ownerPosts.first;
  final nextCaption = caption ?? '마음에 남은 하늘을 피드에 남겼어요.';
  final otherPosts = currentState.sharedFeedPosts
      .where((post) => post.ownerId != ownerId)
      .toList(growable: false);

  final nextPost = existingPost == null
      ? FeedPost(
          id: 'feed-${sharedAt.microsecondsSinceEpoch}',
          sourceCaptureId: capture.id,
          createdAt: sharedAt,
          caption: nextCaption,
          ownerId: ownerId,
        )
      : existingPost.copyWith(
          sourceCaptureId: capture.id,
          createdAt: sharedAt,
          caption: nextCaption,
          ownerId: ownerId,
        );

  return currentState.copyWith(
    sharedFeedPosts: [nextPost, ...otherPosts],
  );
}
