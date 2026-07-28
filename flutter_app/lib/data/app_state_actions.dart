import 'badge_rules.dart';
import 'models/app_state.dart';
import 'models/badge_progress.dart';
import 'models/feed_post.dart';
import 'models/sky_capture.dart';
import 'models/timelapse_record.dart';

class FeedAchievementPost {
  const FeedAchievementPost({
    required this.ownerId,
    required this.feedDate,
    required this.likeCount,
    this.scoreTotal,
  });

  final String ownerId;
  final DateTime feedDate;
  final int likeCount;
  final int? scoreTotal;
}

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

AppState awardFirstFeedLikeBadge({
  required AppState currentState,
  required DateTime earnedAt,
}) {
  return _earnBadges(
    currentState: currentState,
    badgeIds: const ['first_like'],
    earnedAt: earnedAt,
  );
}

AppState evaluateFeedStandingBadges({
  required AppState currentState,
  required Iterable<FeedAchievementPost> posts,
  required String currentUserId,
  required DateTime feedDate,
  required DateTime earnedAt,
}) {
  final normalizedFeedDate = _dateOnlyFrom(feedDate);
  final todayPosts = [
    for (final post in posts)
      if (_dateOnlyFrom(post.feedDate) == normalizedFeedDate) post,
  ];
  final myPosts = [
    for (final post in todayPosts)
      if (post.ownerId == currentUserId) post,
  ];
  if (todayPosts.isEmpty || myPosts.isEmpty) {
    return currentState;
  }

  final badgeIds = <String>[];
  final topLikeCount = todayPosts
      .map((post) => post.likeCount)
      .reduce((top, count) => count > top ? count : top);
  if (topLikeCount > 0 &&
      myPosts.any((post) => post.likeCount == topLikeCount)) {
    badgeIds.add('loved_sky');
  }

  return _earnBadges(
    currentState: currentState,
    badgeIds: badgeIds,
    earnedAt: earnedAt,
  );
}

AppState evaluateFriendBadges({
  required AppState currentState,
  required int friendCount,
  required DateTime earnedAt,
}) {
  if (friendCount <= 0) {
    return currentState;
  }
  return _earnBadges(
    currentState: currentState,
    badgeIds: const ['sky_friend'],
    earnedAt: earnedAt,
  );
}

AppState ensureTimelapseRecords({
  required AppState currentState,
  required DateTime today,
  required DateTime createdAt,
}) {
  final todayDate = _dateOnlyFrom(today);
  final photoCaptures = currentState.captures
      .where((capture) => !_dateOnlyFrom(capture.capturedAt).isAfter(todayDate))
      .where((capture) => _hasPhotoData(capture.photoDataUrl))
      .toList()
    ..sort((a, b) => a.capturedAt.compareTo(b.capturedAt));
  if (photoCaptures.isEmpty) {
    return currentState;
  }

  final existingKeys = {
    for (final record in currentState.timelapseRecords) _timelapseKey(record),
  };
  final nextRecords = [...currentState.timelapseRecords];

  for (final record in [
    ..._weeklyTimelapseRecords(photoCaptures, todayDate, createdAt),
    ..._seasonalTimelapseRecords(photoCaptures, todayDate, createdAt),
    ..._yearlyTimelapseRecords(photoCaptures, todayDate, createdAt),
  ]) {
    if (existingKeys.add(_timelapseKey(record))) {
      nextRecords.add(record);
    }
  }

  if (nextRecords.length == currentState.timelapseRecords.length) {
    return currentState;
  }

  return currentState.copyWith(
    timelapseRecords: nextRecords,
  );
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

  final nextState = currentState.copyWith(
    sharedFeedPosts: [nextPost, ...otherPosts],
  );
  return _earnBadges(
    currentState: nextState,
    badgeIds: const ['sky_of_the_day'],
    earnedAt: sharedAt,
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

List<TimelapseRecord> _weeklyTimelapseRecords(
  List<SkyCapture> captures,
  DateTime today,
  DateTime createdAt,
) {
  final currentWeekStart = _weekStartDate(today);
  final grouped = <String, List<SkyCapture>>{};
  final startsByKey = <String, DateTime>{};
  final endsByKey = <String, DateTime>{};

  for (final capture in captures) {
    final start = _weekStartDate(capture.capturedAt);
    final end = start.add(const Duration(days: 6));
    if (!end.isBefore(currentWeekStart)) {
      continue;
    }
    final key = _periodKey(TimelapseType.weekly, start, end);
    startsByKey[key] = start;
    endsByKey[key] = end;
    grouped.putIfAbsent(key, () => <SkyCapture>[]).add(capture);
  }

  return [
    for (final entry in grouped.entries)
      _timelapseRecordFromCaptures(
        type: TimelapseType.weekly,
        title:
            '${startsByKey[entry.key]!.month}월 ${startsByKey[entry.key]!.day}일 주간 하늘',
        rangeLabel: _formatTimelapseDateRange(
          startsByKey[entry.key]!,
          endsByKey[entry.key]!,
        ),
        periodStart: startsByKey[entry.key]!,
        periodEnd: endsByKey[entry.key]!,
        captures: entry.value,
        createdAt: createdAt,
      ),
  ];
}

List<TimelapseRecord> _seasonalTimelapseRecords(
  List<SkyCapture> captures,
  DateTime today,
  DateTime createdAt,
) {
  final grouped = <String, List<SkyCapture>>{};
  final seasonsByKey = <String, _TimelapseSeason>{};

  for (final capture in captures) {
    final season = _seasonForDate(capture.capturedAt);
    if (!season.end.isBefore(today)) {
      continue;
    }
    final key = _periodKey(TimelapseType.seasonal, season.start, season.end);
    seasonsByKey[key] = season;
    grouped.putIfAbsent(key, () => <SkyCapture>[]).add(capture);
  }

  return [
    for (final entry in grouped.entries)
      _timelapseRecordFromCaptures(
        type: TimelapseType.seasonal,
        title:
            '${seasonsByKey[entry.key]!.start.year} ${seasonsByKey[entry.key]!.name} 하늘 모음',
        rangeLabel: _formatTimelapseMonthRange(
          seasonsByKey[entry.key]!.start,
          seasonsByKey[entry.key]!.end,
        ),
        periodStart: seasonsByKey[entry.key]!.start,
        periodEnd: seasonsByKey[entry.key]!.end,
        captures: entry.value,
        createdAt: createdAt,
      ),
  ];
}

List<TimelapseRecord> _yearlyTimelapseRecords(
  List<SkyCapture> captures,
  DateTime today,
  DateTime createdAt,
) {
  final grouped = <int, List<SkyCapture>>{};
  for (final capture in captures) {
    final year = capture.capturedAt.year;
    if (year >= today.year) {
      continue;
    }
    grouped.putIfAbsent(year, () => <SkyCapture>[]).add(capture);
  }

  return [
    for (final entry in grouped.entries)
      _timelapseRecordFromCaptures(
        type: TimelapseType.yearly,
        title: '${entry.key} 나의 하늘',
        rangeLabel: '${entry.key}.01 - 12',
        periodStart: DateTime(entry.key),
        periodEnd: DateTime(entry.key, 12, 31),
        captures: entry.value,
        createdAt: createdAt,
      ),
  ];
}

TimelapseRecord _timelapseRecordFromCaptures({
  required TimelapseType type,
  required String title,
  required String rangeLabel,
  required DateTime periodStart,
  required DateTime periodEnd,
  required List<SkyCapture> captures,
  required DateTime createdAt,
}) {
  final orderedCaptures = [...captures]
    ..sort((a, b) => a.capturedAt.compareTo(b.capturedAt));
  final representative = orderedCaptures.last;
  final framePhotoDataUrls = orderedCaptures
      .map((capture) => capture.photoDataUrl?.trim())
      .whereType<String>()
      .where((value) => value.isNotEmpty)
      .toList(growable: false);

  return TimelapseRecord(
    id: _periodKey(type, periodStart, periodEnd),
    type: type,
    title: title,
    rangeLabel: rangeLabel,
    periodStart: _dateOnlyFrom(periodStart),
    periodEnd: _dateOnlyFrom(periodEnd),
    captureIds:
        orderedCaptures.map((capture) => capture.id).toList(growable: false),
    framePhotoDataUrls: framePhotoDataUrls,
    thumbnailPhotoDataUrl: framePhotoDataUrls.last,
    coverCloudType: representative.cloudType.name,
    createdAt: createdAt,
  );
}

DateTime _weekStartDate(DateTime date) {
  final day = _dateOnlyFrom(date);
  return day.subtract(Duration(days: day.weekday - DateTime.monday));
}

_TimelapseSeason _seasonForDate(DateTime date) {
  final year = date.year;
  final month = date.month;
  if (month >= 3 && month <= 5) {
    return _TimelapseSeason('봄', DateTime(year, 3), DateTime(year, 5, 31));
  }
  if (month >= 6 && month <= 8) {
    return _TimelapseSeason('여름', DateTime(year, 6), DateTime(year, 8, 31));
  }
  if (month >= 9 && month <= 11) {
    return _TimelapseSeason('가을', DateTime(year, 9), DateTime(year, 11, 30));
  }
  if (month == 12) {
    return _TimelapseSeason('겨울', DateTime(year, 12), DateTime(year + 1, 3, 0));
  }
  return _TimelapseSeason('겨울', DateTime(year - 1, 12), DateTime(year, 3, 0));
}

String _formatTimelapseDateRange(DateTime start, DateTime end) {
  final startLabel =
      '${start.year}.${start.month.toString().padLeft(2, '0')}.${start.day.toString().padLeft(2, '0')}';
  final endLabel =
      '${end.month.toString().padLeft(2, '0')}.${end.day.toString().padLeft(2, '0')}';
  return '$startLabel - $endLabel';
}

String _formatTimelapseMonthRange(DateTime start, DateTime end) {
  if (start.year == end.year) {
    return '${start.year}.${start.month.toString().padLeft(2, '0')} - ${end.month.toString().padLeft(2, '0')}';
  }
  return '${start.year}.${start.month.toString().padLeft(2, '0')} - ${end.year}.${end.month.toString().padLeft(2, '0')}';
}

String _periodKey(TimelapseType type, DateTime start, DateTime end) {
  return 'timelapse-${type.name}-${_formatDateOnly(start)}-${_formatDateOnly(end)}';
}

String _timelapseKey(TimelapseRecord record) {
  return _periodKey(record.type, record.periodStart, record.periodEnd);
}

String _formatDateOnly(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

bool _hasPhotoData(String? value) {
  return value != null && value.trim().isNotEmpty;
}

class _TimelapseSeason {
  const _TimelapseSeason(this.name, this.start, this.end);

  final String name;
  final DateTime start;
  final DateTime end;
}

AppState _earnBadges({
  required AppState currentState,
  required Iterable<String> badgeIds,
  required DateTime earnedAt,
}) {
  final progress = Map<String, BadgeProgress>.of(currentState.badgeProgress);
  final unseenBadgeIds = {...currentState.unseenBadgeIds};
  var changed = false;

  for (final badgeId in badgeIds) {
    if (progress[badgeId]?.earned == true) {
      continue;
    }
    progress[badgeId] = BadgeProgress(
      badgeId: badgeId,
      earned: true,
      earnedAt: earnedAt,
    );
    unseenBadgeIds.add(badgeId);
    changed = true;
  }

  if (!changed) {
    return currentState;
  }

  return currentState.copyWith(
    badgeProgress: progress,
    unseenBadgeIds: unseenBadgeIds.toList(growable: false),
  );
}
