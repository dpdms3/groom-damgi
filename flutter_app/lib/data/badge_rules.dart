import 'cloud_dex_catalog.dart';
import 'models/app_state.dart';
import 'models/badge_progress.dart';
import 'models/cloud_dex_entry.dart';
import 'models/sky_capture.dart';

Map<String, BadgeProgress> evaluateBadgeProgress({
  required AppState previousState,
  required SkyCapture newCapture,
}) {
  final nextProgress = Map<String, BadgeProgress>.of(
    previousState.badgeProgress,
  );
  final nextCaptures = [...previousState.captures, newCapture];
  final collectedTypes = nextCaptures.map((item) => item.cloudType).toSet();
  final capturedDays =
      nextCaptures.map((capture) => _dateOnlyFrom(capture.capturedAt)).toSet();
  final captureStreak = _captureStreakFromLatest(capturedDays);

  void earn(String badgeId) {
    if (nextProgress[badgeId]?.earned == true) {
      return;
    }

    nextProgress[badgeId] = BadgeProgress(
      badgeId: badgeId,
      earned: true,
      earnedAt: newCapture.capturedAt,
    );
  }

  earn('first_sky');
  earn('first_collect');

  final entry = cloudDexEntryByType[newCapture.cloudType];
  if (entry?.category == CloudDexCategory.special) {
    earn('lookalike_cloud');
  }
  if (entry?.category == CloudDexCategory.rare) {
    earn('rare_cloud');
  }
  if (newCapture.cloudType == CloudType.rainbow) {
    earn('rainbow_moment');
  }
  if (collectedTypes.length >= 10) {
    earn('ten_clouds');
  }
  if (captureStreak >= 7) {
    earn('week_streak');
  }
  if (captureStreak >= 30) {
    earn('month_streak');
  }
  if (capturedDays.length >= 100) {
    earn('hundred_days');
  }
  if (_hasCompletedCategory(collectedTypes, CloudDexCategory.basic)) {
    earn('basic_dex_complete');
  }
  if (_hasCompletedCategory(collectedTypes, CloudDexCategory.rare)) {
    earn('rare_dex_complete');
  }
  if (_hasCompletedCategory(collectedTypes, CloudDexCategory.special)) {
    earn('special_dex_complete');
  }
  if (_hasCompletedCategory(collectedTypes, CloudDexCategory.phenomena)) {
    earn('phenomena_dex_complete');
  }
  if (_hasCompletedDex(collectedTypes)) {
    earn('dex_master');
  }
  if (_moonCloudTypes.contains(newCapture.cloudType)) {
    earn('moon_cloud');
  }
  if (_isDawnCapture(newCapture)) {
    earn('dawn_captured');
  }
  if (_isDuskCapture(newCapture)) {
    earn('dusk_captured');
  }
  if (_isNightCapture(newCapture)) {
    earn('night_captured');
  }
  if (_hasFullDayCycle(nextCaptures)) {
    earn('full_day_cycle');
  }

  return nextProgress;
}

const _moonCloudTypes = {
  CloudType.moonCloud,
  CloudType.moonHalo,
};

const _nightCloudTypes = {
  CloudType.nightGlow,
  CloudType.moonCloud,
  CloudType.starryNight,
  CloudType.moonHalo,
};

int _captureStreakFromLatest(Set<DateTime> capturedDays) {
  if (capturedDays.isEmpty) {
    return 0;
  }

  var cursor = capturedDays.reduce(
    (latest, day) => day.isAfter(latest) ? day : latest,
  );
  var streak = 0;
  while (capturedDays.contains(cursor)) {
    streak += 1;
    cursor = cursor.subtract(const Duration(days: 1));
  }
  return streak;
}

bool _hasCompletedCategory(
  Set<CloudType> collectedTypes,
  CloudDexCategory category,
) {
  final categoryTypes = cloudDexCatalog
      .where((entry) => entry.category == category)
      .map((entry) => entry.type);
  return categoryTypes.every((type) => collectedTypes.contains(type));
}

bool _hasCompletedDex(Set<CloudType> collectedTypes) {
  return cloudDexCatalog
      .map((entry) => entry.type)
      .every((type) => collectedTypes.contains(type));
}

bool _isDawnCapture(SkyCapture capture) {
  final hour = capture.capturedAt.hour;
  return capture.cloudType == CloudType.sunrise || (hour >= 4 && hour < 11);
}

bool _isDuskCapture(SkyCapture capture) {
  final hour = capture.capturedAt.hour;
  return capture.cloudType == CloudType.sunset || (hour >= 16 && hour < 21);
}

bool _isNightCapture(SkyCapture capture) {
  final hour = capture.capturedAt.hour;
  return _nightCloudTypes.contains(capture.cloudType) || hour >= 21 || hour < 4;
}

bool _hasFullDayCycle(List<SkyCapture> captures) {
  final slotsByDay = <DateTime, Set<_DayCycleSlot>>{};
  for (final capture in captures) {
    final slot = _dayCycleSlotFor(capture);
    slotsByDay
        .putIfAbsent(_dateOnlyFrom(capture.capturedAt), () => <_DayCycleSlot>{})
        .add(slot);
  }

  return slotsByDay.values.any(
    (slots) => _DayCycleSlot.values.every((slot) => slots.contains(slot)),
  );
}

_DayCycleSlot _dayCycleSlotFor(SkyCapture capture) {
  if (_isNightCapture(capture)) {
    return _DayCycleSlot.night;
  }
  if (_isDawnCapture(capture)) {
    return _DayCycleSlot.dawn;
  }
  if (_isDuskCapture(capture)) {
    return _DayCycleSlot.dusk;
  }
  return _DayCycleSlot.day;
}

enum _DayCycleSlot {
  dawn,
  day,
  dusk,
  night,
}

DateTime _dateOnlyFrom(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}
