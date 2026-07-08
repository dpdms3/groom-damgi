import 'package:flutter/material.dart';

void main() {
  runApp(const GroomDamgiApp());
}

class GroomDamgiApp extends StatelessWidget {
  const GroomDamgiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '구름담기',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF5DADEC),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF4F8FB),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static const _ink = Color(0xFF17324D);
  static const _muted = Color(0xFF6B7C8F);
  static const _blue = Color(0xFF5DADEC);
  static const _mint = Color(0xFF74D3B4);
  static const _amber = Color(0xFFF7C948);
  static const _rose = Color(0xFFFF8A8A);
  static const _locked = Color(0xFFB8C0C9);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: SkyBackdrop()),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight - 44,
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _TopBar(),
                        SizedBox(height: 24),
                        _TodaySkyCard(),
                        SizedBox(height: 18),
                        _CaptureButton(),
                        SizedBox(height: 18),
                        _RareSkyNotice(),
                        SizedBox(height: 18),
                        _FeatureShortcuts(),
                        SizedBox(height: 18),
                        _CollectionProgress(),
                        SizedBox(height: 18),
                        _RecentBadges(),
                        SizedBox(height: 18),
                        _FeedEntryButton(),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class SkyBackdrop extends StatelessWidget {
  const SkyBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _SkyPainter(),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFDDF1FF), Color(0xFFF8FBF7)],
          ),
        ),
      ),
    );
  }
}

class _SkyPainter extends CustomPainter {
  const _SkyPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final sunPaint = Paint()..color = const Color(0xFFFFD978);
    canvas.drawCircle(Offset(size.width - 64, 76), 34, sunPaint);

    final cloudPaint = Paint()..color = Colors.white.withValues(alpha: 0.78);
    _drawCloud(canvas, cloudPaint, const Offset(28, 112), 0.88);
    _drawCloud(canvas, cloudPaint, Offset(size.width - 154, 178), 0.72);
    _drawCloud(canvas, cloudPaint, Offset(42, size.height - 118), 1.1);
  }

  void _drawCloud(Canvas canvas, Paint paint, Offset origin, double scale) {
    final path = Path()
      ..addOval(Rect.fromLTWH(
          origin.dx, origin.dy + 24 * scale, 88 * scale, 42 * scale))
      ..addOval(Rect.fromLTWH(
          origin.dx + 24 * scale, origin.dy, 62 * scale, 62 * scale))
      ..addOval(Rect.fromLTWH(origin.dx + 72 * scale, origin.dy + 16 * scale,
          70 * scale, 50 * scale))
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(origin.dx + 8 * scale, origin.dy + 38 * scale,
              144 * scale, 42 * scale),
          Radius.circular(24 * scale),
        ),
      );
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '구름담기',
              style: TextStyle(
                color: HomeScreen._ink,
                fontSize: 28,
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'AI가 구름을 판별하고 도감을 채워요',
              style: TextStyle(
                color: HomeScreen._muted,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.86),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(Icons.notifications_none_rounded,
              color: HomeScreen._ink),
        ),
      ],
    );
  }
}

class _TodaySkyCard extends StatelessWidget {
  const _TodaySkyCard();

  static const _hasTodayPhoto = true;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF3D82B8).withValues(alpha: 0.12),
            blurRadius: 28,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF7FF),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  '오늘의 하늘카드',
                  style: TextStyle(
                    color: HomeScreen._blue,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              const Spacer(),
              const Icon(Icons.wb_sunny_rounded,
                  color: HomeScreen._amber, size: 28),
            ],
          ),
          const SizedBox(height: 20),
          if (_hasTodayPhoto) ...[
            Container(
              height: 156,
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: const Color(0xFFEAF7FF),
                borderRadius: BorderRadius.circular(22),
              ),
              child: CustomPaint(
                painter: _CardCloudPainter(),
                child: const SizedBox.expand(),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              '권적운',
              style: TextStyle(
                color: HomeScreen._ink,
                fontSize: 30,
                height: 1.05,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 10),
            const Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _InfoPill(
                    icon: Icons.calendar_today_rounded, label: '2026.07.07'),
                _InfoPill(icon: Icons.place_rounded, label: '서울 성동구'),
                _InfoPill(icon: Icons.cloud_rounded, label: '얇은 조각 구름'),
              ],
            ),
          ] else ...[
            const Text(
              '아직 오늘 담은 하늘이 없어요',
              style: TextStyle(
                color: HomeScreen._ink,
                fontSize: 26,
                height: 1.12,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              '첫 사진을 찍으면 구름 종류, 날짜, 위치가 이 카드에 기록돼요.',
              style: TextStyle(
                color: HomeScreen._muted,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.photo_camera_rounded),
                label: const Text('촬영하기'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F8FB),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: HomeScreen._blue, size: 15),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: HomeScreen._muted,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _CardCloudPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final shadow = Paint()
      ..color = const Color(0xFFBBDDF4).withValues(alpha: 0.42);
    final white = Paint()..color = Colors.white;
    final accent = Paint()
      ..color = const Color(0xFF74D3B4).withValues(alpha: 0.24);

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.5, size.height * 0.86),
        width: size.width * 0.72,
        height: 24,
      ),
      shadow,
    );
    canvas.drawCircle(Offset(size.width * 0.32, size.height * 0.5), 42, white);
    canvas.drawCircle(Offset(size.width * 0.48, size.height * 0.34), 56, white);
    canvas.drawCircle(Offset(size.width * 0.66, size.height * 0.52), 46, white);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
            size.width * 0.22, size.height * 0.48, size.width * 0.58, 50),
        const Radius.circular(30),
      ),
      white,
    );
    canvas.drawCircle(Offset(size.width * 0.7, size.height * 0.24), 14, accent);
    canvas.drawCircle(Offset(size.width * 0.2, size.height * 0.22), 8, accent);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CaptureButton extends StatelessWidget {
  const _CaptureButton();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 68,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: HomeScreen._ink,
          foregroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        ),
        onPressed: () {},
        icon: const Icon(Icons.photo_camera_rounded, size: 26),
        label: const Text(
          '오늘의 구름 촬영하기',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
        ),
      ),
    );
  }
}

class _RareSkyNotice extends StatelessWidget {
  const _RareSkyNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4D6),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: HomeScreen._amber.withValues(alpha: 0.34)),
      ),
      child: const Row(
        children: [
          Icon(Icons.campaign_rounded, color: HomeScreen._amber, size: 30),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '오늘의 희귀 하늘 알림',
                  style: TextStyle(
                    color: HomeScreen._ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  '핑크 노을 가능성 높음 · 서울 84명 발견',
                  style: TextStyle(
                    color: HomeScreen._muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: HomeScreen._ink),
        ],
      ),
    );
  }
}

class _FeatureShortcuts extends StatelessWidget {
  const _FeatureShortcuts();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _ShortcutTile(
                icon: Icons.map_rounded,
                title: '하늘 지도',
                value: '광주 34명',
                color: HomeScreen._blue,
              ),
            ),
            SizedBox(width: 10),
            Expanded(
              child: _PhotoScoreTile(),
            ),
          ],
        ),
        SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _ShortcutTile(
                icon: Icons.movie_creation_rounded,
                title: '타임랩스',
                value: '7일 기록',
                color: HomeScreen._mint,
              ),
            ),
            SizedBox(width: 10),
            Expanded(
              child: _AiExplanationTile(),
            ),
          ],
        ),
      ],
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 132,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: HomeScreen._muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: HomeScreen._ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PhotoScoreTile extends StatelessWidget {
  const _PhotoScoreTile();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 132,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: HomeScreen._rose.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: HomeScreen._rose.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.speed_rounded,
                  color: HomeScreen._rose,
                  size: 20,
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  '사진 점수',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: HomeScreen._muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            '92점',
            style: TextStyle(
              color: HomeScreen._ink,
              fontSize: 24,
              height: 1,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 9),
          const Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [
              _MiniScorePill(label: '구도', score: 88),
              _MiniScorePill(label: '색감', score: 95),
              _MiniScorePill(label: '선명도', score: 91),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniScorePill extends StatelessWidget {
  const _MiniScorePill({
    required this.label,
    required this.score,
  });

  final String label;
  final int score;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F8FB),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$label $score',
        style: const TextStyle(
          color: HomeScreen._muted,
          fontSize: 10,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _AiExplanationTile extends StatelessWidget {
  const _AiExplanationTile();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 132,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: HomeScreen._amber.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: HomeScreen._amber.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.psychology_rounded,
                  color: HomeScreen._amber,
                  size: 20,
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'AI 설명',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: HomeScreen._muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            '높은 하늘의 얇은 구름',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: HomeScreen._ink,
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            '작은 얼음 알갱이가 모여 비늘처럼 흩어져 보여요.',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: HomeScreen._muted,
              fontSize: 11,
              height: 1.3,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _CollectionProgress extends StatefulWidget {
  const _CollectionProgress();

  @override
  State<_CollectionProgress> createState() => _CollectionProgressState();
}

class _CollectionProgressState extends State<_CollectionProgress> {
  int _selectedIndex = 0;

  static const _sections = [
    _AtlasSectionData(
      chipLabel: '기본',
      title: '기본 구름 도감',
      count: '6 / 12',
      items: [
        _AtlasItemData(
            name: '권운',
            icon: Icons.air_rounded,
            color: HomeScreen._blue,
            collected: true),
        _AtlasItemData(
            name: '적운',
            icon: Icons.cloud_rounded,
            color: HomeScreen._mint,
            collected: true),
        _AtlasItemData(
            name: '층운',
            icon: Icons.foggy,
            color: HomeScreen._amber,
            collected: true),
        _AtlasItemData(
            name: '미수집',
            icon: Icons.cloud_queue_rounded,
            color: HomeScreen._locked,
            collected: false),
      ],
    ),
    _AtlasSectionData(
      chipLabel: '희귀',
      title: '희귀 구름 도감',
      count: '1 / 8',
      items: [
        _AtlasItemData(
            name: '무지개구름',
            icon: Icons.auto_awesome_rounded,
            color: HomeScreen._rose,
            collected: true),
        _AtlasItemData(
            name: '미수집',
            icon: Icons.cloud_queue_rounded,
            color: HomeScreen._locked,
            collected: false),
        _AtlasItemData(
            name: '미수집',
            icon: Icons.cloud_queue_rounded,
            color: HomeScreen._locked,
            collected: false),
        _AtlasItemData(
            name: '미수집',
            icon: Icons.cloud_queue_rounded,
            color: HomeScreen._locked,
            collected: false),
      ],
    ),
    _AtlasSectionData(
      chipLabel: '특별',
      title: '특별한 구름 도감',
      count: '0 / 7',
      items: [
        _AtlasItemData(
            name: '미수집',
            icon: Icons.pets_rounded,
            color: HomeScreen._locked,
            collected: false),
        _AtlasItemData(
            name: '미수집',
            icon: Icons.star_rounded,
            color: HomeScreen._locked,
            collected: false),
        _AtlasItemData(
            name: '미수집',
            icon: Icons.favorite_rounded,
            color: HomeScreen._locked,
            collected: false),
        _AtlasItemData(
            name: '미수집',
            icon: Icons.extension_rounded,
            color: HomeScreen._locked,
            collected: false),
      ],
    ),
    _AtlasSectionData(
      chipLabel: '현상',
      title: '하늘 현상 도감',
      count: '3 / 8',
      items: [
        _AtlasItemData(
            name: '핑크 노을',
            icon: Icons.wb_twilight_rounded,
            color: HomeScreen._rose,
            collected: true),
        _AtlasItemData(
            name: '안개',
            icon: Icons.blur_on_rounded,
            color: HomeScreen._mint,
            collected: true),
        _AtlasItemData(
            name: '눈구름',
            icon: Icons.ac_unit_rounded,
            color: HomeScreen._blue,
            collected: true),
        _AtlasItemData(
            name: '미수집',
            icon: Icons.thunderstorm_rounded,
            color: HomeScreen._locked,
            collected: false),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final selectedSection = _sections[_selectedIndex];

    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PanelHeader(
            title: '도감 진행률',
            trailing: selectedSection.count,
            icon: Icons.collections_bookmark_rounded,
            color: HomeScreen._mint,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (var i = 0; i < _sections.length; i++) ...[
                _AtlasChip(
                  label: _sections[i].chipLabel,
                  selected: i == _selectedIndex,
                  onTap: () {
                    setState(() => _selectedIndex = i);
                  },
                ),
                if (i != _sections.length - 1) const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 12),
          _AtlasSection(
            title: selectedSection.title,
            count: selectedSection.count,
            items: selectedSection.items,
          ),
        ],
      ),
    );
  }
}

class _AtlasChip extends StatelessWidget {
  const _AtlasChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Container(
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? HomeScreen._ink : const Color(0xFFF4F8FB),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? Colors.white : HomeScreen._muted,
                fontSize: 12,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AtlasSectionData {
  const _AtlasSectionData({
    required this.chipLabel,
    required this.title,
    required this.count,
    required this.items,
  });

  final String chipLabel;
  final String title;
  final String count;
  final List<_AtlasItemData> items;
}

class _AtlasSection extends StatelessWidget {
  const _AtlasSection({
    required this.title,
    required this.count,
    required this.items,
  });

  final String title;
  final String count;
  final List<_AtlasItemData> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: HomeScreen._ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            Text(
              count,
              style: const TextStyle(
                color: HomeScreen._muted,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Row(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              Expanded(child: _AtlasItemTile(data: items[i])),
              if (i != items.length - 1) const SizedBox(width: 8),
            ],
          ],
        ),
      ],
    );
  }
}

class _AtlasItemData {
  const _AtlasItemData({
    required this.name,
    required this.icon,
    required this.color,
    required this.collected,
  });

  final String name;
  final IconData icon;
  final Color color;
  final bool collected;
}

class _AtlasItemTile extends StatelessWidget {
  const _AtlasItemTile({required this.data});

  final _AtlasItemData data;

  @override
  Widget build(BuildContext context) {
    final backgroundColor = data.collected
        ? data.color.withValues(alpha: 0.13)
        : const Color(0xFFE8ECF1);
    final iconColor = data.collected ? data.color : HomeScreen._locked;

    return Container(
      height: 92,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: data.collected
              ? data.color.withValues(alpha: 0.18)
              : HomeScreen._locked.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(data.collected ? data.icon : Icons.lock_rounded,
              color: iconColor, size: 28),
          if (data.collected) ...[
            const SizedBox(height: 8),
            Text(
              data.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: HomeScreen._ink,
                fontSize: 11,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RecentBadges extends StatelessWidget {
  const _RecentBadges();

  @override
  Widget build(BuildContext context) {
    return const _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PanelHeader(
            title: '최근 뱃지',
            trailing: '이번 주',
            icon: Icons.workspace_premium_rounded,
            color: HomeScreen._amber,
          ),
          SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _BadgeTile(
                  icon: Icons.filter_drama_rounded,
                  title: '첫 분석의 하늘',
                  color: HomeScreen._blue,
                  earned: true,
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: _BadgeTile(
                  icon: Icons.auto_awesome_rounded,
                  title: '무지개 포착',
                  color: HomeScreen._amber,
                  earned: false,
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: _BadgeTile(
                  icon: Icons.water_drop_rounded,
                  title: '7일 하늘',
                  color: HomeScreen._rose,
                  earned: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeedEntryButton extends StatelessWidget {
  const _FeedEntryButton();

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(62),
        side: BorderSide(color: HomeScreen._blue.withValues(alpha: 0.32)),
        backgroundColor: Colors.white.withValues(alpha: 0.72),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        foregroundColor: HomeScreen._ink,
      ),
      onPressed: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (context) => const SkyFeedScreen(),
          ),
        );
      },
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.dynamic_feed_rounded),
          SizedBox(width: 10),
          Text(
            '오늘의 하늘 피드 보기',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
          ),
          SizedBox(width: 6),
          Icon(Icons.chevron_right_rounded),
        ],
      ),
    );
  }
}

class SkyFeedScreen extends StatelessWidget {
  const SkyFeedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: SkyBackdrop()),
          SafeArea(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                    child: Row(
                      children: [
                        IconButton.filledTonal(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.chevron_left_rounded),
                          color: HomeScreen._ink,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '오늘의 하늘 피드',
                                style: TextStyle(
                                  color: HomeScreen._ink,
                                  fontSize: 26,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              SizedBox(height: 3),
                              Text(
                                '여러 사람이 담은 구름에 공감을 남겨요',
                                style: TextStyle(
                                  color: HomeScreen._muted,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                  sliver: SliverList.list(
                    children: const [
                      _FeedPostCard(
                        author: '하늘산책자',
                        location: '서울 성동구',
                        time: '오후 2:14',
                        cloudType: '권적운',
                        description: '작은 비늘처럼 흩어진 구름이 햇빛을 받아 밝게 보여요.',
                        likes: 84,
                        color: HomeScreen._blue,
                      ),
                      SizedBox(height: 14),
                      _FeedPostCard(
                        author: '노을수집가',
                        location: '광주 동구',
                        time: '오후 5:42',
                        cloudType: '핑크 노을',
                        description: '해질녘 분홍빛이 구름 아래쪽에 번져 희귀 하늘 알림 후보예요.',
                        likes: 34,
                        color: HomeScreen._rose,
                      ),
                      SizedBox(height: 14),
                      _FeedPostCard(
                        author: '구름도감러',
                        location: '부산 해운대구',
                        time: '오후 3:08',
                        cloudType: '적운',
                        description: '솜처럼 둥근 구름이 선명하게 떠 있어 기본 도감에 등록됐어요.',
                        likes: 52,
                        color: HomeScreen._mint,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedPostCard extends StatelessWidget {
  const _FeedPostCard({
    required this.author,
    required this.location,
    required this.time,
    required this.cloudType,
    required this.description,
    required this.likes,
    required this.color,
  });

  final String author;
  final String location;
  final String time;
  final String cloudType;
  final String description;
  final int likes;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.92)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF3D82B8).withValues(alpha: 0.1),
            blurRadius: 20,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: color.withValues(alpha: 0.16),
                child: Icon(Icons.person_rounded, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      author,
                      style: const TextStyle(
                        color: HomeScreen._ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$location · $time',
                      style: const TextStyle(
                        color: HomeScreen._muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  cloudType,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            height: 180,
            width: double.infinity,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF7FF),
              borderRadius: BorderRadius.circular(20),
            ),
            child: CustomPaint(
              painter: _FeedCloudPainter(accentColor: color),
              child: const SizedBox.expand(),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            description,
            style: const TextStyle(
              color: HomeScreen._muted,
              fontSize: 14,
              height: 1.55,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              FilledButton.tonalIcon(
                onPressed: () {},
                icon: const Icon(Icons.favorite_rounded, size: 18),
                label: Text('공감 $likes'),
                style: FilledButton.styleFrom(
                  foregroundColor: HomeScreen._ink,
                  backgroundColor: color.withValues(alpha: 0.13),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                label: const Text('댓글'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: HomeScreen._muted,
                  side: BorderSide(
                      color: HomeScreen._muted.withValues(alpha: 0.18)),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeedCloudPainter extends CustomPainter {
  const _FeedCloudPainter({required this.accentColor});

  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final skyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFBFE8FF), Color(0xFFF8FBF7)],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, skyPaint);

    final sunPaint = Paint()
      ..color = const Color(0xFFF7C948).withValues(alpha: 0.82);
    canvas.drawCircle(
        Offset(size.width * 0.82, size.height * 0.22), 26, sunPaint);

    final cloudPaint = Paint()..color = Colors.white.withValues(alpha: 0.92);
    canvas.drawOval(
        Rect.fromLTWH(
            size.width * 0.16, size.height * 0.45, size.width * 0.54, 58),
        cloudPaint);
    canvas.drawCircle(
        Offset(size.width * 0.3, size.height * 0.44), 34, cloudPaint);
    canvas.drawCircle(
        Offset(size.width * 0.45, size.height * 0.37), 46, cloudPaint);
    canvas.drawCircle(
        Offset(size.width * 0.61, size.height * 0.47), 34, cloudPaint);

    final accentPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 9
      ..color = accentColor.withValues(alpha: 0.42);
    canvas.drawArc(
      Rect.fromLTWH(
          size.width * 0.18, size.height * 0.5, size.width * 0.62, 68),
      0.12,
      2.8,
      false,
      accentPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _FeedCloudPainter oldDelegate) {
    return oldDelegate.accentColor != accentColor;
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.84),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.92)),
      ),
      child: child,
    );
  }
}

class _PanelHeader extends StatelessWidget {
  const _PanelHeader({
    required this.title,
    required this.trailing,
    required this.icon,
    required this.color,
  });

  final String title;
  final String trailing;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            color: HomeScreen._ink,
            fontSize: 17,
            fontWeight: FontWeight.w900,
          ),
        ),
        const Spacer(),
        Text(
          trailing,
          style: const TextStyle(
            color: HomeScreen._muted,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({
    required this.icon,
    required this.title,
    required this.color,
    required this.earned,
  });

  final IconData icon;
  final String title;
  final Color color;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 104,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: earned ? color.withValues(alpha: 0.12) : const Color(0xFFE8ECF1),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: earned
              ? color.withValues(alpha: 0.18)
              : HomeScreen._locked.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(earned ? icon : Icons.lock_rounded,
              color: earned ? color : HomeScreen._locked, size: 30),
          if (earned) ...[
            const SizedBox(height: 10),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: HomeScreen._ink,
                fontSize: 13,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
