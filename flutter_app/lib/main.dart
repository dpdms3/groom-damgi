import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'camera_preview_pane.dart';
import 'data/app_data.dart' as app_data;
import 'services/services.dart';
import 'storage/local_app_storage.dart';
import 'theme/cloud_dex_theme.dart';
import 'theme/cloud_dex_tokens.dart';
import 'widgets/mobile_app_frame.dart';

part 'widgets/main_bottom_nav.dart';
part 'screens/badges/achievement_list_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _appState.value = await _appStorage.load() ?? app_data.buildSeedAppState();
  runApp(const GroomDamgiApp());
}

const _appStorage = LocalAppStorage();
const CloudAnalysisService _cloudAnalysisService = MockCloudAnalysisService();

final ValueNotifier<app_data.AppState> _appState =
    ValueNotifier<app_data.AppState>(
  app_data.buildSeedAppState(),
);

DateTime _dateOnly(int year, int month, int day) => DateTime(year, month, day);

DateTime _dateOnlyFrom(DateTime date) =>
    DateTime(date.year, date.month, date.day);

DateTime _todayDate() => _dateOnlyFrom(DateTime.now());

DateTime _currentMonth() {
  final now = DateTime.now();
  return DateTime(now.year, now.month);
}

class _CloudHomeBackground extends StatelessWidget {
  const _CloudHomeBackground({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFFCE3D4),
                Color(0xFFF1E4F0),
                Color(0xFFDDEDF6),
              ],
            ),
          ),
        ),
        Image.asset(
          'assets/home_bg/cloudmark_bg_dawn.png',
          fit: BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          alignment: Alignment.center,
          filterQuality: FilterQuality.high,
        ),
        child,
      ],
    );
  }
}

Map<DateTime, _CalendarSkyData> _visibleCaptures(app_data.AppState state) {
  final captures = <DateTime, _CalendarSkyData>{};
  final visibleCaptures = _visibleDomainCaptures(state).toList()
    ..sort((a, b) => a.capturedAt.compareTo(b.capturedAt));

  for (final capture in visibleCaptures) {
    final cloudType = _legacyCloudType(capture.cloudType);
    captures[_dateOnlyFrom(capture.capturedAt)] = _CalendarSkyData(
      _legacySeedCaptureName(capture, cloudType),
      capture.locationLabel,
      capture.score.total,
      _legacyColorForCloudType(cloudType),
      _legacyDrawingForCloudType(cloudType),
      cloudType: cloudType,
      photoDataUrl: capture.photoDataUrl,
      scoreDetail: capture.score,
      confidence: capture.confidence,
      description: capture.description,
      similarShape: capture.similarShape,
    );
  }

  return captures;
}

Iterable<app_data.SkyCapture> _visibleDomainCaptures(
  app_data.AppState state,
) {
  final today = _todayDate();
  return state.captures.where(
    (capture) => !_dateOnlyFrom(capture.capturedAt).isAfter(today),
  );
}

CloudType _legacyCloudType(app_data.CloudType type) {
  return CloudType.values.byName(type.name);
}

String _legacySeedCaptureName(app_data.SkyCapture capture, CloudType type) {
  if (capture.cloudName.isNotEmpty) {
    return capture.cloudName;
  }
  return cloudDexInfoByType[type]?.koreanName ?? type.name;
}

Color _legacyColorForCloudType(CloudType type) {
  return switch (type) {
    CloudType.cumulus ||
    CloudType.cirrus ||
    CloudType.cirrocumulus ||
    CloudType.stratocumulus ||
    CloudType.nimbostratus ||
    CloudType.cumulonimbus =>
      HomeScreen._blue,
    CloudType.altocumulus ||
    CloudType.sunset ||
    CloudType.sunrise ||
    CloudType.moonCloud ||
    CloudType.starryNight ||
    CloudType.moonHalo =>
      HomeScreen._rose,
    CloudType.fog ||
    CloudType.snow ||
    CloudType.rainbow ||
    CloudType.lightning =>
      HomeScreen._mint,
    CloudType.kelvinHelmholtz ||
    CloudType.shell ||
    CloudType.pouch ||
    CloudType.nightGlow ||
    CloudType.longBand ||
    CloudType.cat ||
    CloudType.puppy ||
    CloudType.rabbit ||
    CloudType.heart ||
    CloudType.dino ||
    CloudType.bear =>
      HomeScreen._amber,
    CloudType.stratus => HomeScreen._locked,
  };
}

_DexDrawingType _legacyDrawingForCloudType(CloudType type) {
  return switch (type) {
    CloudType.cirrus ||
    CloudType.sunset ||
    CloudType.sunrise ||
    CloudType.moonCloud ||
    CloudType.starryNight ||
    CloudType.moonHalo =>
      _DexDrawingType.cirrus,
    CloudType.cirrocumulus => _DexDrawingType.cirrocumulus,
    CloudType.altocumulus || CloudType.snow => _DexDrawingType.altocumulus,
    CloudType.stratocumulus || CloudType.fog => _DexDrawingType.stratocumulus,
    _ => _DexDrawingType.cumulus,
  };
}

Future<void> _recordSkyCapture() async {
  final photoDataUrl = await captureCameraFrame();
  final current = _appState.value;
  final now = DateTime.now();
  final analysis = await _cloudAnalysisService.analyze(
    photoDataUrl: photoDataUrl,
    capturedAt: now,
  );
  final capture = app_data.SkyCapture.fromAnalysis(
    id: 'capture-${now.microsecondsSinceEpoch}',
    capturedAt: now,
    locationLabel: '서울 성동구',
    analysis: analysis,
    photoDataUrl: photoDataUrl,
  );
  final nextState = current.copyWith(
    captures: [...current.captures, capture],
    badgeProgress: app_data.evaluateBadgeProgress(
      previousState: current,
      newCapture: capture,
    ),
  );
  _appState.value = nextState;
  await _appStorage.save(nextState);
}

MapEntry<DateTime, _CalendarSkyData>? _latestCaptureEntry(
  app_data.AppState state,
) {
  final captures = _visibleCaptures(state);
  if (captures.isEmpty) {
    return null;
  }

  final entries = captures.entries.toList()
    ..sort((a, b) {
      final aHasPhoto = a.value.photoDataUrl != null;
      final bHasPhoto = b.value.photoDataUrl != null;
      if (aHasPhoto != bHasPhoto) {
        return aHasPhoto ? -1 : 1;
      }
      return b.key.compareTo(a.key);
    });
  return entries.first;
}

int _userPhotoCaptureCount(app_data.AppState state) {
  return _visibleCaptures(state)
      .values
      .where((capture) => capture.photoDataUrl != null)
      .length;
}

int _capturedSkyCount(app_data.AppState state) {
  return _visibleDomainCaptures(state).length;
}

int _collectedCloudCount(app_data.AppState state) {
  return _visibleDomainCaptures(state)
      .map((capture) => capture.cloudType)
      .toSet()
      .length;
}

String _formatCaptureDate(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}.$month.$day';
}

String _formatOpeningDate(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year} · $month · $day';
}

String _captureMoodLabel(_CalendarSkyData data) {
  final type = data.cloudType;
  if (type != null) {
    final info = cloudDexInfoByType[type];
    if (info != null) {
      switch (info.category) {
        case CloudDexCategory.basic:
          return '기본 구름';
        case CloudDexCategory.rare:
          return '희귀 구름';
        case CloudDexCategory.special:
          return '닮은 모양 구름';
        case CloudDexCategory.phenomena:
          return '하늘 현상';
      }
    }
  }

  return switch (data.drawingType) {
    _DexDrawingType.cumulus => '몽글한 구름',
    _DexDrawingType.cirrus => '얇은 조각 구름',
    _DexDrawingType.cirrocumulus => '비늘 같은 구름',
    _DexDrawingType.altocumulus => '작은 덩어리 구름',
    _DexDrawingType.stratocumulus => '넓게 흐른 구름',
  };
}

class GroomDamgiApp extends StatelessWidget {
  const GroomDamgiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '구름담기',
      theme: buildCloudTheme(),
      builder: (context, child) {
        return MobileAppFrame(child: child ?? const SizedBox.shrink());
      },
      home: const SplashScreen(),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _isOpening = false;

  void _openOpeningScreen() {
    if (_isOpening) {
      return;
    }
    _isOpening = true;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (context, animation, secondaryAnimation) {
          return const OpeningSkyScreen();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _openOpeningScreen,
        child: _CloudHomeBackground(
          child: Stack(
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 36),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(
                        'assets/brand/cloudmark_wordmark.png',
                        width: 190,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                      ),
                      const SizedBox(height: 18),
                      Text(
                        '매일의 하늘을 담다',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        softWrap: false,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: const Color(0xFFA89EA6),
                              fontSize: 16,
                              letterSpacing: 0.5,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class OpeningSkyScreen extends StatelessWidget {
  const OpeningSkyScreen({super.key});

  void _enterCamera(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => const CameraCaptureScreen(),
      ),
    );
  }

  void _enterDex(BuildContext context) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (context) => const CloudDexScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _CloudHomeBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Stack(
                children: [
                  const Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _OpeningGlowPainter(),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    left: 0,
                    right: 0,
                    child: Text(
                      _formatOpeningDate(_todayDate()),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: const Color(0xFF9F969F),
                            fontSize: 20,
                            letterSpacing: 8,
                          ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: 10,
                    child: _OpeningCloseButton(
                      onTap: () => _enterDex(context),
                    ),
                  ),
                  Align(
                    alignment: const Alignment(0, -0.17),
                    child: Text(
                      '잠시 고개를 들어\n오늘의 하늘을\n바라보세요',
                      textAlign: TextAlign.center,
                      strutStyle: const StrutStyle(
                        fontSize: 36,
                        height: 1.65,
                        forceStrutHeight: true,
                      ),
                      textHeightBehavior: const TextHeightBehavior(
                        applyHeightToFirstAscent: false,
                        applyHeightToLastDescent: false,
                      ),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: CloudColors.textPrimary,
                            fontSize: 36,
                            height: 1.65,
                            letterSpacing: 0,
                            fontWeight: FontWeight.w300,
                          ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _OpeningCaptureButton(
                            onTap: () => _enterCamera(context),
                          ),
                          const SizedBox(height: 28),
                          Text(
                            '오늘 하늘을 담은 사람 · 2,481명',
                            textAlign: TextAlign.center,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: CloudColors.textMuted,
                                  fontSize: 16,
                                  letterSpacing: 0,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OpeningCloseButton extends StatelessWidget {
  const _OpeningCloseButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.62),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: const SizedBox(
          width: 60,
          height: 60,
          child: Icon(
            Icons.close_rounded,
            color: Color(0xFF5F5966),
            size: 34,
          ),
        ),
      ),
    );
  }
}

class _OpeningCaptureButton extends StatelessWidget {
  const _OpeningCaptureButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 188,
      height: 188,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 150,
            height: 150,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: 0.36)),
            ),
          ),
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.72),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF9BA9BC).withValues(alpha: 0.18),
                  blurRadius: 32,
                  offset: const Offset(0, 18),
                ),
              ],
            ),
          ),
          Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 120,
                height: 120,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.add_rounded,
                      color: Color(0xFF5C6D80),
                      size: 34,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '담기',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: const Color(0xFF6E7C8C),
                            fontSize: 18,
                            letterSpacing: 0,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OpeningGlowPainter extends CustomPainter {
  const _OpeningGlowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.28);
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFFF2BE).withValues(alpha: 0.6),
          const Color(0xFFFFFFFF).withValues(alpha: 0.22),
          const Color(0x00FFFFFF),
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(
        Rect.fromCircle(center: center, radius: size.width * 0.36),
      );
    canvas.drawCircle(center, size.width * 0.36, glowPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

enum _MainTab {
  dex,
  feed,
  timelapse,
  me,
}

void _openMainTab(BuildContext context, _MainTab tab) {
  final Widget screen = switch (tab) {
    _MainTab.dex => const CloudDexScreen(),
    _MainTab.feed => const SkyFeedScreen(),
    _MainTab.timelapse => const TimelapseScreen(),
    _MainTab.me => const MySkyScreen(),
  };

  Navigator.of(context).pushReplacement(
    MaterialPageRoute<void>(builder: (context) => screen),
  );
}

void _openCamera(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => const CameraCaptureScreen(),
    ),
  );
}

void _closeCamera(BuildContext context) {
  if (Navigator.of(context).canPop()) {
    Navigator.of(context).pop();
    return;
  }

  Navigator.of(context).pushReplacement(
    MaterialPageRoute<void>(
      builder: (context) => const OpeningSkyScreen(),
    ),
  );
}

class CameraCaptureScreen extends StatelessWidget {
  const CameraCaptureScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF211E26),
      body: Stack(
        children: [
          const Positioned.fill(
            child: CameraPreviewPane(),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
              child: Column(
                children: [
                  Row(
                    children: [
                      _CameraIconButton(
                        icon: Icons.close_rounded,
                        onTap: () => _closeCamera(context),
                      ),
                      const Spacer(),
                      Visibility(
                        visible: false,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.28),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '오늘의 구름 촬영',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _CameraShutterButton(
                        onTap: () async {
                          await _recordSkyCapture();
                          if (!context.mounted) {
                            return;
                          }
                          _closeCamera(context);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CameraIconButton extends StatelessWidget {
  const _CameraIconButton({
    required this.icon,
    required this.onTap,
  });

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.28),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Icon(icon, color: Colors.white, size: 28),
        ),
      ),
    );
  }
}

class _CameraShutterButton extends StatelessWidget {
  const _CameraShutterButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.88),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 82,
          height: 82,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.9),
              width: 6,
            ),
          ),
          child: Container(
            width: 58,
            height: 58,
            decoration: const BoxDecoration(
              color: CloudColors.accent,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

class CloudDexScreen extends StatefulWidget {
  const CloudDexScreen({super.key});

  @override
  State<CloudDexScreen> createState() => _CloudDexScreenState();
}

class _CloudDexScreenState extends State<CloudDexScreen> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<app_data.AppState>(
      valueListenable: _appState,
      builder: (context, appState, _) {
        final sections = _buildAtlasSections(appState);
        final section = sections[_selectedIndex];

        return Scaffold(
          backgroundColor: CloudColors.background,
          body: Stack(
            children: [
              CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: _CloudDexHeader(
                      totalCount: _collectedCloudCount(appState),
                      totalGoal: _atlasGoalCount(sections),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                            maxWidth: CloudLayout.maxContentWidth),
                        child: SizedBox(
                          width: double.infinity,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                                CloudLayout.screenPadding,
                                CloudLayout.pageTopGap,
                                CloudLayout.screenPadding,
                                0),
                            child: _CloudDexCategoryTabs(
                              sections: sections,
                              selectedIndex: _selectedIndex,
                              onSelected: (index) {
                                setState(() => _selectedIndex = index);
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                            maxWidth: CloudLayout.maxContentWidth),
                        child: SizedBox(
                          width: double.infinity,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                                CloudLayout.screenPadding,
                                14,
                                CloudLayout.screenPadding,
                                10),
                            child: Text(
                              '${section.title.replaceAll(' 도감', '')} · ${section.count}종 발견',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                    color: HomeScreen._rose,
                                    fontSize: 14,
                                    letterSpacing: 0,
                                  ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                            maxWidth: CloudLayout.maxContentWidth),
                        child: SizedBox(
                          width: double.infinity,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                                CloudLayout.screenPadding,
                                0,
                                CloudLayout.screenPadding,
                                CloudLayout.bottomNavClearance),
                            child: GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate:
                                  const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 136,
                                mainAxisExtent: 148,
                                mainAxisSpacing: 14,
                                crossAxisSpacing: 12,
                              ),
                              itemCount: section.items.length,
                              itemBuilder: (context, index) {
                                return _CloudDexCard(
                                    data: section.items[index]);
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const Align(
                alignment: Alignment.bottomCenter,
                child: _MainBottomNav(activeTab: _MainTab.dex),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CloudDexHeader extends StatelessWidget {
  const _CloudDexHeader({
    required this.totalCount,
    required this.totalGoal,
  });

  final int totalCount;
  final int totalGoal;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 116),
      padding: const EdgeInsets.fromLTRB(
          CloudLayout.screenPadding,
          CloudLayout.headerTopPadding,
          CloudLayout.screenPadding,
          CloudLayout.sectionGap),
      decoration: const BoxDecoration(
        gradient: CloudGradients.skyHeader,
      ),
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: CloudLayout.maxContentWidth),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MY CLOUD DEX',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: const Color(0xFF9A8F9B),
                              fontSize: 10,
                              letterSpacing: 4,
                            ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '구름 담기',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              color: CloudColors.textPrimary,
                              fontSize: 26,
                              height: 1,
                              letterSpacing: 0,
                            ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '지금까지 $totalCount종의 하늘을 담았어요',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: CloudColors.textSecondary,
                              fontSize: 13,
                              letterSpacing: 0,
                            ),
                      ),
                    ],
                  ),
                ),
                _DexProgressRing(
                  count: totalCount,
                  goal: totalGoal,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DexProgressRing extends StatelessWidget {
  const _DexProgressRing({
    required this.count,
    required this.goal,
  });

  final int count;
  final int goal;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 58,
      height: 58,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CircularProgressIndicator(
            value: goal == 0 ? 0 : count / goal,
            strokeWidth: 5,
            color: CloudColors.accent,
            backgroundColor: CloudColors.ringTrack,
            strokeCap: StrokeCap.round,
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '$count',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: CloudColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      height: 1,
                    ),
              ),
              Text(
                '/ $goal',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: CloudColors.textSecondary,
                      fontSize: 10,
                      height: 1.2,
                    ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CloudDexCategoryTabs extends StatelessWidget {
  const _CloudDexCategoryTabs({
    required this.sections,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<_AtlasSectionData> sections;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                for (var i = 0; i < sections.length; i++) ...[
                  _CloudDexTab(
                    label: sections[i].chipLabel,
                    selected: i == selectedIndex,
                    onTap: () => onSelected(i),
                  ),
                  if (i != sections.length - 1) const SizedBox(width: 10),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CloudDexTab extends StatelessWidget {
  const _CloudDexTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? CloudColors.accent : Colors.white,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected ? CloudShadow.accent : CloudShadow.card,
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: selected ? Colors.white : CloudColors.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                ),
          ),
        ),
      ),
    );
  }
}

class _CloudDexCard extends StatelessWidget {
  const _CloudDexCard({required this.data});

  final _AtlasItemData data;

  @override
  Widget build(BuildContext context) {
    final border = data.collected
        ? Border.all(color: Colors.white.withValues(alpha: 0.9))
        : Border.all(
            color: CloudColors.lockBorder,
            style: BorderStyle.solid,
          );

    final card = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color:
            data.collected ? CloudColors.surfaceWarm : CloudColors.lockSurface,
        borderRadius: BorderRadius.circular(16),
        border: border,
        boxShadow: data.collected ? CloudShadow.card : null,
      ),
      child: data.collected
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Image.asset(
                    data.imagePath,
                    width: double.infinity,
                    height: double.infinity,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.high,
                    errorBuilder: (context, error, stackTrace) {
                      return CustomPaint(
                        painter: _DexCloudPainter(
                          type: data.drawingType,
                          color: data.color,
                        ),
                        child: const SizedBox.expand(),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              color: CloudColors.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0,
                            ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        data.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: CloudColors.textSecondary,
                              fontSize: 9.5,
                              letterSpacing: 0,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(
                  child: _LockedDexImagePlaceholder(),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Text(
                    '미발견',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: CloudColors.textMuted,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0,
                        ),
                  ),
                ),
              ],
            ),
    );

    if (!data.collected) {
      return card;
    }

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (context) => _CloudDexDetailScreen(data: data),
            ),
          );
        },
        child: card,
      ),
    );
  }
}

class _LockedDexImagePlaceholder extends StatelessWidget {
  const _LockedDexImagePlaceholder();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFE9EDF2),
            Color(0xFFF0EAF0),
          ],
        ),
      ),
      child: Center(
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.72),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.lock_rounded,
            color: CloudColors.textMuted.withValues(alpha: 0.72),
            size: 18,
          ),
        ),
      ),
    );
  }
}

class _CloudDexDetailScreen extends StatelessWidget {
  const _CloudDexDetailScreen({required this.data});

  final _AtlasItemData data;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CloudColors.background,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                    maxWidth: CloudLayout.detailContentWidth),
                child: SizedBox(
                  width: double.infinity,
                  height: 226,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Image.asset(
                          data.imagePath,
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.high,
                          errorBuilder: (context, error, stackTrace) {
                            return CustomPaint(
                              painter: _CloudDexDetailHeroPainter(
                                type: data.drawingType,
                                color: data.color,
                              ),
                            );
                          },
                        ),
                      ),
                      SafeArea(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                          child: _DetailBackButton(
                            onTap: () => Navigator.of(context).pop(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                    maxWidth: CloudLayout.detailContentWidth),
                child: Transform.translate(
                  offset: const Offset(0, -24),
                  child: _CloudDexDetailBody(data: data),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CloudDexDetailBody extends StatelessWidget {
  const _CloudDexDetailBody({required this.data});

  final _AtlasItemData data;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
          CloudLayout.screenPadding, 28, CloudLayout.screenPadding, 40),
      decoration: const BoxDecoration(
        color: CloudColors.background,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(30),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _DetailCategoryChip(label: _cloudCategoryLabel(data)),
          const SizedBox(height: 22),
          Text(
            data.name,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: CloudColors.textPrimary,
                  fontSize: 30,
                  height: 1.1,
                  letterSpacing: 0,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            data.subtitle,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: CloudColors.textSecondary,
                  fontSize: 13,
                  letterSpacing: 0,
                ),
          ),
          const SizedBox(height: 18),
          Text(
            _cloudDescription(data),
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: CloudColors.textSecondary,
                  fontSize: 15,
                  height: 1.75,
                  letterSpacing: 0,
                ),
          ),
          const SizedBox(height: 34),
          Text(
            '이 구름을 담은 순간',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: CloudColors.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                ),
          ),
          const SizedBox(height: 14),
          ValueListenableBuilder<app_data.AppState>(
            valueListenable: _appState,
            builder: (context, appState, _) {
              return _CapturedMomentGrid(
                data: data,
                photoUrls: _cloudMomentPhotoUrls(data, appState),
              );
            },
          ),
          const SizedBox(height: 32),
          _CloudInsightCard(data: data),
          const SizedBox(height: 18),
          _CloudDexMemoCard(data: data),
        ],
      ),
    );
  }
}

class _DetailBackButton extends StatelessWidget {
  const _DetailBackButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.68),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: const SizedBox(
          width: 44,
          height: 44,
          child: Icon(
            Icons.chevron_left_rounded,
            color: Color(0xFF6A6070),
            size: 30,
          ),
        ),
      ),
    );
  }
}

class _DetailCategoryChip extends StatelessWidget {
  const _DetailCategoryChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: CloudColors.accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.78)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: CloudColors.accent,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0,
            ),
      ),
    );
  }
}

class _CapturedMomentGrid extends StatelessWidget {
  const _CapturedMomentGrid({
    required this.data,
    required this.photoUrls,
  });

  final _AtlasItemData data;
  final List<String> photoUrls;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var index = 0; index < 3; index++) ...[
          Expanded(
            child: AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: _CapturedMomentTile(
                  data: data,
                  index: index,
                  photoUrl: index < photoUrls.length ? photoUrls[index] : null,
                ),
              ),
            ),
          ),
          if (index != 2) const SizedBox(width: 10),
        ],
      ],
    );
  }
}

class _CapturedMomentTile extends StatelessWidget {
  const _CapturedMomentTile({
    required this.data,
    required this.index,
    required this.photoUrl,
  });

  final _AtlasItemData data;
  final int index;
  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    final fallback = CustomPaint(
      painter: _CapturedMomentPainter(
        type: data.drawingType,
        color: _momentColor(data.color, index),
        index: index,
      ),
      child: const SizedBox.expand(),
    );

    final url = photoUrl;
    if (url == null) {
      return fallback;
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => fallback,
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                Colors.black.withValues(alpha: 0.08),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CloudInsightCard extends StatelessWidget {
  const _CloudInsightCard({required this.data});

  final _AtlasItemData data;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CloudColors.surfaceWarm,
        borderRadius: BorderRadius.circular(CloudRadius.card),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        boxShadow: CloudShadow.card,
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
                  color: data.color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  color: data.color,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'AI가 본 특징',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: CloudColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            _cloudInsight(data),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: CloudColors.textSecondary,
                  fontSize: 13,
                  height: 1.65,
                  letterSpacing: 0,
                ),
          ),
        ],
      ),
    );
  }
}

class _CloudDexMemoCard extends StatelessWidget {
  const _CloudDexMemoCard({required this.data});

  final _AtlasItemData data;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.74),
        borderRadius: BorderRadius.circular(CloudRadius.card),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        boxShadow: CloudShadow.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '도감 메모',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: CloudColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                ),
          ),
          const SizedBox(height: 12),
          Text(
            _cloudMemo(data),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: CloudColors.textSecondary,
                  fontSize: 13,
                  height: 1.65,
                  letterSpacing: 0,
                ),
          ),
        ],
      ),
    );
  }
}

class _CloudDexDetailHeroPainter extends CustomPainter {
  const _CloudDexDetailHeroPainter({
    required this.type,
    required this.color,
  });

  final _DexDrawingType type;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final skyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: 0.2),
          const Color(0xFFF4EAF0),
          CloudColors.background,
        ],
        stops: const [0, 0.62, 1],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, skyPaint);

    final cloudPaint = Paint()..color = Colors.white.withValues(alpha: 0.9);
    canvas.drawOval(
      Rect.fromLTWH(
        -size.width * 0.08,
        size.height * 0.34,
        size.width * 0.58,
        size.height * 0.34,
      ),
      cloudPaint,
    );
    canvas.drawOval(
      Rect.fromLTWH(
        size.width * 0.12,
        size.height * 0.38,
        size.width * 0.58,
        size.height * 0.34,
      ),
      cloudPaint,
    );
    canvas.drawOval(
      Rect.fromLTWH(
        size.width * 0.36,
        size.height * 0.14,
        size.width * 0.52,
        size.height * 0.35,
      ),
      cloudPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CloudDexDetailHeroPainter oldDelegate) {
    return oldDelegate.type != type || oldDelegate.color != color;
  }
}

class _CapturedMomentPainter extends CustomPainter {
  const _CapturedMomentPainter({
    required this.type,
    required this.color,
    required this.index,
  });

  final _DexDrawingType type;
  final Color color;
  final int index;

  @override
  void paint(Canvas canvas, Size size) {
    final skyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: 0.24),
          color.withValues(alpha: 0.1),
          Colors.white.withValues(alpha: 0.2),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, skyPaint);

    canvas.save();
    canvas.translate(
      size.width * (-0.04 + index * 0.04),
      size.height * (0.02 + index * 0.03),
    );
    _DexCloudPainter(type: type, color: color).paint(canvas, size);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CapturedMomentPainter oldDelegate) {
    return oldDelegate.type != type ||
        oldDelegate.color != color ||
        oldDelegate.index != index;
  }
}

String _cloudCategoryLabel(_AtlasItemData data) {
  return switch (data.category) {
    CloudDexCategory.basic => '기본 구름',
    CloudDexCategory.rare => '희귀 구름',
    CloudDexCategory.special => '특별 구름',
    CloudDexCategory.phenomena => '하늘 현상',
  };
}

String _cloudDescription(_AtlasItemData data) {
  return switch (data.drawingType) {
    _DexDrawingType.cumulus => '여름 한낮, 가장 크게 부풀어 오르는 구름. 보고 있으면 마음까지 둥실 떠오른다.',
    _DexDrawingType.cirrus => '높은 하늘에서 얇게 흩어지는 구름. 바람의 흐름을 따라 부드럽게 번진다.',
    _DexDrawingType.cirrocumulus =>
      '작은 얼음 알갱이가 모여 비늘처럼 흩어진 구름. 맑은 날 하늘을 더 선명하게 만든다.',
    _DexDrawingType.altocumulus => '작은 구름 덩어리가 줄지어 모인 구름. 양떼처럼 보이는 날이 많다.',
    _DexDrawingType.stratocumulus => '낮은 하늘에 넓게 이어지는 구름. 차분한 그늘과 부드러운 결을 만든다.',
  };
}

String _cloudInsight(_AtlasItemData data) {
  return switch (data.drawingType) {
    _DexDrawingType.cumulus =>
      '윤곽이 둥글고 아래쪽이 비교적 평평하게 보여요. 햇빛을 받은 윗부분이 밝아 입체감이 잘 살아났어요.',
    _DexDrawingType.cirrus =>
      '가늘고 긴 선이 하늘 위쪽에 퍼져 있어요. 구름의 결이 부드럽고 배경 하늘과 대비가 좋아요.',
    _DexDrawingType.cirrocumulus =>
      '작은 구름 조각들이 반복적으로 모여 있어요. 일정한 간격이 보여 도감 구분이 쉬운 사진이에요.',
    _DexDrawingType.altocumulus =>
      '둥근 조각들이 무리 지어 보여요. 색감이 부드럽고 구름의 반복 패턴이 잘 담겼어요.',
    _DexDrawingType.stratocumulus =>
      '넓은 띠 형태로 이어져 있어요. 층이 분명하고 하늘의 분위기가 안정적으로 담겼어요.',
  };
}

List<String> _cloudMomentPhotoUrls(
  _AtlasItemData data,
  app_data.AppState state,
) {
  return _visibleCaptures(state)
      .values
      .where((capture) => _captureBelongsToCloud(capture, data))
      .map((capture) => capture.photoDataUrl)
      .whereType<String>()
      .toList(growable: false);
}

bool _captureBelongsToCloud(_CalendarSkyData capture, _AtlasItemData data) {
  if (capture.cloudType != null) {
    return capture.cloudType == data.cloudType;
  }

  return capture.cloudName == data.name ||
      capture.cloudName.contains(data.name) ||
      data.name.contains(capture.cloudName);
}

String _cloudMemo(_AtlasItemData data) {
  return switch (data.drawingType) {
    _DexDrawingType.cumulus =>
      '다음에는 구름 아래쪽까지 프레임에 담으면 형태가 더 또렷하게 남아요. 밝은 낮 시간에 다시 담아보세요.',
    _DexDrawingType.cirrus =>
      '얇은 결이 사라지지 않도록 하늘을 넓게 잡아보세요. 해가 강한 시간에는 노출을 조금 낮추면 좋아요.',
    _DexDrawingType.cirrocumulus =>
      '작은 조각들이 반복되는 부분을 중앙에 두면 비늘 같은 패턴이 더 잘 보여요.',
    _DexDrawingType.altocumulus => '구름 무리가 이어지는 방향을 함께 담으면 양떼구름의 리듬이 더 잘 살아나요.',
    _DexDrawingType.stratocumulus =>
      '넓게 펼쳐진 층을 보여주기 위해 지평선이나 건물 실루엣을 조금만 함께 넣어보세요.',
  };
}

Color _momentColor(Color base, int index) {
  return switch (index) {
    0 => base,
    1 => CloudColors.accentSoft,
    _ => const Color(0xFFC9CCE8),
  };
}

class _DexCloudPainter extends CustomPainter {
  const _DexCloudPainter({
    required this.type,
    required this.color,
  });

  final _DexDrawingType type;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final skyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: 0.22),
          color.withValues(alpha: 0.1),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, skyPaint);

    final cloudPaint = Paint()..color = Colors.white.withValues(alpha: 0.9);

    switch (type) {
      case _DexDrawingType.cumulus:
        canvas.drawOval(
            Rect.fromLTWH(
                0, size.height * 0.56, size.width * 0.58, size.height * 0.24),
            cloudPaint);
        canvas.drawOval(
            Rect.fromLTWH(size.width * 0.18, size.height * 0.42,
                size.width * 0.62, size.height * 0.28),
            cloudPaint);
        canvas.drawOval(
            Rect.fromLTWH(size.width * 0.45, size.height * 0.28,
                size.width * 0.46, size.height * 0.28),
            cloudPaint);
      case _DexDrawingType.cirrus:
        for (final y in [0.32, 0.48, 0.64]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(
                size.width * 0.18,
                size.height * y,
                size.width * 0.64,
                4,
              ),
              const Radius.circular(999),
            ),
            cloudPaint,
          );
        }
      case _DexDrawingType.cirrocumulus:
        for (var row = 0; row < 2; row++) {
          for (var col = 0; col < 4; col++) {
            canvas.drawCircle(
              Offset(
                size.width * (0.18 + col * 0.18 + row * 0.05),
                size.height * (0.35 + row * 0.22),
              ),
              size.width * 0.06,
              cloudPaint,
            );
          }
        }
      case _DexDrawingType.altocumulus:
        for (var row = 0; row < 2; row++) {
          for (var col = 0; col < 4; col++) {
            canvas.drawCircle(
              Offset(
                size.width * (0.17 + col * 0.18 + row * 0.05),
                size.height * (0.36 + row * 0.23),
              ),
              size.width * 0.07,
              cloudPaint,
            );
          }
        }
      case _DexDrawingType.stratocumulus:
        for (final y in [0.32, 0.48, 0.64]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(
                size.width * 0.08,
                size.height * y,
                size.width * 0.84,
                9,
              ),
              const Radius.circular(999),
            ),
            cloudPaint,
          );
        }
    }
  }

  @override
  bool shouldRepaint(covariant _DexCloudPainter oldDelegate) {
    return oldDelegate.type != type || oldDelegate.color != color;
  }
}

class TimelapseScreen extends StatefulWidget {
  const TimelapseScreen({super.key});

  @override
  State<TimelapseScreen> createState() => _TimelapseScreenState();
}

class _TimelapseScreenState extends State<TimelapseScreen> {
  int _selectedIndex = 0;

  static const _sections = [
    _TimelapseSection(
      label: '일주일',
      title: '이번 주 하늘',
      description: '최근 7일 동안 담은 하늘을 이어 만든 짧은 기록',
      items: [
        _TimelapseItem(
          title: '7일 하늘 산책',
          range: '2026.07.01 - 07.07',
          count: '7장',
          duration: '00:18',
          color: HomeScreen._blue,
          drawingType: _DexDrawingType.cirrocumulus,
        ),
        _TimelapseItem(
          title: '퇴근길 노을 변화',
          range: '최근 5일',
          count: '5장',
          duration: '00:12',
          color: HomeScreen._rose,
          drawingType: _DexDrawingType.cirrus,
        ),
      ],
    ),
    _TimelapseSection(
      label: '계절별',
      title: '계절 컬렉션',
      description: '봄, 여름, 가을, 겨울의 하늘 색과 구름 변화를 모은 기록',
      items: [
        _TimelapseItem(
          title: '여름 구름 모음',
          range: '여름 5종 수집',
          count: '18장',
          duration: '00:34',
          color: HomeScreen._mint,
          drawingType: _DexDrawingType.cumulus,
        ),
        _TimelapseItem(
          title: '봄 하늘 조각',
          range: '봄 3종 수집',
          count: '11장',
          duration: '00:21',
          color: HomeScreen._amber,
          drawingType: _DexDrawingType.altocumulus,
        ),
      ],
    ),
    _TimelapseSection(
      label: '1년',
      title: '연말 하이라이트',
      description: '올해 찍은 하늘 사진을 모아 만든 긴 타임랩스',
      items: [
        _TimelapseItem(
          title: '2026 나의 하늘',
          range: '2026.01 - 12',
          count: '124장',
          duration: '01:08',
          color: HomeScreen._rose,
          drawingType: _DexDrawingType.stratocumulus,
        ),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final section = _sections[_selectedIndex];

    return Scaffold(
      backgroundColor: CloudColors.background,
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: _TimelapseHeader(section: section),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 16, 0, 0),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                          maxWidth: CloudLayout.maxContentWidth),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: CloudLayout.screenPadding),
                        child: _TimelapseTabs(
                          sections: _sections,
                          selectedIndex: _selectedIndex,
                          onSelected: (index) {
                            setState(() => _selectedIndex = index);
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                        maxWidth: CloudLayout.maxContentWidth),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                          CloudLayout.screenPadding,
                          CloudLayout.pageTopGap,
                          CloudLayout.screenPadding,
                          CloudLayout.bottomNavClearance),
                      child: Column(
                        children: [
                          for (var i = 0; i < section.items.length; i++) ...[
                            _TimelapseCard(item: section.items[i]),
                            if (i != section.items.length - 1)
                              const SizedBox(height: 14),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const Align(
            alignment: Alignment.bottomCenter,
            child: _MainBottomNav(activeTab: _MainTab.timelapse),
          ),
        ],
      ),
    );
  }
}

class _TimelapseHeader extends StatelessWidget {
  const _TimelapseHeader({required this.section});

  final _TimelapseSection section;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(CloudLayout.screenPadding,
          CloudLayout.headerTopPadding, CloudLayout.screenPadding, 20),
      decoration: const BoxDecoration(
        gradient: CloudGradients.skyHeader,
      ),
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: CloudLayout.maxContentWidth),
            child: SizedBox(
              width: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'SKY TIMELAPSE',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: const Color(0xFF9A8F9B),
                          fontSize: 10,
                          letterSpacing: 4,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '타임랩스',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: CloudColors.textPrimary,
                          fontSize: 26,
                          height: 1,
                          letterSpacing: 0,
                        ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    section.description,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: CloudColors.textSecondary,
                          fontSize: 13,
                          letterSpacing: 0,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimelapseTabs extends StatelessWidget {
  const _TimelapseTabs({
    required this.sections,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<_TimelapseSection> sections;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < sections.length; i++) ...[
          Expanded(
            child: _CloudDexTab(
              label: sections[i].label,
              selected: selectedIndex == i,
              onTap: () => onSelected(i),
            ),
          ),
          if (i != sections.length - 1) const SizedBox(width: 10),
        ],
      ],
    );
  }
}

class _TimelapseCard extends StatelessWidget {
  const _TimelapseCard({required this.item});

  final _TimelapseItem item;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CloudColors.surfaceWarm,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        boxShadow: CloudShadow.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: _FeedCloudPainter(
                      accentColor: item.color,
                      drawingType: item.drawingType,
                    ),
                  ),
                  Center(
                    child: Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.76),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: CloudColors.accent,
                        size: 38,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        item.duration,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            item.title,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: CloudColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _TimelapseMetaPill(
                icon: Icons.calendar_today_rounded,
                label: item.range,
              ),
              _TimelapseMetaPill(
                icon: Icons.photo_library_rounded,
                label: item.count,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TimelapseMetaPill extends StatelessWidget {
  const _TimelapseMetaPill({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: CloudColors.lockSurface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: CloudColors.textSecondary, size: 14),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: CloudColors.textSecondary,
                  fontSize: 11,
                  letterSpacing: 0,
                ),
          ),
        ],
      ),
    );
  }
}

class _TimelapseSection {
  const _TimelapseSection({
    required this.label,
    required this.title,
    required this.description,
    required this.items,
  });

  final String label;
  final String title;
  final String description;
  final List<_TimelapseItem> items;
}

class _TimelapseItem {
  const _TimelapseItem({
    required this.title,
    required this.range,
    required this.count,
    required this.duration,
    required this.color,
    required this.drawingType,
  });

  final String title;
  final String range;
  final String count;
  final String duration;
  final Color color;
  final _DexDrawingType drawingType;
}

class MySkyScreen extends StatelessWidget {
  const MySkyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CloudColors.background,
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              const SliverToBoxAdapter(child: _MySkyHeader()),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                      CloudLayout.screenPadding,
                      22,
                      CloudLayout.screenPadding,
                      CloudLayout.bottomNavClearance),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                          maxWidth: CloudLayout.maxContentWidth),
                      child: Column(
                        children: [
                          const _MyStatsRow(),
                          const SizedBox(height: CloudLayout.sectionGap),
                          _MyAchievementPreview(
                            onViewAll: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (context) =>
                                    const AchievementListScreen(),
                              ),
                            ),
                          ),
                          const SizedBox(height: CloudLayout.sectionGap),
                          const _MySkyCalendar(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const Align(
            alignment: Alignment.bottomCenter,
            child: _MainBottomNav(activeTab: _MainTab.me),
          ),
        ],
      ),
    );
  }
}

class _MySkyHeader extends StatelessWidget {
  const _MySkyHeader();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
          CloudLayout.screenPadding, 20, CloudLayout.screenPadding, 26),
      decoration: const BoxDecoration(gradient: CloudGradients.skyHeader),
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: CloudLayout.maxContentWidth),
            child: Column(
              children: [
                Container(
                  width: 74,
                  height: 74,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.7),
                    shape: BoxShape.circle,
                    boxShadow: CloudShadow.card,
                  ),
                  child: const CustomPaint(
                    painter: _MyProfileCloudPainter(),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  '하늘',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: CloudColors.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  '구름 수집가 · 2026년 5월부터',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: CloudColors.textSecondary,
                        fontSize: 12,
                        letterSpacing: 0,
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

class _MyProfileCloudPainter extends CustomPainter {
  const _MyProfileCloudPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.92);
    canvas.drawOval(
      Rect.fromLTWH(size.width * 0.17, size.height * 0.48, size.width * 0.54,
          size.height * 0.22),
      paint,
    );
    canvas.drawOval(
      Rect.fromLTWH(size.width * 0.37, size.height * 0.32, size.width * 0.43,
          size.height * 0.25),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MyStatsRow extends StatelessWidget {
  const _MyStatsRow();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<app_data.AppState>(
      valueListenable: _appState,
      builder: (context, appState, _) {
        return Row(
          children: [
            Expanded(
              child: _MyStatCard(
                value: '${_capturedSkyCount(appState)}',
                label: '담은 하늘',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _MyStatCard(
                value: '${_collectedCloudCount(appState)}',
                label: '모은 구름',
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(child: _MyStatCard(value: '6', label: '연속 기록')),
          ],
        );
      },
    );
  }
}

class _MyStatCard extends StatelessWidget {
  const _MyStatCard({
    required this.value,
    required this.label,
  });

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 82,
      decoration: BoxDecoration(
        color: CloudColors.surface,
        borderRadius: BorderRadius.circular(CloudRadius.card),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        boxShadow: CloudShadow.card,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: CloudColors.accent,
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: CloudColors.textSecondary,
                  fontSize: 11,
                  letterSpacing: 0,
                ),
          ),
        ],
      ),
    );
  }
}

class _MyAchievementPreview extends StatelessWidget {
  const _MyAchievementPreview({required this.onViewAll});

  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<app_data.AppState>(
      valueListenable: _appState,
      builder: (context, appState, _) {
        final earnedBadges = _buildAchievementData(appState)
            .where((achievement) => achievement.earned)
            .take(4)
            .toList(growable: false);
        final earnedCount = appState.badgeProgress.values
            .where((progress) => progress.earned)
            .length;

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.74),
            borderRadius: BorderRadius.circular(CloudRadius.card),
            border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
            boxShadow: CloudShadow.card,
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '업적 · $earnedCount개 획득',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: CloudColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0,
                          ),
                    ),
                  ),
                  TextButton(
                    onPressed: onViewAll,
                    child: const Text('전체 보기'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (var i = 0; i < earnedBadges.length; i++) ...[
                    Expanded(child: _MyBadgePreviewTile(data: earnedBadges[i])),
                    if (i != earnedBadges.length - 1) const SizedBox(width: 10),
                  ],
                  for (var i = earnedBadges.length; i < 4; i++) ...[
                    const Expanded(child: _EmptyBadgePreviewTile()),
                    if (i != 3) const SizedBox(width: 10),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _EmptyBadgePreviewTile extends StatelessWidget {
  const _EmptyBadgePreviewTile();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 58,
          height: 58,
          decoration: const BoxDecoration(
            color: CloudColors.lockSurface,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.lock_rounded,
            color: CloudColors.textMuted.withValues(alpha: 0.68),
            size: 22,
          ),
        ),
      ],
    );
  }
}

class _MyBadgePreviewTile extends StatelessWidget {
  const _MyBadgePreviewTile({required this.data});

  final _AchievementData data;

  @override
  Widget build(BuildContext context) {
    final color = data.earned ? data.color : CloudColors.lockSurface;
    final assetPath = _badgeAssetFor(data.icon, data.earned, data.assetName);
    return Column(
      children: [
        if (assetPath != null)
          _BadgeAssetIcon(
            assetPath: assetPath,
            earned: data.earned,
            size: 58,
          )
        else
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
            child: Icon(
              data.earned ? data.icon : Icons.lock_rounded,
              color: data.earned ? Colors.white : CloudColors.textMuted,
              size: 24,
            ),
          ),
        if (data.earned) ...[
          const SizedBox(height: 8),
          Text(
            data.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: CloudColors.textSecondary,
                  fontSize: 10,
                  letterSpacing: 0,
                ),
          ),
        ],
      ],
    );
  }
}

class _MySkyCalendar extends StatefulWidget {
  const _MySkyCalendar();

  @override
  State<_MySkyCalendar> createState() => _MySkyCalendarState();
}

class _MySkyCalendarState extends State<_MySkyCalendar> {
  DateTime _visibleMonth = _currentMonth();

  void _moveMonth(int offset) {
    setState(() {
      _visibleMonth =
          DateTime(_visibleMonth.year, _visibleMonth.month + offset);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<app_data.AppState>(
      valueListenable: _appState,
      builder: (context, appState, _) {
        final visibleCaptures = _visibleCaptures(appState);
        final monthCaptures = Map<DateTime, _CalendarSkyData>.fromEntries(
          visibleCaptures.entries.where(
            (entry) =>
                entry.key.year == _visibleMonth.year &&
                entry.key.month == _visibleMonth.month,
          ),
        );

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.74),
            borderRadius: BorderRadius.circular(CloudRadius.card),
            border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
            boxShadow: CloudShadow.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '이번 달 하늘',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: CloudColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0,
                          ),
                    ),
                  ),
                  _CalendarArrowButton(
                    icon: Icons.chevron_left_rounded,
                    onTap: () => _moveMonth(-1),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${_visibleMonth.year}년 ${_visibleMonth.month}월',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: CloudColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0,
                        ),
                  ),
                  const SizedBox(width: 10),
                  _CalendarArrowButton(
                    icon: Icons.chevron_right_rounded,
                    onTap: () => _moveMonth(1),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${monthCaptures.length}일의 하늘을 담았어요 · 날짜를 눌러보세요',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: CloudColors.textSecondary,
                      fontSize: 11,
                      letterSpacing: 0,
                    ),
              ),
              const SizedBox(height: 18),
              _CalendarGrid(
                visibleMonth: _visibleMonth,
                capturedDays: monthCaptures,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CalendarArrowButton extends StatelessWidget {
  const _CalendarArrowButton({
    required this.icon,
    required this.onTap,
  });

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: CloudColors.surfaceWarm,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 34,
          height: 34,
          child: Icon(icon, color: CloudColors.textSecondary, size: 22),
        ),
      ),
    );
  }
}

class _CalendarGrid extends StatelessWidget {
  const _CalendarGrid({
    required this.visibleMonth,
    required this.capturedDays,
  });

  final DateTime visibleMonth;
  final Map<DateTime, _CalendarSkyData> capturedDays;

  @override
  Widget build(BuildContext context) {
    const weekLabels = ['일', '월', '화', '수', '목', '금', '토'];
    return Column(
      children: [
        Row(
          children: [
            for (final label in weekLabels)
              Expanded(
                child: Center(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: CloudColors.textMuted,
                          fontSize: 10,
                          letterSpacing: 0,
                        ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 42,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
          ),
          itemBuilder: (context, index) {
            final firstDay = DateTime(visibleMonth.year, visibleMonth.month);
            final daysInMonth =
                DateTime(visibleMonth.year, visibleMonth.month + 1, 0).day;
            final day = index - firstDay.weekday % 7 + 1;
            final date = day >= 1 && day <= daysInMonth
                ? _dateOnly(visibleMonth.year, visibleMonth.month, day)
                : null;
            final data = date == null ? null : capturedDays[date];
            final isSelected = date == _todayDate();

            return _CalendarDayCell(
              day: date == null ? null : day,
              data: data,
              selected: isSelected,
              onTap: data == null
                  ? null
                  : () => _showSkyDayDetail(context, date!, data),
            );
          },
        ),
      ],
    );
  }
}

class _CalendarDayCell extends StatelessWidget {
  const _CalendarDayCell({
    required this.day,
    required this.data,
    required this.selected,
    required this.onTap,
  });

  final int? day;
  final _CalendarSkyData? data;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = data != null;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(CloudRadius.tile),
      child: InkWell(
        borderRadius: BorderRadius.circular(CloudRadius.tile),
        onTap: onTap,
        child: Container(
          alignment: Alignment.bottomRight,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: hasPhoto
                ? data!.color.withValues(alpha: 0.24)
                : CloudColors.surfaceWarm.withValues(alpha: 0.38),
            borderRadius: BorderRadius.circular(CloudRadius.tile),
            border: selected
                ? Border.all(color: CloudColors.accent, width: 2)
                : Border.all(
                    color: Colors.white.withValues(alpha: hasPhoto ? 0.46 : 0),
                  ),
          ),
          child: Text(
            day == null ? '' : '$day',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: hasPhoto ? Colors.white : CloudColors.textMuted,
                  fontSize: 9,
                  fontWeight: hasPhoto ? FontWeight.w700 : FontWeight.w400,
                ),
          ),
        ),
      ),
    );
  }
}

void _showSkyDayDetail(
  BuildContext context,
  DateTime date,
  _CalendarSkyData data,
) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (context) => _SkyDayDetailSheet(date: date, data: data),
  );
}

class _SkyDayDetailSheet extends StatelessWidget {
  const _SkyDayDetailSheet({
    required this.date,
    required this.data,
  });

  final DateTime date;
  final _CalendarSkyData data;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 26),
      decoration: const BoxDecoration(
        color: CloudColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: CloudColors.lockBorder,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '${date.year}년 ${date.month}월 ${date.day}일의 하늘',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: CloudColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                  ),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: data.photoDataUrl == null
                    ? CustomPaint(
                        painter: _FeedCloudPainter(
                          accentColor: data.color,
                          drawingType: data.drawingType,
                        ),
                      )
                    : Image.network(
                        data.photoDataUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            CustomPaint(
                          painter: _FeedCloudPainter(
                            accentColor: data.color,
                            drawingType: data.drawingType,
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${data.cloudName} · ${data.location}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: CloudColors.textSecondary,
                          fontSize: 13,
                          letterSpacing: 0,
                        ),
                  ),
                ),
                Text(
                  '${data.score}점',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: CloudColors.accent,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _MiniScorePill(label: '구도', score: 88),
                _MiniScorePill(label: '색감', score: 95),
                _MiniScorePill(label: '선명도', score: 91),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CalendarSkyData {
  const _CalendarSkyData(
    this.cloudName,
    this.location,
    this.score,
    this.color,
    this.drawingType, {
    this.cloudType,
    this.photoDataUrl,
    this.scoreDetail = const app_data.SkyScore(
      total: 0,
      composition: 0,
      color: 0,
      sharpness: 0,
    ),
    this.confidence = 0,
    this.description = '',
    this.similarShape,
  });

  final String cloudName;
  final String location;
  final int score;
  final Color color;
  final _DexDrawingType drawingType;
  final CloudType? cloudType;
  final String? photoDataUrl;
  final app_data.SkyScore scoreDetail;
  final double confidence;
  final String description;
  final String? similarShape;
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static const _ink = CloudColors.textPrimary;
  static const _muted = CloudColors.textSecondary;
  static const _blue = CloudColors.accentDay;
  static const _mint = Color(0xFF74BFA8);
  static const _amber = CloudColors.accent;
  static const _rose = CloudColors.accentDusk;
  static const _locked = CloudColors.textMuted;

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
    return const _CloudHomeBackground(
      child: SizedBox.expand(),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    return const Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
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
      ],
    );
  }
}

class _TodaySkyCard extends StatelessWidget {
  const _TodaySkyCard();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<app_data.AppState>(
      valueListenable: _appState,
      builder: (context, appState, _) {
        final latest = _latestCaptureEntry(appState);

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
              if (latest != null) ...[
                _TodaySkyImage(data: latest.value),
                const SizedBox(height: 18),
                Text(
                  latest.value.cloudName,
                  style: const TextStyle(
                    color: HomeScreen._ink,
                    fontSize: 30,
                    height: 1.05,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _InfoPill(
                      icon: Icons.calendar_today_rounded,
                      label: _formatCaptureDate(latest.key),
                    ),
                    _InfoPill(
                        icon: Icons.place_rounded,
                        label: latest.value.location),
                    _InfoPill(
                      icon: Icons.cloud_rounded,
                      label: _captureMoodLabel(latest.value),
                    ),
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
                    onPressed: () => _openCamera(context),
                    icon: const Icon(Icons.photo_camera_rounded),
                    label: const Text('촬영하기'),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _TodaySkyImage extends StatelessWidget {
  const _TodaySkyImage({required this.data});

  final _CalendarSkyData data;

  @override
  Widget build(BuildContext context) {
    final fallback = CustomPaint(
      painter: _CardCloudPainter(drawingType: data.drawingType),
      child: const SizedBox.expand(),
    );
    final photoDataUrl = data.photoDataUrl;

    return Container(
      height: 156,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFFEAF7FF),
        borderRadius: BorderRadius.circular(22),
      ),
      child: photoDataUrl == null
          ? fallback
          : Image.network(
              photoDataUrl,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => fallback,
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
  const _CardCloudPainter({this.drawingType = _DexDrawingType.cirrocumulus});

  final _DexDrawingType drawingType;

  @override
  void paint(Canvas canvas, Size size) {
    final glowColor = switch (drawingType) {
      _DexDrawingType.cumulus => HomeScreen._amber,
      _DexDrawingType.cirrus => HomeScreen._blue,
      _DexDrawingType.cirrocumulus => HomeScreen._mint,
      _DexDrawingType.altocumulus => HomeScreen._rose,
      _DexDrawingType.stratocumulus => HomeScreen._blue,
    };
    final shadow = Paint()
      ..color = const Color(0xFFBBDDF4).withValues(alpha: 0.42);
    final white = Paint()..color = Colors.white;
    final accent = Paint()..color = glowColor.withValues(alpha: 0.24);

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
        onPressed: () => _openCamera(context),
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
              child: _DynamicPhotoScoreTile(),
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
              child: _DynamicAiExplanationTile(),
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

class _DynamicPhotoScoreTile extends StatelessWidget {
  const _DynamicPhotoScoreTile();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<app_data.AppState>(
      valueListenable: _appState,
      builder: (context, appState, _) {
        final score = _latestCaptureEntry(appState)?.value.scoreDetail;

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
              Text(
                score == null || score.total == 0 ? '--점' : '${score.total}점',
                style: const TextStyle(
                  color: HomeScreen._ink,
                  fontSize: 24,
                  height: 1,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 9),
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: [
                  _MiniScorePill(label: '구도', score: score?.composition ?? 0),
                  _MiniScorePill(label: '색감', score: score?.color ?? 0),
                  _MiniScorePill(label: '선명도', score: score?.sharpness ?? 0),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DynamicAiExplanationTile extends StatelessWidget {
  const _DynamicAiExplanationTile();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<app_data.AppState>(
      valueListenable: _appState,
      builder: (context, appState, _) {
        final latest = _latestCaptureEntry(appState)?.value;
        final confidence =
            latest == null ? null : '${(latest.confidence * 100).round()}%';
        final description =
            latest?.description.isNotEmpty == true ? latest!.description : null;
        final shape = latest?.similarShape;

        return Container(
          height: 132,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.82),
            borderRadius: BorderRadius.circular(22),
            border:
                Border.all(color: HomeScreen._amber.withValues(alpha: 0.18)),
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
                  Expanded(
                    child: Text(
                      confidence == null ? 'AI 설명' : 'Mock AI · $confidence',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: HomeScreen._muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                latest?.cloudName ?? '분석 대기',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: HomeScreen._ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                shape == null
                    ? description ?? '촬영하면 AI 분석 결과가 여기에 표시돼요.'
                    : '${description ?? '특별한 모양 구름으로 기록했어요.'} · 닮은 모양 $shape',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: HomeScreen._muted,
                  fontSize: 11,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ignore: unused_element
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

// ignore: unused_element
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

  static const sections = [
    _AtlasSectionData(
      chipLabel: '기본',
      title: '기본 구름 도감',
      count: '5 / 8',
      items: [
        _AtlasItemData(
          cloudType: CloudType.cumulus,
          icon: Icons.cloud_rounded,
          color: HomeScreen._blue,
          drawingType: _DexDrawingType.cumulus,
          collected: true,
        ),
        _AtlasItemData(
          cloudType: CloudType.stratus,
          icon: Icons.cloud_queue_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
        _AtlasItemData(
          cloudType: CloudType.cirrus,
          icon: Icons.air_rounded,
          color: HomeScreen._blue,
          drawingType: _DexDrawingType.cirrus,
          collected: true,
        ),
        _AtlasItemData(
          cloudType: CloudType.cirrocumulus,
          icon: Icons.blur_on_rounded,
          color: HomeScreen._blue,
          drawingType: _DexDrawingType.cirrocumulus,
          collected: true,
        ),
        _AtlasItemData(
          cloudType: CloudType.altocumulus,
          icon: Icons.grain_rounded,
          color: HomeScreen._rose,
          drawingType: _DexDrawingType.altocumulus,
          collected: true,
        ),
        _AtlasItemData(
          cloudType: CloudType.nimbostratus,
          icon: Icons.cloud_queue_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
        _AtlasItemData(
          cloudType: CloudType.cumulonimbus,
          icon: Icons.cloud_queue_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
        _AtlasItemData(
          cloudType: CloudType.stratocumulus,
          icon: Icons.density_medium_rounded,
          color: HomeScreen._blue,
          drawingType: _DexDrawingType.stratocumulus,
          collected: true,
        ),
      ],
    ),
    _AtlasSectionData(
      chipLabel: '희귀',
      title: '희귀 구름 도감',
      count: '1 / 5',
      items: [
        _AtlasItemData(
          cloudType: CloudType.kelvinHelmholtz,
          icon: Icons.auto_awesome_rounded,
          color: HomeScreen._rose,
          drawingType: _DexDrawingType.cirrus,
          collected: true,
        ),
        _AtlasItemData(
          cloudType: CloudType.shell,
          icon: Icons.cloud_queue_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
        _AtlasItemData(
          cloudType: CloudType.pouch,
          icon: Icons.cloud_queue_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
        _AtlasItemData(
          cloudType: CloudType.nightGlow,
          icon: Icons.cloud_queue_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
        _AtlasItemData(
          cloudType: CloudType.longBand,
          icon: Icons.cloud_queue_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
      ],
    ),
    _AtlasSectionData(
      chipLabel: '특별',
      title: '특별한 구름 도감',
      count: '0 / 6',
      items: [
        _AtlasItemData(
          cloudType: CloudType.cat,
          icon: Icons.pets_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
        _AtlasItemData(
          cloudType: CloudType.puppy,
          icon: Icons.star_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
        _AtlasItemData(
          cloudType: CloudType.rabbit,
          icon: Icons.favorite_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
        _AtlasItemData(
          cloudType: CloudType.heart,
          icon: Icons.extension_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
        _AtlasItemData(
          cloudType: CloudType.dino,
          icon: Icons.park_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
        _AtlasItemData(
          cloudType: CloudType.bear,
          icon: Icons.back_hand_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
      ],
    ),
    _AtlasSectionData(
      chipLabel: '하늘 현상',
      title: '하늘 현상 도감',
      count: '3 / 9',
      items: [
        _AtlasItemData(
          cloudType: CloudType.sunset,
          icon: Icons.wb_twilight_rounded,
          color: HomeScreen._rose,
          drawingType: _DexDrawingType.cirrus,
          collected: true,
        ),
        _AtlasItemData(
          cloudType: CloudType.fog,
          icon: Icons.blur_on_rounded,
          color: HomeScreen._mint,
          drawingType: _DexDrawingType.stratocumulus,
          collected: true,
        ),
        _AtlasItemData(
          cloudType: CloudType.snow,
          icon: Icons.ac_unit_rounded,
          color: HomeScreen._blue,
          drawingType: _DexDrawingType.altocumulus,
          collected: true,
        ),
        _AtlasItemData(
          cloudType: CloudType.sunrise,
          icon: Icons.wb_sunny_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
        _AtlasItemData(
          cloudType: CloudType.moonCloud,
          icon: Icons.nightlight_round,
          color: HomeScreen._locked,
          collected: false,
        ),
        _AtlasItemData(
          cloudType: CloudType.starryNight,
          icon: Icons.auto_awesome_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
        _AtlasItemData(
          cloudType: CloudType.rainbow,
          icon: Icons.water_drop_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
        _AtlasItemData(
          cloudType: CloudType.lightning,
          icon: Icons.thunderstorm_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
        _AtlasItemData(
          cloudType: CloudType.moonHalo,
          icon: Icons.brightness_2_rounded,
          color: HomeScreen._locked,
          collected: false,
        ),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<app_data.AppState>(
      valueListenable: _appState,
      builder: (context, appState, _) {
        final sections = _buildAtlasSections(appState);
        final selectedSection = sections[_selectedIndex];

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
                  for (var i = 0; i < sections.length; i++) ...[
                    _AtlasChip(
                      label: sections[i].chipLabel,
                      selected: i == _selectedIndex,
                      onTap: () {
                        setState(() => _selectedIndex = i);
                      },
                    ),
                    if (i != sections.length - 1) const SizedBox(width: 8),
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
      },
    );
  }
}

List<_AtlasSectionData> _buildAtlasSections(app_data.AppState state) {
  final capturedTypes = _capturedCloudTypes(state);
  return [
    for (final section in _CollectionProgressState.sections)
      _sectionWithCapturedItems(section, capturedTypes),
  ];
}

Set<CloudType> _capturedCloudTypes(app_data.AppState state) {
  final types = <CloudType>{};
  for (final capture in _visibleDomainCaptures(state)) {
    types.add(_legacyCloudType(capture.cloudType));
  }
  return types;
}

_AtlasSectionData _sectionWithCapturedItems(
  _AtlasSectionData section,
  Set<CloudType> capturedTypes,
) {
  final items = [
    for (final item in section.items)
      if (item.collected || capturedTypes.contains(item.cloudType))
        _AtlasItemData(
          cloudType: item.cloudType,
          icon: item.icon,
          color: item.collected ? item.color : _atlasColorFor(item.cloudType),
          drawingType: item.drawingType,
          collected: true,
        )
      else
        item,
  ];

  return _AtlasSectionData(
    chipLabel: section.chipLabel,
    title: section.title,
    count: '${items.where((item) => item.collected).length} / ${items.length}',
    items: items,
  );
}

Color _atlasColorFor(CloudType type) {
  final category = cloudDexInfoByType[type]?.category;
  return switch (category) {
    CloudDexCategory.basic => HomeScreen._blue,
    CloudDexCategory.rare => HomeScreen._rose,
    CloudDexCategory.special => HomeScreen._amber,
    CloudDexCategory.phenomena => HomeScreen._mint,
    null => HomeScreen._blue,
  };
}

int _atlasGoalCount(List<_AtlasSectionData> sections) {
  return sections.fold(0, (sum, section) => sum + _countGoal(section.count));
}

int _countGoal(String countText) {
  final parts = countText.split('/');
  if (parts.length != 2) {
    return 0;
  }
  return int.tryParse(parts.last.trim()) ?? 0;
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

enum CloudType {
  cumulus,
  stratus,
  cirrus,
  cirrocumulus,
  altocumulus,
  nimbostratus,
  cumulonimbus,
  stratocumulus,
  kelvinHelmholtz,
  shell,
  pouch,
  nightGlow,
  longBand,
  cat,
  puppy,
  rabbit,
  heart,
  dino,
  bear,
  sunset,
  sunrise,
  moonCloud,
  starryNight,
  rainbow,
  snow,
  lightning,
  fog,
  moonHalo,
}

enum CloudDexCategory {
  basic,
  rare,
  special,
  phenomena,
}

class CloudDexInfo {
  const CloudDexInfo({
    required this.koreanName,
    required this.category,
    required this.imagePath,
    required this.label,
  });

  final String koreanName;
  final CloudDexCategory category;
  final String imagePath;
  final String label;
}

final Map<CloudType, CloudDexInfo> cloudDexInfoByType = {
  for (final entry in app_data.cloudDexCatalog)
    CloudType.values.byName(entry.type.name): CloudDexInfo(
      koreanName: entry.koreanName,
      category: CloudDexCategory.values.byName(entry.category.name),
      imagePath: entry.imagePath,
      label: entry.label,
    ),
};

enum _DexDrawingType {
  cumulus,
  cirrus,
  cirrocumulus,
  altocumulus,
  stratocumulus,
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
    required this.cloudType,
    required this.icon,
    required this.color,
    required this.collected,
    this.drawingType = _DexDrawingType.cumulus,
  });

  final CloudType cloudType;
  final IconData icon;
  final Color color;
  final bool collected;
  final _DexDrawingType drawingType;

  CloudDexInfo get info => cloudDexInfoByType[cloudType]!;

  String get name => collected ? info.koreanName : '미수집';

  String get subtitle => collected ? info.label : '미발견';

  String get imagePath => info.imagePath;

  CloudDexCategory get category => info.category;
}

class _AtlasItemTile extends StatelessWidget {
  const _AtlasItemTile({required this.data});

  final _AtlasItemData data;

  @override
  Widget build(BuildContext context) {
    final backgroundColor = data.collected
        ? data.color.withValues(alpha: 0.13)
        : const Color(0xFFE8ECF1);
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
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: data.collected
                  ? Image.asset(
                      data.imagePath,
                      width: double.infinity,
                      height: double.infinity,
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.high,
                    )
                  : const _LockedDexImagePlaceholder(),
            ),
          ),
          if (data.collected) ...[
            const SizedBox(height: 6),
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
            icon: Icons.emoji_events_rounded,
            color: HomeScreen._amber,
          ),
          SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _BadgeTile(
                  icon: Icons.cloud_done_rounded,
                  title: '첫 분석',
                  color: HomeScreen._blue,
                  earned: true,
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: _BadgeTile(
                  icon: Icons.pets_rounded,
                  title: '특별한 모양',
                  color: HomeScreen._amber,
                  earned: false,
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: _BadgeTile(
                  icon: Icons.local_fire_department_rounded,
                  title: '7일 연속',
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
        side: BorderSide(color: CloudColors.accent.withValues(alpha: 0.28)),
        backgroundColor: CloudColors.surfaceWarm.withValues(alpha: 0.86),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        foregroundColor: CloudColors.textPrimary,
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

class SkyFeedScreen extends StatefulWidget {
  const SkyFeedScreen({super.key});

  @override
  State<SkyFeedScreen> createState() => _SkyFeedScreenState();
}

class _SkyFeedScreenState extends State<SkyFeedScreen> {
  static const _baseItems = [
    _FeedItemData(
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
      color: HomeScreen._blue,
      drawingType: _DexDrawingType.cumulus,
    ),
    _FeedItemData(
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
      color: HomeScreen._rose,
      drawingType: _DexDrawingType.cirrus,
    ),
    _FeedItemData(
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
      color: HomeScreen._mint,
      drawingType: _DexDrawingType.cirrocumulus,
    ),
  ];

  late final Map<String, bool> _likedById = {
    for (final item in _baseItems) item.id: item.likedByMe,
  };
  late final Map<String, int> _likeCounts = {
    for (final item in _baseItems) item.id: item.likeCount,
  };
  final Set<String> _pulsingLikes = <String>{};

  Future<void> _refreshFeed() async {
    await Future<void>.delayed(const Duration(milliseconds: 450));
  }

  void _toggleLike(_FeedItemData item) {
    HapticFeedback.lightImpact();
    final liked = _likedById[item.id] ?? false;
    setState(() {
      _likedById[item.id] = !liked;
      _likeCounts[item.id] =
          (_likeCounts[item.id] ?? item.likeCount) + (liked ? -1 : 1);
      _pulsingLikes.add(item.id);
    });

    Future<void>.delayed(const Duration(milliseconds: 250), () {
      if (!mounted) {
        return;
      }
      setState(() {
        _pulsingLikes.remove(item.id);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<app_data.AppState>(
      valueListenable: _appState,
      builder: (context, appState, _) {
        final items = _feedItemsForState(appState);
        return Scaffold(
          backgroundColor: CloudColors.background,
          body: Stack(
            children: [
              RefreshIndicator(
                color: CloudColors.accent,
                onRefresh: _refreshFeed,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverToBoxAdapter(
                      child: _FeedHeader(
                        totalCount: 1490 + _userPhotoCaptureCount(appState),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                          CloudLayout.screenPadding,
                          CloudLayout.pageTopGap,
                          CloudLayout.screenPadding,
                          CloudLayout.bottomNavClearance),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final item = items[index];
                            return Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                    maxWidth: CloudLayout.maxContentWidth),
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    bottom: index == items.length - 1 ? 0 : 16,
                                  ),
                                  child: _FeedPostCard(
                                    item: item,
                                    liked:
                                        _likedById[item.id] ?? item.likedByMe,
                                    likeCount:
                                        _likeCounts[item.id] ?? item.likeCount,
                                    pulsing: _pulsingLikes.contains(item.id),
                                    onLike: () => _toggleLike(item),
                                  ),
                                ),
                              ),
                            );
                          },
                          childCount: items.length,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Align(
                alignment: Alignment.bottomCenter,
                child: _MainBottomNav(activeTab: _MainTab.feed),
              ),
            ],
          ),
        );
      },
    );
  }
}

List<_FeedItemData> _feedItemsForState(app_data.AppState state) {
  final latest = _latestCaptureEntry(state);
  final latestPhoto = latest?.value.photoDataUrl;
  if (latest == null || latestPhoto == null) {
    return _SkyFeedScreenState._baseItems;
  }

  final data = latest.value;
  final typeInfo =
      data.cloudType == null ? null : cloudDexInfoByType[data.cloudType];
  final region = data.location.split(' ').first;
  return [
    _FeedItemData(
      id: 'capture-${latest.key.millisecondsSinceEpoch}',
      cloudName: data.cloudName,
      category: typeInfo == null ? '오늘의 하늘' : _categoryFeedLabel(typeInfo),
      authorName: '나',
      authorRegion: region,
      mood: _captureMoodLabel(data),
      caption: '방금 담은 하늘이에요. AI가 ${data.cloudName}으로 분석하고 도감에 기록했어요.',
      likeCount: 0,
      likedByMe: false,
      timeOfDay: 'day',
      createdAt: '방금 전',
      color: data.color,
      drawingType: data.drawingType,
      photoDataUrl: latestPhoto,
    ),
    ..._SkyFeedScreenState._baseItems,
  ];
}

String _categoryFeedLabel(CloudDexInfo info) {
  return switch (info.category) {
    CloudDexCategory.basic => '기본',
    CloudDexCategory.rare => '희귀',
    CloudDexCategory.special => '특별',
    CloudDexCategory.phenomena => '하늘 현상',
  };
}

class _FeedItemData {
  const _FeedItemData({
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
    required this.color,
    required this.drawingType,
    this.photoDataUrl,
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
  final Color color;
  final _DexDrawingType drawingType;
  final String? photoDataUrl;
}

class _FeedHeader extends StatelessWidget {
  const _FeedHeader({required this.totalCount});

  final int totalCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
          CloudLayout.screenPadding,
          CloudLayout.headerTopPadding,
          CloudLayout.screenPadding,
          CloudLayout.headerTopPadding),
      decoration: const BoxDecoration(
        gradient: CloudGradients.skyHeader,
      ),
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: CloudLayout.maxContentWidth),
            child: SizedBox(
              width: double.infinity,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'TODAY SKY FEED',
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: const Color(0xFF9A8F9B),
                                    fontSize: 10,
                                    letterSpacing: 4,
                                  ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '오늘의 하늘 피드',
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    color: CloudColors.textPrimary,
                                    fontSize: 26,
                                    height: 1,
                                    letterSpacing: 0,
                                  ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '오늘 전국에서 $totalCount명이 하늘을 담았어요',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: CloudColors.textSecondary,
                                    fontSize: 13,
                                    letterSpacing: 0,
                                  ),
                        ),
                      ],
                    ),
                  ),
                  const _FeedMapButton(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FeedBackButton extends StatelessWidget {
  const _FeedBackButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.62),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: const SizedBox(
          width: 44,
          height: 44,
          child: Icon(
            Icons.chevron_left_rounded,
            color: Color(0xFF5F5966),
            size: 30,
          ),
        ),
      ),
    );
  }
}

class _FeedMapButton extends StatelessWidget {
  const _FeedMapButton();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (context) => const SkyMapScreen(),
            ),
          );
        },
        child: SizedBox(
          width: 92,
          height: 34,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Image.asset(
                'assets/icons/skymap_active.png',
                width: 13,
                height: 13,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
              ),
              const SizedBox(width: 5),
              Text(
                '하늘 지도',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: CloudColors.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0,
                      height: 1,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SkyMapScreen extends StatelessWidget {
  const SkyMapScreen({super.key});

  static const _regions = [
    _SkyRegionRank('서울', 342, Offset(0.48, 0.24), 1.0),
    _SkyRegionRank('경기', 268, Offset(0.48, 0.42), 0.86),
    _SkyRegionRank('부산', 176, Offset(0.72, 0.71), 0.72),
    _SkyRegionRank('대전', 138, Offset(0.50, 0.59), 0.62),
    _SkyRegionRank('대구', 124, Offset(0.70, 0.49), 0.56),
    _SkyRegionRank('인천', 121, Offset(0.27, 0.35), 0.54),
    _SkyRegionRank('강원', 96, Offset(0.72, 0.21), 0.50),
    _SkyRegionRank('광주', 88, Offset(0.32, 0.68), 0.46),
    _SkyRegionRank('제주', 73, Offset(0.42, 0.86), 0.42),
    _SkyRegionRank('울산', 64, Offset(0.84, 0.60), 0.38),
  ];

  @override
  Widget build(BuildContext context) {
    final totalCount = _regions.fold<int>(0, (sum, item) => sum + item.count);
    return Scaffold(
      backgroundColor: CloudColors.background,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.fromLTRB(
                  CloudLayout.screenPadding,
                  CloudLayout.headerTopPadding,
                  CloudLayout.screenPadding,
                  CloudLayout.headerTopPadding),
              decoration:
                  const BoxDecoration(gradient: CloudGradients.skyHeader),
              child: SafeArea(
                bottom: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                        maxWidth: CloudLayout.maxContentWidth),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _FeedBackButton(
                            onTap: () => Navigator.of(context).pop(),
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '하늘 지도',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                    color: CloudColors.textPrimary,
                                    fontSize: 24,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0,
                                  ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '오늘 전국에서 $totalCount명이 하늘을 담았어요',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: CloudColors.textSecondary,
                                    fontSize: 12,
                                    letterSpacing: 0,
                                  ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: CloudLayout.maxContentWidth),
                child: const Padding(
                  padding: EdgeInsets.fromLTRB(CloudLayout.screenPadding,
                      CloudLayout.screenPadding, CloudLayout.screenPadding, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SkyRegionBubbleMap(regions: _regions),
                      SizedBox(height: 24),
                      _RegionRankingCard(regions: _regions),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SkyRegionRank {
  const _SkyRegionRank(this.name, this.count, this.position, this.scale);

  final String name;
  final int count;
  final Offset position;
  final double scale;
}

class _SkyRegionBubbleMap extends StatelessWidget {
  const _SkyRegionBubbleMap({required this.regions});

  final List<_SkyRegionRank> regions;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(CloudRadius.headerSheet),
        border: Border.all(color: Colors.white.withValues(alpha: 0.82)),
        boxShadow: CloudShadow.raised,
      ),
      child: AspectRatio(
        aspectRatio: 1.32,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const CustomPaint(painter: _SkyMapBackgroundPainter()),
            const Positioned(
              top: 18,
              left: 18,
              child: _SkyMapCaption(
                icon: Icons.cloud_queue_rounded,
                text: '오늘의 발견 밀도',
              ),
            ),
            for (final region in regions)
              Align(
                alignment: Alignment(
                  region.position.dx * 2 - 1,
                  region.position.dy * 2 - 1,
                ),
                child: _RegionBubble(region: region),
              ),
            Positioned(
              left: 16,
              bottom: 14,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.58),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '위치는 상징적으로 표현했어요',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: CloudColors.textMuted,
                        fontSize: 10,
                        letterSpacing: 0,
                      ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RegionBubble extends StatelessWidget {
  const _RegionBubble({required this.region});

  final _SkyRegionRank region;

  @override
  Widget build(BuildContext context) {
    final size = 30 + region.scale * 34;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.25, -0.35),
          colors: [
            Colors.white.withValues(alpha: 0.96),
            const Color(0xFFF9C9B5).withValues(alpha: 0.88),
            CloudColors.accent.withValues(alpha: 0.8),
          ],
          stops: const [0.0, 0.52, 1.0],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.72)),
        boxShadow: [
          BoxShadow(
            color: CloudColors.accent.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.52),
            blurRadius: 10,
            offset: const Offset(-4, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            region.name,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.white,
                  fontSize: region.scale > 0.75 ? 12 : 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0,
                ),
          ),
          if (region.scale >= 0.72) ...[
            const SizedBox(height: 1),
            Text(
              '${region.count}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.82),
                    fontSize: 8,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SkyMapCaption extends StatelessWidget {
  const _SkyMapCaption({
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: CloudColors.accent, size: 15),
          const SizedBox(width: 5),
          Text(
            text,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: CloudColors.textSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                ),
          ),
        ],
      ),
    );
  }
}

class _SkyMapBackgroundPainter extends CustomPainter {
  const _SkyMapBackgroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final skyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFFE5F4FA),
          Color(0xFFF3EEF2),
          Color(0xFFFFF6EB),
        ],
        stops: [0.0, 0.58, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, skyPaint);

    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFFE8C8).withValues(alpha: 0.86),
          const Color(0xFFFFF8EF).withValues(alpha: 0.2),
          const Color(0x00FFFFFF),
        ],
      ).createShader(
        Rect.fromCircle(
          center: Offset(size.width * 0.54, size.height * 0.38),
          radius: size.width * 0.42,
        ),
      );
    canvas.drawCircle(
      Offset(size.width * 0.54, size.height * 0.38),
      size.width * 0.42,
      glowPaint,
    );

    final cloudPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.44)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);
    canvas.drawOval(
      Rect.fromLTWH(
        size.width * 0.06,
        size.height * 0.18,
        size.width * 0.42,
        size.height * 0.18,
      ),
      cloudPaint,
    );
    canvas.drawOval(
      Rect.fromLTWH(
        size.width * 0.45,
        size.height * 0.60,
        size.width * 0.45,
        size.height * 0.16,
      ),
      cloudPaint,
    );
    canvas.drawOval(
      Rect.fromLTWH(
        size.width * 0.52,
        size.height * 0.12,
        size.width * 0.34,
        size.height * 0.14,
      ),
      cloudPaint,
    );

    final pathPaint = Paint()
      ..color = CloudColors.accent.withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final path = Path()
      ..moveTo(size.width * 0.28, size.height * 0.34)
      ..cubicTo(
        size.width * 0.42,
        size.height * 0.18,
        size.width * 0.58,
        size.height * 0.26,
        size.width * 0.70,
        size.height * 0.48,
      )
      ..cubicTo(
        size.width * 0.78,
        size.height * 0.66,
        size.width * 0.58,
        size.height * 0.76,
        size.width * 0.40,
        size.height * 0.86,
      );
    canvas.drawPath(path, pathPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _RegionRankingCard extends StatelessWidget {
  const _RegionRankingCard({required this.regions});

  final List<_SkyRegionRank> regions;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.74),
        borderRadius: BorderRadius.circular(CloudRadius.card),
        border: Border.all(color: Colors.white.withValues(alpha: 0.88)),
        boxShadow: CloudShadow.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: CloudColors.accent.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.leaderboard_rounded,
                  color: CloudColors.accent,
                  size: 17,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '지역별 랭킹',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: CloudColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                ),
              ),
              Text(
                '오늘 기준',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: CloudColors.textMuted,
                      fontSize: 11,
                      letterSpacing: 0,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < regions.length; i++) ...[
            _RegionRankRow(
              rank: i + 1,
              region: regions[i],
              maxCount: regions.first.count,
            ),
            if (i != regions.length - 1) const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }
}

class _RegionRankRow extends StatelessWidget {
  const _RegionRankRow({
    required this.rank,
    required this.region,
    required this.maxCount,
  });

  final int rank;
  final _SkyRegionRank region;
  final int maxCount;

  @override
  Widget build(BuildContext context) {
    final progress = region.count / maxCount;
    return Row(
      children: [
        SizedBox(
          width: 28,
          child: Text(
            '$rank',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: CloudColors.accent,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                ),
          ),
        ),
        SizedBox(
          width: 44,
          child: Text(
            region.name,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: CloudColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0,
                ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 8,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: CloudColors.lockSurface.withValues(alpha: 0.72),
                  ),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: progress.clamp(0.0, 1.0),
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [CloudColors.accent, CloudColors.accentSoft],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 44,
          child: Text(
            '${region.count}명',
            textAlign: TextAlign.right,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: CloudColors.textSecondary,
                  fontSize: 12,
                  letterSpacing: 0,
                ),
          ),
        ),
      ],
    );
  }
}

class _FeedPostCard extends StatelessWidget {
  const _FeedPostCard({
    required this.item,
    required this.liked,
    required this.likeCount,
    required this.pulsing,
    required this.onLike,
  });

  final _FeedItemData item;
  final bool liked;
  final int likeCount;
  final bool pulsing;
  final VoidCallback onLike;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: CloudColors.surfaceWarm,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.86)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x105A465A),
            blurRadius: 22,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(20),
            ),
            child: AspectRatio(
              aspectRatio: 1.28,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (item.photoDataUrl == null)
                    CustomPaint(
                      painter: _FeedCloudPainter(
                        accentColor: item.color,
                        drawingType: item.drawingType,
                      ),
                    )
                  else
                    Image.network(
                      item.photoDataUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => CustomPaint(
                        painter: _FeedCloudPainter(
                          accentColor: item.color,
                          drawingType: item.drawingType,
                        ),
                      ),
                    ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          CloudColors.textPrimary.withValues(alpha: 0.08),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 14,
                    bottom: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.82),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        item.cloudName,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: CloudColors.textPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0,
                            ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        '${item.authorRegion} · ${item.createdAt}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: CloudColors.textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0,
                            ),
                      ),
                    ),
                    _FeedLikeButton(
                      liked: liked,
                      likeCount: likeCount,
                      pulsing: pulsing,
                      onTap: onLike,
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                Text(
                  item.caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: CloudColors.textPrimary,
                        fontSize: 14,
                        height: 1.55,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0,
                      ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _FeedChip(label: item.category, color: item.color),
                    _FeedChip(label: item.mood, color: CloudColors.accent),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedLikeButton extends StatelessWidget {
  const _FeedLikeButton({
    required this.liked,
    required this.likeCount,
    required this.pulsing,
    required this.onTap,
  });

  final bool liked;
  final int likeCount;
  final bool pulsing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = liked ? CloudColors.accent : const Color(0xFFD1C5CF);
    return Material(
      color: color.withValues(alpha: liked ? 0.15 : 0.2),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: pulsing ? 1.25 : 1,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutBack,
                child: Icon(Icons.favorite_rounded, size: 14, color: color),
              ),
              const SizedBox(width: 4),
              Text(
                '$likeCount',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: CloudColors.textPrimary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeedChip extends StatelessWidget {
  const _FeedChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0,
            ),
      ),
    );
  }
}

class _FeedCloudPainter extends CustomPainter {
  const _FeedCloudPainter({
    required this.accentColor,
    required this.drawingType,
  });

  final Color accentColor;
  final _DexDrawingType drawingType;

  @override
  void paint(Canvas canvas, Size size) {
    final skyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFCE8DC), Color(0xFFF0E5F0), Color(0xFFDCEBF6)],
        stops: [0, 0.58, 1],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, skyPaint);

    final sunPaint = Paint()
      ..color = const Color(0xFFFFE7A8).withValues(alpha: 0.78);
    canvas.drawCircle(
      Offset(size.width * 0.78, size.height * 0.2),
      28,
      sunPaint,
    );

    _DexCloudPainter(type: drawingType, color: accentColor).paint(canvas, size);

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
    return oldDelegate.accentColor != accentColor ||
        oldDelegate.drawingType != drawingType;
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
    final assetPath = _badgeAssetFor(icon, earned);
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
          if (assetPath != null)
            _BadgeAssetIcon(
              assetPath: assetPath,
              earned: earned,
              size: 48,
            )
          else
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
