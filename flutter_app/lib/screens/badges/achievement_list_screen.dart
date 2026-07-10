part of '../../main.dart';

class AchievementListScreen extends StatelessWidget {
  const AchievementListScreen({super.key});

  static const _achievements = [
    _AchievementData('첫 하늘', Icons.cloud_done_rounded, true, CloudColors.accent,
        'first_sky'),
    _AchievementData('일주일 개근', Icons.local_fire_department_rounded, true,
        CloudColors.accent, 'week_streak'),
    _AchievementData('한 달 개근', Icons.calendar_month_rounded, false,
        CloudColors.accentDusk, 'month_streak'),
    _AchievementData('100일의 하늘', Icons.star_rounded, false, HomeScreen._amber,
        'hundred_days'),
    _AchievementData(
        '첫 수집', Icons.search_rounded, true, HomeScreen._blue, 'first_collect'),
    _AchievementData('열 조각 하늘', Icons.grid_view_rounded, false,
        HomeScreen._blue, 'ten_clouds'),
    _AchievementData('기본 도감 완성', Icons.inventory_2_rounded, false,
        HomeScreen._amber, 'basic_dex_complete'),
    _AchievementData('희귀 도감 완성', Icons.verified_rounded, false,
        HomeScreen._blue, 'rare_dex_complete'),
    _AchievementData('특별한 도감 완성', Icons.check_circle_rounded, false,
        CloudColors.accentDusk, 'special_dex_complete'),
    _AchievementData('하늘 현상 도감 완성', Icons.task_alt_rounded, false,
        HomeScreen._mint, 'phenomena_dex_complete'),
    _AchievementData(
        '도감 마스터', Icons.home_rounded, false, HomeScreen._amber, 'dex_master'),
    _AchievementData('희귀 구름', Icons.auto_awesome_rounded, false,
        HomeScreen._blue, 'rare_cloud'),
    _AchievementData('닮은꼴 구름', Icons.pets_rounded, false,
        CloudColors.accentDusk, 'lookalike_cloud'),
    _AchievementData('무지개 순간', Icons.water_drop_rounded, true, HomeScreen._mint,
        'rainbow_moment'),
    _AchievementData(
        '달과 구름', Icons.nightlight_round, false, HomeScreen._blue, 'moon_cloud'),
    _AchievementData('첫 공감', Icons.favorite_rounded, false,
        CloudColors.accentDusk, 'first_like'),
    _AchievementData('사랑받은 하늘', Icons.favorite_rounded, false,
        CloudColors.accentDusk, 'loved_sky'),
    _AchievementData('오늘의 하늘', Icons.star_rounded, false, HomeScreen._amber,
        'sky_of_the_day'),
    _AchievementData(
        '하늘 친구', Icons.group_rounded, false, HomeScreen._blue, 'sky_friend'),
    _AchievementData('새벽을 담다', Icons.wb_twilight_rounded, false,
        CloudColors.accent, 'dawn_captured'),
    _AchievementData('노을을 담다', Icons.wb_sunny_rounded, false,
        CloudColors.accentDusk, 'dusk_captured'),
    _AchievementData('밤하늘을 담다', Icons.dark_mode_rounded, false,
        HomeScreen._blue, 'night_captured'),
    _AchievementData('하루 한 바퀴', Icons.wb_sunny_outlined, false,
        HomeScreen._amber, 'full_day_cycle'),
  ];

  static List<_AchievementData> get _earnedAchievements {
    return _achievements.where((achievement) => achievement.earned).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CloudColors.background,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 18, 14, 20),
              decoration:
                  const BoxDecoration(gradient: CloudGradients.skyHeader),
              child: SafeArea(
                bottom: false,
                child: Row(
                  children: [
                    _FeedBackButton(onTap: () => Navigator.of(context).pop()),
                    const SizedBox(width: 12),
                    Text(
                      '업적 전체보기',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: CloudColors.textPrimary,
                            fontSize: 24,
                            letterSpacing: 0,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 26),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 170,
                mainAxisExtent: 146,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) =>
                    _AchievementGridTile(data: _achievements[index]),
                childCount: _achievements.length,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AchievementGridTile extends StatelessWidget {
  const _AchievementGridTile({required this.data});

  final _AchievementData data;

  @override
  Widget build(BuildContext context) {
    final assetPath = _badgeAssetFor(data.icon, data.earned, data.assetName);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: data.earned ? CloudColors.surfaceWarm : CloudColors.lockSurface,
        borderRadius: BorderRadius.circular(18),
        border:
            Border.all(color: CloudColors.lockBorder.withValues(alpha: 0.5)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (assetPath != null)
            _BadgeAssetIcon(
              assetPath: assetPath,
              earned: data.earned,
              size: 48,
            )
          else
            _FallbackAchievementIcon(data: data, size: 48),
          const SizedBox(height: 12),
          Text(
            data.title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: data.earned
                      ? CloudColors.textPrimary
                      : CloudColors.textMuted.withValues(alpha: 0.72),
                  fontSize: 13,
                  fontWeight: data.earned ? FontWeight.w700 : FontWeight.w500,
                  letterSpacing: 0,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            data.earned ? '획득' : '미획득',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: data.earned
                      ? CloudColors.textSecondary
                      : CloudColors.textMuted.withValues(alpha: 0.58),
                  fontSize: 10,
                  letterSpacing: 0,
                ),
          ),
        ],
      ),
    );
  }
}

class _AchievementData {
  const _AchievementData(this.title, this.icon, this.earned, this.color,
      [this.assetName]);

  final String title;
  final IconData icon;
  final bool earned;
  final Color color;
  final String? assetName;
}

class _FallbackAchievementIcon extends StatelessWidget {
  const _FallbackAchievementIcon({
    required this.data,
    required this.size,
  });

  final _AchievementData data;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (data.earned) {
      return Icon(
        data.icon,
        color: data.color,
        size: size * 0.62,
      );
    }

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            data.icon,
            color: CloudColors.textMuted.withValues(alpha: 0.34),
            size: size * 0.62,
          ),
          Container(
            width: size * 0.42,
            height: size * 0.42,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.88),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.lock_rounded,
              color: CloudColors.textMuted.withValues(alpha: 0.78),
              size: size * 0.22,
            ),
          ),
        ],
      ),
    );
  }
}

class _BadgeAssetIcon extends StatelessWidget {
  const _BadgeAssetIcon({
    required this.assetPath,
    required this.earned,
    required this.size,
  });

  final String assetPath;
  final bool earned;
  final double size;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
    );

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          if (earned)
            Container(
              width: size * 0.86,
              height: size * 0.86,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: CloudColors.accent.withValues(alpha: 0.10),
                boxShadow: [
                  BoxShadow(
                    color: CloudColors.accent.withValues(alpha: 0.22),
                    blurRadius: size * 0.22,
                    spreadRadius: size * 0.02,
                    offset: Offset(0, size * 0.05),
                  ),
                ],
              ),
            ),
          Opacity(
            opacity: earned ? 1 : 0.68,
            child: image,
          ),
          if (!earned)
            Container(
              width: size * 0.42,
              height: size * 0.42,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.88),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: CloudColors.textPrimary.withValues(alpha: 0.08),
                    blurRadius: size * 0.16,
                    offset: Offset(0, size * 0.04),
                  ),
                ],
              ),
              child: Icon(
                Icons.lock_rounded,
                color: CloudColors.textMuted.withValues(alpha: 0.78),
                size: size * 0.22,
              ),
            ),
        ],
      ),
    );
  }
}

String? _badgeAssetFor(IconData icon, bool earned, [String? assetName]) {
  final fileName = assetName ?? _badgeAssetFileNameFor(icon);
  if (fileName == null) {
    return null;
  }
  if (earned) {
    return 'assets/badges/color/$fileName.png';
  }
  return 'assets/badges/locked/${fileName}_locked.png';
}

String? _badgeAssetFileNameFor(IconData icon) {
  if (icon == Icons.cloud_done_rounded) {
    return 'first_sky';
  }
  if (icon == Icons.water_drop_rounded) {
    return 'rainbow_moment';
  }
  if (icon == Icons.local_fire_department_rounded) {
    return 'week_streak';
  }
  if (icon == Icons.pets_rounded) {
    return 'lookalike_cloud';
  }
  if (icon == Icons.eco_rounded) {
    return 'full_day_cycle';
  }
  if (icon == Icons.map_rounded) {
    return 'first_collect';
  }
  if (icon == Icons.auto_awesome_rounded) {
    return 'rare_cloud';
  }
  if (icon == Icons.favorite_rounded) {
    return 'loved_sky';
  }
  if (icon == Icons.collections_bookmark_rounded) {
    return 'basic_dex_complete';
  }
  return null;
}
