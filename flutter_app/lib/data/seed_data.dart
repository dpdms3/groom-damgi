import 'models/app_state.dart';
import 'models/badge_progress.dart';
import 'models/cloud_dex_entry.dart';
import 'models/sky_capture.dart';
import 'models/sky_score.dart';

AppState buildSeedAppState() {
  return AppState(
    captures: seedCaptures,
    badgeProgress: seedBadgeProgress,
    sharedFeedPosts: const [],
  );
}

final seedCaptures = <SkyCapture>[
  SkyCapture(
    id: 'seed-20260701-cirrocumulus',
    capturedAt: DateTime(2026, 7, 1, 14, 10),
    cloudType: CloudType.cirrocumulus,
    cloudName: '비늘구름',
    confidence: 0.91,
    description: '작은 구름 조각들이 맑은 하늘 위에 비늘처럼 반복되어 보이는 하늘이에요.',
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
    cloudName: '핑크 노을',
    confidence: 0.89,
    description: '해질 무렵 분홍빛이 구름 아래로 번져 따뜻한 색감이 잘 담긴 하늘이에요.',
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
    cloudName: '새털구름',
    confidence: 0.9,
    description: '높은 하늘에 얇고 가느다란 결이 새털처럼 흩어진 구름이에요.',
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
    cloudName: '양떼구름',
    confidence: 0.87,
    description: '작은 구름 덩어리들이 무리 지어 양떼처럼 보이는 하늘이에요.',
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
    cloudName: '뭉게구름',
    confidence: 0.94,
    description: '햇빛을 받은 둥근 구름 덩어리가 몽글몽글하게 피어난 하늘이에요.',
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
    cloudName: '두루마리구름',
    confidence: 0.88,
    description: '낮은 하늘에 넓은 구름층과 둥근 덩어리가 함께 이어진 하늘이에요.',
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
    cloudName: '노을구름',
    confidence: 0.9,
    description: '해가 지며 구름과 하늘이 부드러운 노을빛으로 물든 순간이에요.',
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
    cloudName: '적운',
    confidence: 0.85,
    description: '낮은 하늘에서 둥글게 솟아오른 구름 덩어리가 선명하게 보이는 하늘이에요.',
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
    cloudName: '권운',
    confidence: 0.93,
    description: '높은 하늘에 얇게 퍼진 구름 결이 바람의 흐름을 따라 부드럽게 남았어요.',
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
