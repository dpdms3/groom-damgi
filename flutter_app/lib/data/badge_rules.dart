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

  return nextProgress;
}
