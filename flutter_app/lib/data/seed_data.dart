import 'models/app_state.dart';
import 'models/badge_progress.dart';
import 'models/cloud_dex_entry.dart';
import 'models/sky_capture.dart';
import 'models/sky_score.dart';

AppState buildSeedAppState() {
  return AppState(
    captures: seedCaptures,
    badgeProgress: seedBadgeProgress,
  );
}

final seedCaptures = <SkyCapture>[
  SkyCapture(
    id: 'seed-20260701-cirrocumulus',
    capturedAt: DateTime(2026, 7, 1, 14, 10),
    cloudType: CloudType.cirrocumulus,
    locationLabel: '서울 성동구',
    score: const SkyScore(
      total: 92,
      composition: 88,
      color: 95,
      sharpness: 91,
    ),
  ),
  SkyCapture(
    id: 'seed-20260702-sunset',
    capturedAt: DateTime(2026, 7, 2, 17, 42),
    cloudType: CloudType.sunset,
    locationLabel: '광주 동구',
    score: const SkyScore(
      total: 89,
      composition: 86,
      color: 94,
      sharpness: 87,
    ),
  ),
  SkyCapture(
    id: 'seed-20260703-cirrus',
    capturedAt: DateTime(2026, 7, 3, 15, 8),
    cloudType: CloudType.cirrus,
    locationLabel: '부산 해운대구',
    score: const SkyScore(
      total: 91,
      composition: 89,
      color: 92,
      sharpness: 90,
    ),
  ),
  SkyCapture(
    id: 'seed-20260706-altocumulus',
    capturedAt: DateTime(2026, 7, 6, 9, 30),
    cloudType: CloudType.altocumulus,
    locationLabel: '서울 마포구',
    score: const SkyScore(
      total: 86,
      composition: 84,
      color: 88,
      sharpness: 85,
    ),
  ),
  SkyCapture(
    id: 'seed-20260707-cumulus',
    capturedAt: DateTime(2026, 7, 7, 13, 24),
    cloudType: CloudType.cumulus,
    locationLabel: '서울 성동구',
    score: const SkyScore(
      total: 94,
      composition: 91,
      color: 96,
      sharpness: 92,
    ),
  ),
  SkyCapture(
    id: 'seed-20260713-stratocumulus',
    capturedAt: DateTime(2026, 7, 13, 11, 18),
    cloudType: CloudType.stratocumulus,
    locationLabel: '대전 유성구',
    score: const SkyScore(
      total: 88,
      composition: 86,
      color: 90,
      sharpness: 87,
    ),
  ),
  SkyCapture(
    id: 'seed-20260718-sunset',
    capturedAt: DateTime(2026, 7, 18, 18, 2),
    cloudType: CloudType.sunset,
    locationLabel: '제주 제주시',
    score: const SkyScore(
      total: 90,
      composition: 88,
      color: 96,
      sharpness: 86,
    ),
  ),
  SkyCapture(
    id: 'seed-20260724-cumulus',
    capturedAt: DateTime(2026, 7, 24, 12, 16),
    cloudType: CloudType.cumulus,
    locationLabel: '강릉 교동',
    score: const SkyScore(
      total: 85,
      composition: 82,
      color: 88,
      sharpness: 84,
    ),
  ),
  SkyCapture(
    id: 'seed-20260730-cirrus',
    capturedAt: DateTime(2026, 7, 30, 16, 5),
    cloudType: CloudType.cirrus,
    locationLabel: '서울 성동구',
    score: const SkyScore(
      total: 93,
      composition: 90,
      color: 94,
      sharpness: 92,
    ),
  ),
];

final seedBadgeProgress = <String, BadgeProgress>{
  'first_sky': BadgeProgress(
    badgeId: 'first_sky',
    earned: true,
    earnedAt: DateTime(2026, 7, 1, 14, 10),
  ),
  'week_streak': BadgeProgress(
    badgeId: 'week_streak',
    earned: true,
    earnedAt: DateTime(2026, 7, 7, 13, 24),
  ),
  'first_collect': BadgeProgress(
    badgeId: 'first_collect',
    earned: true,
    earnedAt: DateTime(2026, 7, 1, 14, 10),
  ),
  'rainbow_moment': const BadgeProgress(
    badgeId: 'rainbow_moment',
    earned: true,
  ),
};
