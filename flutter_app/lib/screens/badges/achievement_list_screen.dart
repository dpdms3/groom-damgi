part of '../../main.dart';

class AchievementListScreen extends StatefulWidget {
  const AchievementListScreen({
    super.key,
    this.highlightBadgeIds = const <String>[],
  });

  final List<String> highlightBadgeIds;

  @override
  State<AchievementListScreen> createState() => _AchievementListScreenState();
}

class _AchievementListScreenState extends State<AchievementListScreen> {
  Set<String>? _entryUnseenBadgeIds;
  bool _clearScheduled = false;

  void _captureEntryUnseenBadges(Set<String> unseenBadgeIds) {
    _entryUnseenBadgeIds ??= unseenBadgeIds;
  }

  void _scheduleClearUnseenBadges(Set<String> unseenBadgeIds) {
    if (_clearScheduled || unseenBadgeIds.isEmpty) {
      return;
    }
    _clearScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      unawaited(_clearUnseenAchievements(unseenBadgeIds));
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CloudColors.background,
      body: ValueListenableBuilder<_AuthSessionSnapshot>(
        valueListenable: _authSession,
        builder: (context, auth, _) {
          return ValueListenableBuilder<app_data.AppState>(
            valueListenable: _appState,
            builder: (context, appState, _) {
              final visibleState =
                  auth.isSignedIn ? appState : app_data.AppState.empty();
              final achievements = _buildAchievementData(visibleState);
              final unseenBadgeIds = auth.isSignedIn
                  ? appState.unseenBadgeIds.toSet()
                  : <String>{};
              if (auth.isSignedIn) {
                _captureEntryUnseenBadges(unseenBadgeIds);
                _scheduleClearUnseenBadges(unseenBadgeIds);
              }
              final highlightedIds = {
                ...widget.highlightBadgeIds,
                ...?_entryUnseenBadgeIds,
              };

              return CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(
                          CloudLayout.screenPadding,
                          CloudLayout.headerTopPadding,
                          CloudLayout.screenPadding,
                          20),
                      decoration: const BoxDecoration(
                          gradient: CloudGradients.skyHeader),
                      child: SafeArea(
                        bottom: false,
                        child: Row(
                          children: [
                            _FeedBackButton(
                                onTap: () => Navigator.of(context).pop()),
                            const SizedBox(width: 12),
                            Text(
                              '업적 전체보기',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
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
                  if (!auth.isSignedIn)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          CloudLayout.screenPadding,
                          CloudLayout.pageTopGap,
                          CloudLayout.screenPadding,
                          0,
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                                maxWidth: CloudLayout.maxContentWidth),
                            child: const _AuthPromptCard(
                              title: '로그인하면 배지를 얻을 수 있어요',
                              description: '촬영하고 구름을 수집하면 잠긴 배지가 하나씩 열려요.',
                            ),
                          ),
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                        CloudLayout.screenPadding,
                        auth.isSignedIn ? CloudLayout.headerTopPadding : 14,
                        CloudLayout.screenPadding,
                        26),
                    sliver: SliverGrid(
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 170,
                        mainAxisExtent: 146,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final achievement = achievements[index];
                          return _AchievementGridTile(
                            data: achievement,
                            highlighted: highlightedIds.contains(
                              achievement.id,
                            ),
                          );
                        },
                        childCount: achievements.length,
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _AchievementGridTile extends StatelessWidget {
  const _AchievementGridTile({
    required this.data,
    required this.highlighted,
  });

  final _AchievementData data;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final assetPath = _badgeAssetFor(data.icon, data.earned, data.assetName);
    final accentColor = data.color;
    final borderColor = highlighted
        ? accentColor.withValues(alpha: 0.72)
        : CloudColors.lockBorder.withValues(alpha: 0.5);
    final shadows = highlighted
        ? [
            BoxShadow(
              color: accentColor.withValues(alpha: 0.22),
              blurRadius: 28,
              spreadRadius: -4,
              offset: const Offset(0, 14),
            ),
            const BoxShadow(
              color: Color(0x145A465A),
              blurRadius: 18,
              spreadRadius: -6,
              offset: Offset(0, 8),
            ),
          ]
        : data.earned
            ? CloudShadow.card
            : null;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: double.infinity,
          height: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color:
                data.earned ? CloudColors.surfaceWarm : CloudColors.lockSurface,
            borderRadius: BorderRadius.circular(CloudRadius.card),
            border:
                Border.all(color: borderColor, width: highlighted ? 1.4 : 1),
            boxShadow: shadows,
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
                      fontWeight:
                          data.earned ? FontWeight.w700 : FontWeight.w500,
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
        ),
        if (highlighted)
          Positioned(
            top: -6,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: accentColor,
                borderRadius: BorderRadius.circular(999),
                boxShadow: [
                  BoxShadow(
                    color: accentColor.withValues(alpha: 0.24),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Text(
                '새로 획득',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0,
                      height: 1,
                    ),
              ),
            ),
          ),
      ],
    );
  }
}

class _AchievementData {
  const _AchievementData(
    this.id,
    this.title,
    this.icon,
    this.earned,
    this.color, [
    this.assetName,
  ]);

  final String id;
  final String title;
  final IconData icon;
  final bool earned;
  final Color color;
  final String? assetName;
}

List<_AchievementData> _buildAchievementData(app_data.AppState state) {
  return [
    for (final badge in app_data.badgeCatalog)
      _AchievementData(
        badge.id,
        badge.title,
        _achievementIconFor(badge.iconKey),
        state.badgeProgress[badge.id]?.earned ?? false,
        _achievementColorFor(badge.id),
        badge.assetName,
      ),
  ];
}

IconData _achievementIconFor(String iconKey) {
  return switch (iconKey) {
    'cloud_done' => Icons.cloud_done_rounded,
    'local_fire_department' => Icons.local_fire_department_rounded,
    'calendar_month' => Icons.calendar_month_rounded,
    'search' => Icons.search_rounded,
    'grid_view' => Icons.grid_view_rounded,
    'inventory' => Icons.inventory_2_rounded,
    'verified' => Icons.verified_rounded,
    'check_circle' => Icons.check_circle_rounded,
    'task_alt' => Icons.task_alt_rounded,
    'home' => Icons.home_rounded,
    'auto_awesome' => Icons.auto_awesome_rounded,
    'pets' => Icons.pets_rounded,
    'water_drop' => Icons.water_drop_rounded,
    'nightlight' => Icons.nightlight_round,
    'favorite' => Icons.favorite_rounded,
    'group' => Icons.group_rounded,
    'wb_twilight' => Icons.wb_twilight_rounded,
    'wb_sunny' => Icons.wb_sunny_rounded,
    'dark_mode' => Icons.dark_mode_rounded,
    'wb_sunny_outlined' => Icons.wb_sunny_outlined,
    _ => Icons.star_rounded,
  };
}

Color _achievementColorFor(String badgeId) {
  return switch (badgeId) {
    'first_sky' || 'week_streak' || 'dawn_captured' => CloudColors.accent,
    'month_streak' ||
    'special_dex_complete' ||
    'lookalike_cloud' ||
    'first_like' ||
    'loved_sky' ||
    'dusk_captured' =>
      CloudColors.accentDusk,
    'first_collect' ||
    'ten_clouds' ||
    'rare_dex_complete' ||
    'rare_cloud' ||
    'moon_cloud' ||
    'sky_friend' ||
    'night_captured' =>
      HomeScreen._blue,
    'phenomena_dex_complete' || 'rainbow_moment' => HomeScreen._mint,
    _ => HomeScreen._amber,
  };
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
