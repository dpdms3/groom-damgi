class DemoFeedPost {
  const DemoFeedPost({
    required this.id,
    required this.cloudName,
    required this.category,
    required this.authorName,
    required this.authorRegion,
    required this.mood,
    required this.caption,
    required this.likeCount,
    required this.likedByMe,
    required this.timeOfDay,
    required this.createdAt,
    required this.styleKey,
  });

  final String id;
  final String cloudName;
  final String category;
  final String authorName;
  final String authorRegion;
  final String mood;
  final String caption;
  final int likeCount;
  final bool likedByMe;
  final String timeOfDay;
  final String createdAt;
  final String styleKey;
}

class DemoSkyRegionRank {
  const DemoSkyRegionRank({
    required this.name,
    required this.count,
    required this.dx,
    required this.dy,
    required this.scale,
  });

  final String name;
  final int count;
  final double dx;
  final double dy;
  final double scale;
}

class DemoTimelapseSection {
  const DemoTimelapseSection({
    required this.label,
    required this.title,
    required this.description,
    required this.items,
  });

  final String label;
  final String title;
  final String description;
  final List<DemoTimelapseItem> items;
}

class DemoTimelapseItem {
  const DemoTimelapseItem({
    required this.title,
    required this.range,
    required this.count,
    required this.duration,
    required this.styleKey,
  });

  final String title;
  final String range;
  final String count;
  final String duration;
  final String styleKey;
}

const demoPublicFeedBaseCount = 1490;

const demoFeedPosts = <DemoFeedPost>[
  DemoFeedPost(
    id: 'feed-1',
    cloudName: '뭉게구름',
    category: '기본',
    authorName: '하늘수집가',
    authorRegion: '서울',
    mood: '몽글',
    caption: '햇빛 아래 천천히 부풀어 오른 구름이 마음까지 느슨하게 만들어줬어요.',
    likeCount: 84,
    likedByMe: false,
    timeOfDay: 'day',
    createdAt: '오후 2:14',
    styleKey: 'cumulus',
  ),
  DemoFeedPost(
    id: 'feed-2',
    cloudName: '핑크 노을',
    category: '하늘 현상',
    authorName: '노을기록',
    authorRegion: '광주',
    mood: '포근',
    caption: '해질 무렵 분홍빛이 구름 아래로 번져서 오래 바라보게 됐어요.',
    likeCount: 128,
    likedByMe: true,
    timeOfDay: 'dusk',
    createdAt: '오후 5:42',
    styleKey: 'cirrus_rose',
  ),
  DemoFeedPost(
    id: 'feed-3',
    cloudName: '비늘구름',
    category: '희귀',
    authorName: '구름관찰자',
    authorRegion: '부산',
    mood: '선명',
    caption: '작은 비늘처럼 흩어진 구름이 맑은 하늘 위에 또렷하게 남았어요.',
    likeCount: 52,
    likedByMe: false,
    timeOfDay: 'day',
    createdAt: '오후 3:08',
    styleKey: 'cirrocumulus',
  ),
];

const demoSkyRegionRanks = <DemoSkyRegionRank>[
  DemoSkyRegionRank(name: '서울', count: 342, dx: 0.48, dy: 0.24, scale: 1.0),
  DemoSkyRegionRank(name: '경기', count: 268, dx: 0.48, dy: 0.42, scale: 0.86),
  DemoSkyRegionRank(name: '부산', count: 176, dx: 0.72, dy: 0.71, scale: 0.72),
  DemoSkyRegionRank(name: '대전', count: 138, dx: 0.50, dy: 0.59, scale: 0.62),
  DemoSkyRegionRank(name: '대구', count: 124, dx: 0.70, dy: 0.49, scale: 0.56),
  DemoSkyRegionRank(name: '인천', count: 121, dx: 0.27, dy: 0.35, scale: 0.54),
  DemoSkyRegionRank(name: '강원', count: 96, dx: 0.72, dy: 0.21, scale: 0.50),
  DemoSkyRegionRank(name: '광주', count: 88, dx: 0.32, dy: 0.68, scale: 0.46),
  DemoSkyRegionRank(name: '제주', count: 73, dx: 0.42, dy: 0.86, scale: 0.42),
  DemoSkyRegionRank(name: '울산', count: 64, dx: 0.84, dy: 0.60, scale: 0.38),
];

const demoTimelapseSections = <DemoTimelapseSection>[
  DemoTimelapseSection(
    label: '일주일',
    title: '이번 주 하늘',
    description: '최근 7일 동안 담은 하늘을 이어 만든 짧은 기록',
    items: [
      DemoTimelapseItem(
        title: '7일 하늘 산책',
        range: '2026.07.01 - 07.07',
        count: '7장',
        duration: '00:18',
        styleKey: 'cirrocumulus',
      ),
      DemoTimelapseItem(
        title: '퇴근길 노을 변화',
        range: '최근 5일',
        count: '5장',
        duration: '00:12',
        styleKey: 'cirrus_rose',
      ),
    ],
  ),
  DemoTimelapseSection(
    label: '계절별',
    title: '계절 컬렉션',
    description: '봄, 여름, 가을, 겨울의 하늘 색과 구름 변화를 모은 기록',
    items: [
      DemoTimelapseItem(
        title: '여름 구름 모음',
        range: '여름 5종 수집',
        count: '18장',
        duration: '00:34',
        styleKey: 'cumulus_mint',
      ),
      DemoTimelapseItem(
        title: '봄 하늘 조각',
        range: '봄 3종 수집',
        count: '11장',
        duration: '00:21',
        styleKey: 'altocumulus',
      ),
    ],
  ),
  DemoTimelapseSection(
    label: '1년',
    title: '연말 하이라이트',
    description: '올해 찍은 하늘 사진을 모아 만든 긴 타임랩스',
    items: [
      DemoTimelapseItem(
        title: '2026 나의 하늘',
        range: '2026.01 - 12',
        count: '124장',
        duration: '01:08',
        styleKey: 'stratocumulus_rose',
      ),
    ],
  ),
];
