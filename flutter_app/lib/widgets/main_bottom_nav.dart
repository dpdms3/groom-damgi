part of '../main.dart';

class _MainBottomNav extends StatelessWidget {
  const _MainBottomNav({this.activeTab});

  final _MainTab? activeTab;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        height: 86,
        padding: const EdgeInsets.fromLTRB(
            CloudLayout.screenPadding, 4, CloudLayout.screenPadding, 8),
        decoration: BoxDecoration(
          color: CloudColors.background.withValues(alpha: 0.96),
          border: Border(
            top: BorderSide(
              color: CloudColors.lockBorder.withValues(alpha: 0.35),
            ),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _MainNavItem(
              label: '도감',
              iconName: 'dex',
              active: activeTab == _MainTab.dex,
              onTap: () => _openMainTab(context, _MainTab.dex),
            ),
            _MainNavItem(
              label: '피드',
              iconName: 'feed',
              active: activeTab == _MainTab.feed,
              onTap: () => _openMainTab(context, _MainTab.feed),
            ),
            Transform.translate(
              offset: const Offset(0, -10),
              child: Container(
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: CloudShadow.accent,
                ),
                child: Material(
                  color: CloudColors.accent,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _openCamera(context),
                    child: const SizedBox(
                      width: 58,
                      height: 58,
                      child: Icon(Icons.add_rounded,
                          color: Colors.white, size: 34),
                    ),
                  ),
                ),
              ),
            ),
            _MainNavItem(
              label: '타임랩스',
              iconName: 'timelapse',
              active: activeTab == _MainTab.timelapse,
              onTap: () => _openMainTab(context, _MainTab.timelapse),
            ),
            _MainNavItem(
              label: '나',
              iconName: 'me',
              active: activeTab == _MainTab.me,
              onTap: () => _openMainTab(context, _MainTab.me),
            ),
          ],
        ),
      ),
    );
  }
}

class _MainNavItem extends StatelessWidget {
  const _MainNavItem({
    required this.label,
    required this.iconName,
    this.active = false,
    this.onTap,
  });

  final String label;
  final String iconName;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(
          width: 58,
          height: 54,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/tabbar/$iconName${active ? '_active' : ''}.png',
                  width: 24,
                  height: 24,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color:
                            active ? CloudColors.accent : CloudColors.textMuted,
                        fontSize: 10.5,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                        letterSpacing: 0,
                        height: 1,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
