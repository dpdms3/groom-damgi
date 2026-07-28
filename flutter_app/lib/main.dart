import 'dart:async';
import 'dart:convert';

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
  final authResult = await _supabaseAppService.initializeAuth();
  _authSession.value = _AuthSessionSnapshot.fromResult(
    authResult,
    service: _supabaseAppService,
  );
  _startAuthStateListener();
  _appState.value = await _loadAppStateForAuthSession();
  runApp(const GroomDamgiApp());
}

const _appStorage = LocalAppStorage();
const _supabaseAppService = SupabaseAppService();
const bool _demoModeEnabled = false;
const double _feedImageAspectRatio = 4 / 5;
const String _defaultFeedCaption = '마음에 남은 하늘을 피드에 남겼어요.';
const String _passwordResetRedirectUrl = 'kr.groomdamgi.app://reset-password/';

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>();

CloudAnalysisService get _cloudAnalysisService {
  final client = _supabaseAppService.client;
  if (client == null) {
    return const MockCloudAnalysisService();
  }
  return SupabaseCloudAnalysisService(client: client);
}

double _normalizedCropValue(double value) => value.clamp(-1.0, 1.0).toDouble();

Alignment _feedCropAlignment(double cropX, double cropY) {
  return Alignment(_normalizedCropValue(cropX), _normalizedCropValue(cropY));
}

String? get _currentUserId => _authSession.value.userId;

bool get _isSignedIn => _authSession.value.isSignedIn;

String _currentDisplayName({String fallback = '하늘'}) {
  final displayName = _authSession.value.displayName?.trim();
  return displayName == null || displayName.isEmpty ? fallback : displayName;
}

app_data.SupabaseFeedRepository? _remoteFeedRepository() {
  final client = _supabaseAppService.client;
  if (client == null) {
    return null;
  }
  return app_data.SupabaseFeedRepository(client: client);
}

app_data.SupabaseUserStateRepository? _remoteUserStateRepository() {
  final client = _supabaseAppService.client;
  if (client == null) {
    return null;
  }
  return app_data.SupabaseUserStateRepository(client: client);
}

app_data.SupabaseFriendRepository? _remoteFriendRepository() {
  final client = _supabaseAppService.client;
  if (client == null) {
    return null;
  }
  return app_data.SupabaseFriendRepository(client: client);
}

app_data.SupabaseChatRepository? _remoteChatRepository() {
  final client = _supabaseAppService.client;
  if (client == null) {
    return null;
  }
  return app_data.SupabaseChatRepository(client: client);
}

final ValueNotifier<app_data.AppState> _appState =
    ValueNotifier<app_data.AppState>(
  app_data.AppState.empty(),
);
final ValueNotifier<_AuthSessionSnapshot> _authSession =
    ValueNotifier<_AuthSessionSnapshot>(
  const _AuthSessionSnapshot(
    status: SupabaseConnectionStatus.disabled,
  ),
);
final ValueNotifier<int> _feedRefreshSignal = ValueNotifier<int>(0);
StreamSubscription<SupabaseAuthSessionChange>? _authStateSubscription;
bool _passwordResetFlowActive = false;
bool _passwordResetScreenQueued = false;
bool _passwordResetEmailRequested = false;

class _AuthSessionSnapshot {
  const _AuthSessionSnapshot({
    required this.status,
    this.userId,
    this.email,
    this.displayName,
    this.message,
  });

  factory _AuthSessionSnapshot.fromResult(
    SupabaseConnectionResult result, {
    required SupabaseAppService service,
  }) {
    return _AuthSessionSnapshot(
      status: result.status,
      userId: service.currentUserId,
      email: service.currentUserEmail,
      displayName: service.currentUserDisplayName,
      message: result.message,
    );
  }

  final SupabaseConnectionStatus status;
  final String? userId;
  final String? email;
  final String? displayName;
  final String? message;

  bool get isConfigured => status != SupabaseConnectionStatus.disabled;

  bool get isSignedIn => userId != null && userId!.isNotEmpty;

  bool get needsDisplayName => isSignedIn && displayName == null;
}

void _syncAuthSession([SupabaseConnectionResult? result]) {
  _authSession.value = _AuthSessionSnapshot.fromResult(
    result ??
        SupabaseConnectionResult(
          status: _supabaseAppService.isConfigured
              ? SupabaseConnectionStatus.ready
              : SupabaseConnectionStatus.disabled,
        ),
    service: _supabaseAppService,
  );
  _feedRefreshSignal.value += 1;
}

void _startAuthStateListener() {
  final changes = _supabaseAppService.authStateChanges;
  if (changes == null) {
    return;
  }
  unawaited(_authStateSubscription?.cancel());
  _authStateSubscription = changes.listen((change) {
    _syncAuthSession();
    final shouldOpenPasswordReset =
        change.event == SupabaseAuthSessionEvent.passwordRecovery ||
            (change.event == SupabaseAuthSessionEvent.signedIn &&
                _passwordResetEmailRequested);
    if (shouldOpenPasswordReset) {
      _queuePasswordResetScreen();
    }
  });
}

void _queuePasswordResetScreen() {
  _passwordResetFlowActive = true;
  _passwordResetEmailRequested = false;
  if (_passwordResetScreenQueued) {
    return;
  }
  _passwordResetScreenQueued = true;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    _passwordResetScreenQueued = false;
    _openPasswordResetScreenFromRoot();
  });
}

void _openPasswordResetScreenFromRoot() {
  final navigator = _rootNavigatorKey.currentState;
  if (navigator == null) {
    _queuePasswordResetScreen();
    return;
  }
  navigator.pushAndRemoveUntil(
    _softPageRoute(const PasswordResetScreen()),
    (_) => false,
  );
}

Future<app_data.AppState> _loadAppStateForAuthSession() async {
  final userId = _currentUserId;
  if (userId == null) {
    return app_data.AppState.empty();
  }

  final repository = _remoteUserStateRepository();
  if (repository != null) {
    try {
      final remoteState = await repository.fetchMyState(userId: userId);
      if (remoteState != null) {
        await _appStorage.save(remoteState, userId: userId);
        return remoteState;
      }
      await _appStorage.clear(userId: userId);
      return app_data.AppState.empty();
    } catch (error, stackTrace) {
      debugPrint('Supabase user app state fetch failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  final cachedState = await _appStorage.load(userId: userId);
  if (cachedState != null) {
    await _persistCurrentUserAppState(cachedState);
    return cachedState;
  }

  final legacyState = await _appStorage.load();
  if (legacyState != null && _hasStoredAppStateData(legacyState)) {
    await _appStorage.save(legacyState, userId: userId);
    await _appStorage.clear();
    await _persistCurrentUserAppState(legacyState);
    return legacyState;
  }

  return app_data.AppState.empty();
}

Future<void> _reloadAppStateForAuthSession() async {
  _appState.value = await _loadAppStateForAuthSession();
}

Future<void> _persistCurrentUserAppState(app_data.AppState state) async {
  final userId = _currentUserId;
  if (userId == null) {
    return;
  }

  await _appStorage.save(state, userId: userId);
  final repository = _remoteUserStateRepository();
  if (repository == null) {
    return;
  }

  try {
    await repository.upsertMyState(
      userId: userId,
      state: state,
    );
  } catch (error, stackTrace) {
    debugPrint('Supabase user app state save failed: $error');
    debugPrintStack(stackTrace: stackTrace);
  }
}

bool _hasStoredAppStateData(app_data.AppState state) {
  return state.captures.isNotEmpty ||
      state.badgeProgress.isNotEmpty ||
      state.sharedFeedPosts.isNotEmpty;
}

DateTime _dateOnly(int year, int month, int day) => DateTime(year, month, day);

DateTime _dateOnlyFrom(DateTime date) =>
    DateTime(date.year, date.month, date.day);

DateTime _todayDate() => _dateOnlyFrom(DateTime.now());

DateTime _todayFeedDate() {
  final koreaNow = DateTime.now().toUtc().add(const Duration(hours: 9));
  return DateTime(koreaNow.year, koreaNow.month, koreaNow.day);
}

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

Map<DateTime, List<_CalendarSkyData>> _visibleCaptures(
  app_data.AppState state,
) {
  final captures = <DateTime, List<_CalendarSkyData>>{};
  final visibleCaptures = _visibleDomainCaptures(state).toList()
    ..sort((a, b) => b.capturedAt.compareTo(a.capturedAt));

  for (final capture in visibleCaptures) {
    final cloudType = _legacyCloudType(capture.cloudType);
    final date = _dateOnlyFrom(capture.capturedAt);
    captures.putIfAbsent(date, () => <_CalendarSkyData>[]).add(_CalendarSkyData(
          _legacySeedCaptureName(capture, cloudType),
          capture.locationLabel,
          capture.score.total,
          _legacyColorForCloudType(cloudType),
          _legacyDrawingForCloudType(cloudType),
          capturedAt: capture.capturedAt,
          cloudType: cloudType,
          photoDataUrl: capture.photoDataUrl,
          scoreDetail: capture.score,
          confidence: capture.confidence,
          description: capture.description,
          similarShape: capture.similarShape,
        ));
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

enum _CaptureSaveStatus {
  saved,
  authRequired,
  captureFailed,
  analysisFailed,
  invalidSkyPhoto,
}

class _CaptureSaveResult {
  const _CaptureSaveResult._(
    this.status, {
    this.capture,
    this.newBadgeIds = const <String>[],
  });

  const _CaptureSaveResult.saved({
    required app_data.SkyCapture capture,
    required List<String> newBadgeIds,
  }) : this._(
          _CaptureSaveStatus.saved,
          capture: capture,
          newBadgeIds: newBadgeIds,
        );

  static const authRequired =
      _CaptureSaveResult._(_CaptureSaveStatus.authRequired);
  static const captureFailed =
      _CaptureSaveResult._(_CaptureSaveStatus.captureFailed);
  static const analysisFailed =
      _CaptureSaveResult._(_CaptureSaveStatus.analysisFailed);
  static const invalidSkyPhoto =
      _CaptureSaveResult._(_CaptureSaveStatus.invalidSkyPhoto);

  final _CaptureSaveStatus status;
  final app_data.SkyCapture? capture;
  final List<String> newBadgeIds;
}

Future<_CaptureSaveResult> _recordSkyCapture() async {
  if (!_isSignedIn) {
    return _CaptureSaveResult.authRequired;
  }

  final String? photoDataUrl;
  try {
    photoDataUrl = await captureCameraFrame();
  } catch (_) {
    return _CaptureSaveResult.captureFailed;
  }

  if (!_hasCapturedPhotoData(photoDataUrl)) {
    return _CaptureSaveResult.captureFailed;
  }

  final now = DateTime.now();
  final app_data.AiAnalysisResult analysis;
  try {
    analysis = await _cloudAnalysisService.analyze(
      photoDataUrl: photoDataUrl,
      capturedAt: now,
    );
  } catch (error, stackTrace) {
    debugPrint('Cloud analysis failed: $error');
    debugPrintStack(stackTrace: stackTrace);
    return _CaptureSaveResult.analysisFailed;
  }
  if (!analysis.isSkyPhoto || analysis.cloudType == null) {
    return _CaptureSaveResult.invalidSkyPhoto;
  }

  final current = _appState.value;
  final locationLabel = await resolveCurrentLocationLabel();
  final capture = app_data.SkyCapture.fromAnalysis(
    id: 'capture-${now.microsecondsSinceEpoch}',
    capturedAt: now,
    locationLabel: locationLabel,
    analysis: analysis,
    photoDataUrl: photoDataUrl,
  );
  final nextState = app_data.recordSkyCapture(
    currentState: current,
    capture: capture,
  );
  final newBadgeIds = _newlyEarnedBadgeIds(current, nextState);
  _appState.value = nextState;
  await _persistCurrentUserAppState(nextState);
  return _CaptureSaveResult.saved(
    capture: capture,
    newBadgeIds: newBadgeIds,
  );
}

List<String> _newlyEarnedBadgeIds(
  app_data.AppState previous,
  app_data.AppState next,
) {
  return [
    for (final entry in next.badgeProgress.entries)
      if (entry.value.earned &&
          previous.badgeProgress[entry.key]?.earned != true)
        entry.key,
  ];
}

Future<void> _clearUnseenAchievements([Iterable<String>? badgeIds]) async {
  final current = _appState.value;
  final nextState = app_data.clearUnseenBadges(
    currentState: current,
    badgeIds: badgeIds,
  );
  if (nextState.unseenBadgeIds.length == current.unseenBadgeIds.length) {
    return;
  }
  _appState.value = nextState;
  if (nextState.unseenBadgeIds.isEmpty) {
    _clearAchievementNotice();
  }
  await _persistCurrentUserAppState(nextState);
}

Future<void> _markAchievementsViewed([Iterable<String>? badgeIds]) async {
  _clearAchievementNotice();
  await _clearUnseenAchievements(badgeIds);
}

Future<void> _clearUnseenCloudTypes([Iterable<CloudType>? cloudTypes]) async {
  final current = _appState.value;
  final nextState = app_data.clearUnseenCloudTypes(
    currentState: current,
    cloudTypeNames: cloudTypes?.map((type) => type.name),
  );
  if (nextState.unseenCloudTypeNames.length ==
      current.unseenCloudTypeNames.length) {
    return;
  }
  _appState.value = nextState;
  await _persistCurrentUserAppState(nextState);
}

Future<void> _applyFeedAchievementProgress({
  required Iterable<app_data.FeedAchievementPost> posts,
  bool firstLike = false,
}) async {
  final userId = _currentUserId;
  if (userId == null) {
    return;
  }

  final earnedAt = DateTime.now();
  var nextState = _appState.value;
  if (firstLike) {
    nextState = app_data.awardFirstFeedLikeBadge(
      currentState: nextState,
      earnedAt: earnedAt,
    );
  }
  nextState = app_data.evaluateFeedStandingBadges(
    currentState: nextState,
    posts: posts,
    currentUserId: userId,
    feedDate: _todayFeedDate(),
    earnedAt: earnedAt,
  );

  await _commitBadgeState(nextState);
}

Future<void> _applyFriendAchievementProgress(int friendCount) async {
  final nextState = app_data.evaluateFriendBadges(
    currentState: _appState.value,
    friendCount: friendCount,
    earnedAt: DateTime.now(),
  );
  await _commitBadgeState(nextState);
}

Future<void> _commitBadgeState(app_data.AppState nextState) async {
  final current = _appState.value;
  final newBadgeIds = _newlyEarnedBadgeIds(current, nextState);
  if (newBadgeIds.isEmpty) {
    return;
  }

  _appState.value = nextState;
  _queueAchievementNotice(newBadgeIds);
  await _persistCurrentUserAppState(nextState);
}

bool _hasCapturedPhotoData(String? photoDataUrl) {
  final value = photoDataUrl?.trim();
  if (value == null || value.isEmpty) {
    return false;
  }
  if (!value.startsWith('data:image/')) {
    return false;
  }

  final commaIndex = value.indexOf(',');
  return commaIndex > 0 && value.substring(commaIndex + 1).trim().length > 64;
}

MapEntry<DateTime, _CalendarSkyData>? _latestCaptureEntry(
  app_data.AppState state,
) {
  final captures = _visibleCaptures(state);
  if (captures.isEmpty) {
    return null;
  }

  final entries = [
    for (final entry in captures.entries)
      if (entry.value.isNotEmpty)
        MapEntry(entry.key, _representativeCalendarSkyData(entry.value)),
  ]..sort((a, b) {
      final aHasPhoto = a.value.photoDataUrl != null;
      final bHasPhoto = b.value.photoDataUrl != null;
      if (aHasPhoto != bHasPhoto) {
        return aHasPhoto ? -1 : 1;
      }
      return b.value.capturedAt.compareTo(a.value.capturedAt);
    });
  return entries.isEmpty ? null : entries.first;
}

_CalendarSkyData _representativeCalendarSkyData(
  List<_CalendarSkyData> captures,
) {
  return captures.reduce(
    (a, b) => a.capturedAt.isAfter(b.capturedAt) ? a : b,
  );
}

List<_CalendarSkyData> _sortedCalendarSkyData(
  List<_CalendarSkyData> captures,
) {
  return [...captures]..sort((a, b) {
      final aHasPhoto = a.photoDataUrl != null;
      final bHasPhoto = b.photoDataUrl != null;
      if (aHasPhoto != bHasPhoto) {
        return aHasPhoto ? -1 : 1;
      }
      return b.capturedAt.compareTo(a.capturedAt);
    });
}

app_data.SkyCapture? _latestVisiblePhotoCapture(app_data.AppState state) {
  final captures = _visibleDomainCaptures(state)
      .where((capture) => capture.photoDataUrl != null)
      .toList()
    ..sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
  return captures.isEmpty ? null : captures.first;
}

List<app_data.SkyCapture> _shareablePhotoCaptures(app_data.AppState state) {
  final captures = _visibleDomainCaptures(state)
      .where((capture) => capture.photoDataUrl != null)
      .toList()
    ..sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
  return captures;
}

List<app_data.SkyCapture> _todayShareablePhotoCaptures(
  app_data.AppState state,
) {
  final today = _todayFeedDate();
  final captures = state.captures
      .where(
        (capture) =>
            capture.photoDataUrl != null &&
            _dateOnlyFrom(capture.capturedAt) == today,
      )
      .toList()
    ..sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
  return captures;
}

app_data.SkyCapture? _latestTodayShareablePhotoCapture(
  app_data.AppState state,
) {
  final captures = _todayShareablePhotoCaptures(state);
  return captures.isEmpty ? null : captures.first;
}

List<app_data.FeedPost> _visibleSharedFeedPosts(app_data.AppState state) {
  final today = _todayFeedDate();
  final posts = [...state.sharedFeedPosts]
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  final ownerIds = <String>{};
  return [
    for (final post in posts)
      if (_dateOnlyFrom(post.feedDate) == today && ownerIds.add(post.ownerId))
        post,
  ];
}

app_data.FeedPost? _localFeedPost(app_data.AppState state) {
  for (final post in _visibleSharedFeedPosts(state)) {
    if (post.ownerId == _currentUserId) {
      return post;
    }
  }
  return null;
}

_FeedItemData? _currentUserFeedItem(List<_FeedItemData> items) {
  for (final item in items) {
    if (item.ownerId == _currentUserId) {
      return item;
    }
  }
  return null;
}

app_data.SkyCapture? _captureForFeedItem(
  app_data.AppState state,
  _FeedItemData item,
) {
  final sourceCaptureId = item.sourceCaptureId;
  if (sourceCaptureId == null || sourceCaptureId.isEmpty) {
    return null;
  }
  for (final capture in _shareablePhotoCaptures(state)) {
    if (capture.id == sourceCaptureId) {
      return capture;
    }
  }
  return null;
}

app_data.SkyCapture? _captureById(
  app_data.AppState state,
  String captureId,
) {
  for (final capture in _visibleDomainCaptures(state)) {
    if (capture.id == captureId) {
      return capture;
    }
  }
  return null;
}

Future<bool> _shareCaptureToFeed(
  BuildContext context,
  app_data.SkyCapture capture,
  String caption,
  double cropX,
  double cropY,
) async {
  final userId = _currentUserId;
  if (userId == null) {
    _openAuthScreen(context);
    return false;
  }

  final imagePayload = _feedImageUploadPayload(capture.photoDataUrl);
  if (imagePayload == null) {
    _showFeedShareFailedNotice(context, message: '공유할 사진을 다시 확인해 주세요.');
    return false;
  }

  final trimmedCaption = caption.trim();
  final nextCaption =
      trimmedCaption.isEmpty ? _defaultFeedCaption : trimmedCaption;
  final authorName = _currentDisplayName();
  final currentState = _appState.value;
  final repository = _remoteFeedRepository();
  final feedDate = _todayFeedDate();

  try {
    final wasEditing = repository == null
        ? _localFeedPost(currentState) != null
        : await _syncCaptureToRemoteFeed(
            capture: capture,
            imagePayload: imagePayload,
            userId: userId,
            feedDate: feedDate,
            authorName: authorName,
            caption: nextCaption,
            cropX: cropX,
            cropY: cropY,
            wasEditing: _localFeedPost(currentState) != null,
          );
    final nextState = app_data.shareCaptureToFeed(
      currentState: currentState,
      capture: capture,
      sharedAt: DateTime.now(),
      ownerId: userId,
      feedDate: feedDate,
      authorName: authorName,
      caption: nextCaption,
      cropX: cropX,
      cropY: cropY,
    );
    final newBadgeIds = _newlyEarnedBadgeIds(currentState, nextState);
    _appState.value = nextState;
    _queueAchievementNotice(newBadgeIds);
    await _persistCurrentUserAppState(nextState);

    if (!context.mounted) {
      return true;
    }
    _feedRefreshSignal.value += 1;
    _showFeedSharedNotice(context, editing: wasEditing);
    return true;
  } catch (error, stackTrace) {
    debugPrint('Feed share failed: $error');
    debugPrintStack(stackTrace: stackTrace);
    if (!context.mounted) {
      return false;
    }
    _showFeedShareFailedNotice(context);
    return false;
  }
}

Future<bool> _updateFeedPostTextOnly(
  BuildContext context,
  _FeedItemData item,
  String caption,
) async {
  final userId = _currentUserId;
  if (userId == null) {
    _openAuthScreen(context);
    return false;
  }

  if (item.ownerId != userId) {
    _showFeedShareFailedNotice(context);
    return false;
  }

  final trimmedCaption = caption.trim();
  final nextCaption =
      trimmedCaption.isEmpty ? _defaultFeedCaption : trimmedCaption;
  final authorName = _currentDisplayName();
  final currentState = _appState.value;
  final feedDate = _todayFeedDate();
  final hasLocalPost = _localFeedPost(currentState) != null;
  final repository = _remoteFeedRepository();

  try {
    if (repository == null) {
      if (!hasLocalPost) {
        _showFeedShareFailedNotice(context);
        return false;
      }
    } else {
      final updatedPost = await repository.updateMyFeedPostText(
        userId: userId,
        feedDate: feedDate,
        caption: nextCaption,
        authorName: authorName,
      );
      if (updatedPost == null) {
        if (!context.mounted) {
          return false;
        }
        _showFeedShareFailedNotice(context);
        return false;
      }
    }

    if (hasLocalPost) {
      final nextState = app_data.updateSharedFeedPostText(
        currentState: currentState,
        ownerId: userId,
        feedDate: feedDate,
        caption: nextCaption,
        authorName: authorName,
      );
      _appState.value = nextState;
      await _persistCurrentUserAppState(nextState);
    }

    if (!context.mounted) {
      return true;
    }
    _feedRefreshSignal.value += 1;
    _showFeedSharedNotice(context, editing: true);
    return true;
  } catch (error, stackTrace) {
    debugPrint('Feed text update failed: $error');
    debugPrintStack(stackTrace: stackTrace);
    if (!context.mounted) {
      return false;
    }
    _showFeedShareFailedNotice(context);
    return false;
  }
}

Future<bool> _syncCaptureToRemoteFeed({
  required app_data.SkyCapture capture,
  required _FeedImageUploadPayload imagePayload,
  required String userId,
  required DateTime feedDate,
  required String authorName,
  required String caption,
  required double cropX,
  required double cropY,
  required bool wasEditing,
}) async {
  final repository = _remoteFeedRepository();
  if (repository == null) {
    return wasEditing;
  }

  final remoteWasEditing = await repository.fetchMyFeedPost(
        userId: userId,
        feedDate: feedDate,
      ) !=
      null;
  final imagePath = await repository.uploadFeedImage(
    userId: userId,
    fileName: 'feed_${capture.id}.${imagePayload.extension}',
    bytes: imagePayload.bytes,
    contentType: imagePayload.contentType,
  );
  await repository.upsertMyFeedPost(
    userId: userId,
    feedDate: feedDate,
    imagePath: imagePath,
    caption: caption,
    authorName: authorName,
    cloudType: _snakeCase(capture.cloudType.name),
    cloudName: capture.cloudName,
    locationLabel: capture.locationLabel,
    scoreTotal: capture.score.total,
    cropX: cropX,
    cropY: cropY,
  );
  return remoteWasEditing || wasEditing;
}

void _openFeedComposeSheet(
  BuildContext context, {
  app_data.SkyCapture? initialCapture,
  _FeedItemData? editingItem,
  String initialCaption = '',
  bool editing = false,
  Future<void> Function()? onShared,
}) {
  if (!_requireSignedIn(context)) {
    return;
  }

  final state = _appState.value;
  final captures = _todayShareablePhotoCaptures(state);
  if (captures.isEmpty && !editing) {
    _showNoShareableCaptureNotice(context);
    return;
  }

  final selectedInitial = editing
      ? null
      : initialCapture != null &&
              captures.any((capture) => capture.id == initialCapture.id)
          ? initialCapture
          : captures.isEmpty
              ? null
              : captures.first;

  if (selectedInitial == null && editingItem == null) {
    _showNoShareableCaptureNotice(context);
    return;
  }

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final bottomInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
      return AnimatedPadding(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: EdgeInsets.only(bottom: bottomInset),
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.86,
          minChildSize: 0.28,
          maxChildSize: 0.86,
          builder: (context, scrollController) {
            return _FeedComposeSheet(
              scrollController: scrollController,
              captures: captures,
              initialCapture: selectedInitial,
              editingItem: editingItem,
              initialCaption: initialCaption,
              editing: editing,
              onShare: (capture, caption, cropX, cropY) async {
                Navigator.of(sheetContext).pop();
                final shared = capture == null && editingItem != null
                    ? await _updateFeedPostTextOnly(
                        context, editingItem, caption)
                    : capture == null
                        ? false
                        : await _shareCaptureToFeed(
                            context,
                            capture,
                            caption,
                            cropX,
                            cropY,
                          );
                if (shared && onShared != null) {
                  await onShared();
                }
              },
            );
          },
        ),
      );
    },
  );
}

class _FeedImageUploadPayload {
  const _FeedImageUploadPayload({
    required this.bytes,
    required this.contentType,
    required this.extension,
  });

  final Uint8List bytes;
  final String contentType;
  final String extension;
}

class _SkyPhotoImage extends StatelessWidget {
  const _SkyPhotoImage({
    required this.source,
    required this.fallback,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.filterQuality = FilterQuality.medium,
  });

  final String? source;
  final Widget fallback;
  final BoxFit fit;
  final Alignment alignment;
  final FilterQuality filterQuality;

  @override
  Widget build(BuildContext context) {
    final value = source?.trim();
    if (value == null || value.isEmpty) {
      return fallback;
    }

    final bytes = _decodeDataImageBytes(value);
    if (bytes != null) {
      return Image.memory(
        bytes,
        fit: fit,
        alignment: alignment,
        filterQuality: filterQuality,
        errorBuilder: (context, error, stackTrace) => fallback,
      );
    }

    final uri = Uri.tryParse(value);
    final scheme = uri?.scheme.toLowerCase();
    if (scheme == 'http' || scheme == 'https') {
      return Image.network(
        value,
        fit: fit,
        alignment: alignment,
        filterQuality: filterQuality,
        errorBuilder: (context, error, stackTrace) => fallback,
      );
    }

    return fallback;
  }
}

Uint8List? _decodeDataImageBytes(String value) {
  final match = RegExp(
    r'^data:image/[^;]+;base64,(.*)$',
    caseSensitive: false,
    dotAll: true,
  ).firstMatch(value.trim());
  if (match == null) {
    return null;
  }

  try {
    final bytes = base64Decode(match.group(1)?.trim() ?? '');
    return bytes.isEmpty ? null : bytes;
  } catch (_) {
    return null;
  }
}

_FeedImageUploadPayload? _feedImageUploadPayload(String? photoDataUrl) {
  final value = photoDataUrl?.trim();
  if (value == null || value.isEmpty) {
    return null;
  }

  final match = RegExp(r'^data:([^;]+);base64,(.+)$').firstMatch(value);
  if (match == null) {
    return null;
  }

  try {
    final contentType = match.group(1) ?? 'image/jpeg';
    final bytes = base64Decode(match.group(2) ?? '');
    if (bytes.isEmpty) {
      return null;
    }

    return _FeedImageUploadPayload(
      bytes: bytes,
      contentType: contentType,
      extension: _imageExtensionForContentType(contentType),
    );
  } on FormatException {
    return null;
  }
}

String _imageExtensionForContentType(String contentType) {
  return switch (contentType.toLowerCase()) {
    'image/png' => 'png',
    'image/webp' => 'webp',
    _ => 'jpg',
  };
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

int _capturedRegionCount(app_data.AppState state) {
  return _visibleDomainCaptures(state)
      .map((capture) => _regionNameForLocation(capture.locationLabel))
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
      navigatorKey: _rootNavigatorKey,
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
  Timer? _autoOpenTimer;
  bool _isOpening = false;

  @override
  void initState() {
    super.initState();
    _autoOpenTimer = Timer(
      const Duration(milliseconds: 1500),
      _openOpeningScreen,
    );
  }

  @override
  void dispose() {
    _autoOpenTimer?.cancel();
    super.dispose();
  }

  void _openOpeningScreen() {
    if (_isOpening || !mounted || _passwordResetFlowActive) {
      return;
    }
    _autoOpenTimer?.cancel();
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
    _pushCamera(context, CameraEntryPoint.opening);
  }

  void _enterDex(BuildContext context) {
    Navigator.of(context).pushReplacement(
      _instantPageRoute(const _MainShellScreen(initialTab: _MainTab.dex)),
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
                    top: 8,
                    right: 16,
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
                            '오늘의 하늘을 천천히 담아보세요',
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
      color: Colors.white.withValues(alpha: 0.48),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: const SizedBox(
          width: 48,
          height: 48,
          child: Icon(
            Icons.close_rounded,
            color: Color(0xFF5F5966),
            size: 26,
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

enum CameraEntryPoint {
  opening,
  mainTab,
}

bool _isCameraRouteOpen = false;
bool _mainShellMounted = false;
int _captureDexNoticeSerial = 0;
int _achievementNoticeSerial = 0;

final ValueNotifier<_MainTab> _activeMainTab = ValueNotifier<_MainTab>(
  _MainTab.dex,
);

final ValueNotifier<_CaptureDexNotice?> _captureDexNotice =
    ValueNotifier<_CaptureDexNotice?>(null);
final ValueNotifier<_AchievementNotice?> _achievementNotice =
    ValueNotifier<_AchievementNotice?>(null);

class _CaptureDexNotice {
  const _CaptureDexNotice({
    required this.serial,
    required this.captureId,
    required this.cloudType,
  });

  final int serial;
  final String captureId;
  final CloudType cloudType;
}

class _AchievementNotice {
  const _AchievementNotice({
    required this.serial,
    required this.badgeIds,
  });

  final int serial;
  final List<String> badgeIds;
}

void _queueCaptureDexNotice(app_data.SkyCapture capture) {
  _captureDexNotice.value = _CaptureDexNotice(
    serial: ++_captureDexNoticeSerial,
    captureId: capture.id,
    cloudType: _legacyCloudType(capture.cloudType),
  );
}

void _clearCaptureDexNotice([_CaptureDexNotice? notice]) {
  if (notice != null && _captureDexNotice.value?.serial != notice.serial) {
    return;
  }
  _captureDexNotice.value = null;
}

void _queueAchievementNotice(List<String> badgeIds) {
  if (badgeIds.isEmpty) {
    return;
  }
  _achievementNotice.value = _AchievementNotice(
    serial: ++_achievementNoticeSerial,
    badgeIds: List<String>.unmodifiable(badgeIds),
  );
}

void _clearAchievementNotice([_AchievementNotice? notice]) {
  if (notice != null && _achievementNotice.value?.serial != notice.serial) {
    return;
  }
  _achievementNotice.value = null;
}

int _mainTabIndex(_MainTab tab) {
  return switch (tab) {
    _MainTab.dex => 0,
    _MainTab.feed => 1,
    _MainTab.timelapse => 2,
    _MainTab.me => 3,
  };
}

String? _authEmailValidationMessage(String email) {
  final value = email.trim().toLowerCase();
  if (value.isEmpty) {
    return '이메일을 입력해 주세요.';
  }
  if (value.contains(RegExp(r'\s')) ||
      '@'.allMatches(value).length != 1 ||
      value.startsWith('@') ||
      value.endsWith('@')) {
    return '이메일 형식을 다시 확인해 주세요.';
  }

  final parts = value.split('@');
  final local = parts.first;
  final domain = parts.last;
  if (local.isEmpty ||
      domain.isEmpty ||
      local.startsWith('.') ||
      local.endsWith('.') ||
      local.contains('..') ||
      domain.startsWith('.') ||
      domain.endsWith('.') ||
      domain.contains('..') ||
      !domain.contains('.')) {
    return '이메일 형식을 다시 확인해 주세요.';
  }

  final domainParts = domain.split('.');
  if (domainParts.any((part) => part.isEmpty) || domainParts.last.length < 2) {
    return '이메일 도메인을 다시 확인해 주세요.';
  }

  const commonDomainCorrections = <String, String>{
    'naver.co': 'naver.com',
    'naver.con': 'naver.com',
    'gmail.co': 'gmail.com',
    'gmail.con': 'gmail.com',
    'hanmail.co': 'hanmail.net',
    'daum.co': 'daum.net',
  };
  final correction = commonDomainCorrections[domain];
  if (correction != null) {
    return '$correction 주소가 맞는지 확인해 주세요.';
  }

  return null;
}

void _openMainTab(BuildContext context, _MainTab tab) {
  if (_activeMainTab.value != tab) {
    _activeMainTab.value = tab;
  }
  if (_mainShellMounted) {
    return;
  }

  Navigator.of(context).pushReplacement(_instantPageRoute(
    _MainShellScreen(initialTab: tab),
  ));
}

void _openCamera(BuildContext context) {
  if (!_requireSignedIn(context)) {
    return;
  }
  _pushCamera(context, CameraEntryPoint.mainTab);
}

void _pushCamera(BuildContext context, CameraEntryPoint entryPoint) {
  if (!_requireSignedIn(context)) {
    return;
  }
  if (_isCameraRouteOpen) {
    return;
  }

  _isCameraRouteOpen = true;
  Navigator.of(context)
      .push(
    MaterialPageRoute<void>(
      builder: (context) => CameraCaptureScreen(entryPoint: entryPoint),
    ),
  )
      .whenComplete(() {
    _isCameraRouteOpen = false;
  });
}

void _completeCameraCapture(
  BuildContext context,
  CameraEntryPoint entryPoint,
  app_data.SkyCapture capture,
  List<String> newBadgeIds,
) {
  _queueCaptureDexNotice(capture);
  _queueAchievementNotice(newBadgeIds);
  _activeMainTab.value = _MainTab.dex;

  switch (entryPoint) {
    case CameraEntryPoint.opening:
      Navigator.of(context).pushAndRemoveUntil(
        _instantPageRoute(const _MainShellScreen(initialTab: _MainTab.dex)),
        (route) => false,
      );
    case CameraEntryPoint.mainTab:
      _popCameraOrOpenMain(context);
  }
}

void _cancelCamera(
  BuildContext context,
  CameraEntryPoint entryPoint,
) {
  switch (entryPoint) {
    case CameraEntryPoint.opening:
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
        return;
      }
      Navigator.of(context).pushReplacement(
        _instantPageRoute(const OpeningSkyScreen()),
      );
    case CameraEntryPoint.mainTab:
      _popCameraOrOpenMain(context);
  }
}

void _popCameraOrOpenMain(BuildContext context) {
  if (Navigator.of(context).canPop()) {
    Navigator.of(context).pop();
    return;
  }

  Navigator.of(context).pushReplacement(
    _instantPageRoute(const _MainShellScreen(initialTab: _MainTab.dex)),
  );
}

PageRouteBuilder<void> _instantPageRoute(Widget screen) {
  return PageRouteBuilder<void>(
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (context, animation, secondaryAnimation) => screen,
  );
}

PageRouteBuilder<void> _softPageRoute(Widget screen) {
  return PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 180),
    reverseTransitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (context, animation, secondaryAnimation) => screen,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.02, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

bool _requireSignedIn(BuildContext context) {
  if (_isSignedIn) {
    return true;
  }
  _openAuthScreen(context);
  return false;
}

void _openAuthScreen(BuildContext context) {
  Navigator.of(context).push(
    _softPageRoute(const AuthScreen()),
  );
}

class _MainShellScreen extends StatefulWidget {
  const _MainShellScreen({
    this.initialTab = _MainTab.dex,
  });

  final _MainTab initialTab;

  @override
  State<_MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<_MainShellScreen> {
  @override
  void initState() {
    super.initState();
    _mainShellMounted = true;
    _activeMainTab.value = widget.initialTab;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _passwordResetFlowActive ||
          !_authSession.value.needsDisplayName) {
        return;
      }
      Navigator.of(context).push(
        _softPageRoute(const DisplayNameScreen(requiredSetup: true)),
      );
    });
  }

  @override
  void dispose() {
    _mainShellMounted = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<_MainTab>(
      valueListenable: _activeMainTab,
      builder: (context, activeTab, _) {
        return IndexedStack(
          index: _mainTabIndex(activeTab),
          children: const [
            CloudDexScreen(),
            SkyFeedScreen(),
            TimelapseScreen(),
            MySkyScreen(),
          ],
        );
      },
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    this.initialMessage,
  });

  final String? initialMessage;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _signingUp = false;
  bool _resettingPassword = false;
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _message = widget.initialMessage;
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final signingUp = _signingUp;
    final emailMessage = _authEmailValidationMessage(email);
    if (emailMessage != null || password.length < 6) {
      setState(() {
        _message = emailMessage ?? '비밀번호는 6자 이상 입력해 주세요.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
    });
    _passwordResetEmailRequested = false;

    final result = signingUp
        ? await _supabaseAppService.signUpWithPassword(
            email: email,
            password: password,
          )
        : await _supabaseAppService.signInWithPassword(
            email: email,
            password: password,
          );
    _syncAuthSession(result);
    if (_isSignedIn) {
      await _reloadAppStateForAuthSession();
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _busy = false;
    });

    if (result.status == SupabaseConnectionStatus.ready && _isSignedIn) {
      if (_authSession.value.needsDisplayName) {
        Navigator.of(context).pushReplacement(
          _softPageRoute(const DisplayNameScreen(requiredSetup: true)),
        );
      } else {
        Navigator.of(context).pop();
      }
      return;
    }

    setState(() {
      if (result.status == SupabaseConnectionStatus.disabled) {
        _message = 'Supabase 설정이 없어 로그인할 수 없어요.';
        return;
      }
      if (signingUp && result.status == SupabaseConnectionStatus.ready) {
        _signingUp = false;
        _message = '인증 메일을 보냈어요. 메일함에서 인증을 완료한 뒤 로그인해 주세요.';
        return;
      }
      if (signingUp) {
        _message = '회원가입을 완료하지 못했어요. 메일함의 인증 메일을 확인하거나 이메일과 비밀번호를 다시 확인해 주세요.';
        return;
      }
      _message =
          '로그인하지 못했어요. 이메일이나 비밀번호를 다시 확인해 주세요. 가입 직후라면 메일함에서 인증을 완료해 주세요.';
    });
  }

  Future<void> _sendPasswordResetEmail() async {
    final email = _emailController.text.trim();
    final emailMessage = _authEmailValidationMessage(email);
    if (emailMessage != null) {
      setState(() {
        _message = emailMessage;
      });
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
    });

    final result = await _supabaseAppService.sendPasswordResetEmail(
      email: email,
      redirectTo: _passwordResetRedirectUrl,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _busy = false;
      if (result.status == SupabaseConnectionStatus.ready) {
        _passwordResetEmailRequested = true;
        _message = '비밀번호 재설정 메일을 보냈어요. 메일함에서 링크를 확인해 주세요.';
        return;
      }
      _message = result.status == SupabaseConnectionStatus.disabled
          ? 'Supabase 설정이 없어 비밀번호를 재설정할 수 없어요.'
          : '비밀번호 재설정 메일을 보내지 못했어요. 이메일을 다시 확인해 주세요.';
    });
  }

  void _openPasswordResetMode() {
    setState(() {
      _signingUp = false;
      _resettingPassword = true;
      _passwordController.clear();
      _message = null;
    });
  }

  void _returnToLoginMode() {
    setState(() {
      _resettingPassword = false;
      _signingUp = false;
      _message = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = _resettingPassword
        ? '비밀번호 재설정'
        : _signingUp
            ? '회원가입'
            : '로그인';
    final description = _resettingPassword
        ? '가입한 이메일로 인증 링크를 보내드릴게요. 메일 인증을 완료하면 새 비밀번호를 설정할 수 있어요.'
        : _signingUp
            ? '가입 후 받은 확인 메일을 눌러야 로그인할 수 있어요.'
            : '로그인하면 구름을 수집하고 배지를 얻을 수 있어요.';
    return Scaffold(
      backgroundColor: CloudColors.background,
      body: Stack(
        children: [
          const Positioned.fill(child: SkyBackdrop()),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: CloudLayout.maxContentWidth,
                  ),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.92),
                      ),
                      boxShadow: CloudShadow.card,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            _FeedBackButton(
                              onTap: _resettingPassword
                                  ? _returnToLoginMode
                                  : () => Navigator.of(context).pop(),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                title,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(
                                      color: CloudColors.textPrimary,
                                      fontSize: 26,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0,
                                    ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          description,
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: CloudColors.textSecondary,
                                    fontSize: 13,
                                    height: 1.45,
                                    letterSpacing: 0,
                                  ),
                        ),
                        const SizedBox(height: 22),
                        TextField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: _resettingPassword
                              ? TextInputAction.done
                              : TextInputAction.next,
                          onSubmitted: (_) {
                            if (_resettingPassword && !_busy) {
                              _sendPasswordResetEmail();
                            }
                          },
                          decoration: const InputDecoration(
                            labelText: '이메일',
                            prefixIcon: Icon(Icons.mail_outline_rounded),
                          ),
                        ),
                        if (!_resettingPassword) ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: _passwordController,
                            obscureText: true,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) {
                              if (!_busy) {
                                _submit();
                              }
                            },
                            decoration: const InputDecoration(
                              labelText: '비밀번호',
                              prefixIcon: Icon(Icons.lock_outline_rounded),
                            ),
                          ),
                        ],
                        if (!_signingUp && !_resettingPassword) ...[
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: _busy ? null : _openPasswordResetMode,
                              child: const Text('비밀번호를 잊으셨나요?'),
                            ),
                          ),
                        ],
                        if (_message != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _message!,
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: CloudColors.textSecondary,
                                      fontSize: 12,
                                      height: 1.4,
                                      letterSpacing: 0,
                                    ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _busy
                                ? null
                                : _resettingPassword
                                    ? _sendPasswordResetEmail
                                    : _submit,
                            icon: _busy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(_resettingPassword
                                    ? Icons.mark_email_read_outlined
                                    : _signingUp
                                        ? Icons.person_add_alt_rounded
                                        : Icons.login_rounded),
                            label: Text(
                              _busy
                                  ? '처리 중'
                                  : _resettingPassword
                                      ? '인증 메일 받기'
                                      : title,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: TextButton(
                            onPressed: _busy
                                ? null
                                : () {
                                    if (_resettingPassword) {
                                      _returnToLoginMode();
                                    } else {
                                      setState(() {
                                        _signingUp = !_signingUp;
                                        _message = null;
                                      });
                                    }
                                  },
                            child: Text(
                              _resettingPassword
                                  ? '로그인으로 돌아가기'
                                  : _signingUp
                                      ? '이미 계정이 있어요'
                                      : '계정이 없으면 회원가입',
                            ),
                          ),
                        ),
                      ],
                    ),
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

class _AuthPromptCard extends StatelessWidget {
  const _AuthPromptCard({
    required this.title,
    required this.description,
  });

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(CloudRadius.card),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        boxShadow: CloudShadow.card,
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: CloudColors.accent.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.lock_open_rounded,
              color: CloudColors.accent,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: CloudColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: CloudColors.textSecondary,
                        fontSize: 12,
                        height: 1.35,
                        letterSpacing: 0,
                      ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _openAuthScreen(context),
            child: const Text('로그인'),
          ),
        ],
      ),
    );
  }
}

class DisplayNameScreen extends StatefulWidget {
  const DisplayNameScreen({
    super.key,
    required this.requiredSetup,
  });

  final bool requiredSetup;

  @override
  State<DisplayNameScreen> createState() => _DisplayNameScreenState();
}

class _DisplayNameScreenState extends State<DisplayNameScreen> {
  late final TextEditingController _nameController;
  bool _busy = false;
  bool _allowPop = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: _authSession.value.displayName ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.length < 2 || name.length > 12) {
      setState(() {
        _message = '이름은 2자 이상 12자 이하로 입력해 주세요.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
    });

    final result = await _supabaseAppService.updateDisplayName(name);
    _syncAuthSession(result);

    if (!mounted) {
      return;
    }

    if (result.status == SupabaseConnectionStatus.ready &&
        !_authSession.value.needsDisplayName) {
      setState(() {
        _allowPop = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.of(context).pop();
        }
      });
      return;
    }

    setState(() {
      _busy = false;
      _message = result.status == SupabaseConnectionStatus.disabled
          ? 'Supabase 설정이 없어 이름을 저장할 수 없어요.'
          : result.message ?? '이름을 저장하지 못했어요. 잠시 후 다시 시도해 주세요.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.requiredSetup ? '이름을 정해 주세요' : '이름 수정';
    final buttonLabel = widget.requiredSetup ? '시작하기' : '저장하기';

    return PopScope(
      canPop: !widget.requiredSetup || _allowPop,
      child: Scaffold(
        backgroundColor: CloudColors.background,
        body: Stack(
          children: [
            const Positioned.fill(child: SkyBackdrop()),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: CloudLayout.maxContentWidth,
                    ),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.88),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.92),
                        ),
                        boxShadow: CloudShadow.card,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              if (!widget.requiredSetup) ...[
                                _FeedBackButton(
                                  onTap: () => Navigator.of(context).pop(),
                                ),
                                const SizedBox(width: 12),
                              ],
                              Expanded(
                                child: Text(
                                  title,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(
                                        color: CloudColors.textPrimary,
                                        fontSize: 26,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0,
                                      ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '내 하늘과 피드에 표시될 이름이에요.',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: CloudColors.textSecondary,
                                  fontSize: 13,
                                  height: 1.45,
                                  letterSpacing: 0,
                                ),
                          ),
                          const SizedBox(height: 22),
                          TextField(
                            controller: _nameController,
                            maxLength: 12,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) {
                              if (!_busy) {
                                _save();
                              }
                            },
                            decoration: const InputDecoration(
                              labelText: '이름',
                              prefixIcon: Icon(Icons.badge_outlined),
                              counterText: '',
                            ),
                          ),
                          if (_message != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _message!,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: CloudColors.textSecondary,
                                    fontSize: 12,
                                    height: 1.4,
                                    letterSpacing: 0,
                                  ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: _busy ? null : _save,
                              icon: _busy
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.check_rounded),
                              label: Text(_busy ? '저장 중' : buttonLabel),
                            ),
                          ),
                        ],
                      ),
                    ),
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

class PasswordChangeScreen extends StatefulWidget {
  const PasswordChangeScreen({super.key});

  @override
  State<PasswordChangeScreen> createState() => _PasswordChangeScreenState();
}

class _PasswordChangeScreenState extends State<PasswordChangeScreen> {
  final TextEditingController _currentPasswordController =
      TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final currentPassword = _currentPasswordController.text;
    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (!_isSignedIn) {
      setState(() {
        _message = '로그인 후 비밀번호를 변경할 수 있어요.';
      });
      return;
    }

    if (currentPassword.isEmpty || newPassword.length < 6) {
      setState(() {
        _message = '현재 비밀번호와 6자 이상 새 비밀번호를 입력해 주세요.';
      });
      return;
    }

    if (newPassword != confirmPassword) {
      setState(() {
        _message = '새 비밀번호가 서로 같지 않아요.';
      });
      return;
    }

    if (currentPassword == newPassword) {
      setState(() {
        _message = '새 비밀번호는 현재 비밀번호와 다르게 입력해 주세요.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
    });

    final result = await _supabaseAppService.updatePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
    );

    if (!mounted) {
      return;
    }

    if (result.status == SupabaseConnectionStatus.ready) {
      _syncAuthSession(result);
      _showPasswordChangedNotice(context);
      Navigator.of(context).pop();
      return;
    }

    setState(() {
      _busy = false;
      _message = _passwordUpdateMessage(result);
    });
  }

  String _passwordUpdateMessage(SupabaseConnectionResult result) {
    if (result.status == SupabaseConnectionStatus.disabled) {
      return 'Supabase 설정이 없어 비밀번호를 변경할 수 없어요.';
    }
    final message = result.message?.toLowerCase() ?? '';
    if (message.contains('invalid login credentials')) {
      return '현재 비밀번호를 확인해 주세요.';
    }
    if (message.contains('email')) {
      return '이메일 계정에서만 비밀번호를 변경할 수 있어요.';
    }
    return '비밀번호를 변경하지 못했어요. 잠시 후 다시 시도해 주세요.';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CloudColors.background,
      body: Stack(
        children: [
          const Positioned.fill(child: SkyBackdrop()),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: CloudLayout.maxContentWidth,
                  ),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.92),
                      ),
                      boxShadow: CloudShadow.card,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            _FeedBackButton(
                              onTap: () => Navigator.of(context).pop(),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                '비밀번호 변경',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(
                                      color: CloudColors.textPrimary,
                                      fontSize: 26,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0,
                                    ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '보안을 위해 현재 비밀번호를 한 번 더 확인해요.',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: CloudColors.textSecondary,
                                    fontSize: 13,
                                    height: 1.45,
                                    letterSpacing: 0,
                                  ),
                        ),
                        const SizedBox(height: 22),
                        TextField(
                          controller: _currentPasswordController,
                          obscureText: true,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: '현재 비밀번호',
                            prefixIcon: Icon(Icons.lock_outline_rounded),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _newPasswordController,
                          obscureText: true,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: '새 비밀번호',
                            prefixIcon: Icon(Icons.lock_reset_rounded),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _confirmPasswordController,
                          obscureText: true,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) {
                            if (!_busy) {
                              _save();
                            }
                          },
                          decoration: const InputDecoration(
                            labelText: '새 비밀번호 확인',
                            prefixIcon: Icon(Icons.check_circle_outline),
                          ),
                        ),
                        if (_message != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _message!,
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: CloudColors.textSecondary,
                                      fontSize: 12,
                                      height: 1.4,
                                      letterSpacing: 0,
                                    ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _busy ? null : _save,
                            icon: _busy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.check_rounded),
                            label: Text(_busy ? '변경 중' : '변경하기'),
                          ),
                        ),
                      ],
                    ),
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

class PasswordResetScreen extends StatefulWidget {
  const PasswordResetScreen({super.key});

  @override
  State<PasswordResetScreen> createState() => _PasswordResetScreenState();
}

class _PasswordResetScreenState extends State<PasswordResetScreen> {
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (newPassword.length < 6) {
      setState(() {
        _message = '새 비밀번호는 6자 이상 입력해 주세요.';
      });
      return;
    }

    if (newPassword != confirmPassword) {
      setState(() {
        _message = '새 비밀번호가 서로 같지 않아요.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
    });

    final result = await _supabaseAppService.updateRecoveredPassword(
      newPassword: newPassword,
    );

    if (!mounted) {
      return;
    }

    if (result.status == SupabaseConnectionStatus.ready) {
      await _returnToAuthScreen(
        message: '비밀번호를 변경했어요. 새 비밀번호로 로그인해 주세요.',
      );
      return;
    }

    setState(() {
      _busy = false;
      _message = _passwordResetMessage(result);
    });
  }

  Future<void> _cancel() async {
    if (_busy) {
      return;
    }
    await _returnToAuthScreen(
      message: '비밀번호 재설정을 취소했어요. 다시 필요하면 메일을 받아 주세요.',
    );
  }

  Future<void> _returnToAuthScreen({required String message}) async {
    try {
      await _supabaseAppService.signOut();
    } catch (error, stackTrace) {
      debugPrint('Supabase sign out after password reset failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
    _passwordResetFlowActive = false;
    _syncAuthSession();
    _appState.value = app_data.AppState.empty();
    if (!mounted) {
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      _softPageRoute(AuthScreen(initialMessage: message)),
      (_) => false,
    );
  }

  String _passwordResetMessage(SupabaseConnectionResult result) {
    if (result.status == SupabaseConnectionStatus.disabled) {
      return 'Supabase 설정이 없어 비밀번호를 변경할 수 없어요.';
    }
    final message = result.message?.toLowerCase() ?? '';
    if (message.contains('session') ||
        message.contains('expired') ||
        message.contains('invalid')) {
      return '재설정 링크가 만료됐어요. 로그인 화면에서 메일을 다시 받아 주세요.';
    }
    return '비밀번호를 변경하지 못했어요. 잠시 후 다시 시도해 주세요.';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: CloudColors.background,
        body: Stack(
          children: [
            const Positioned.fill(child: SkyBackdrop()),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: CloudLayout.maxContentWidth,
                    ),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.88),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.92),
                        ),
                        boxShadow: CloudShadow.card,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              _FeedBackButton(onTap: _cancel),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  '새 비밀번호 설정',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(
                                        color: CloudColors.textPrimary,
                                        fontSize: 26,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0,
                                      ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '메일 링크 확인이 완료됐어요. 앞으로 사용할 새 비밀번호를 입력해 주세요.',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: CloudColors.textSecondary,
                                  fontSize: 13,
                                  height: 1.45,
                                  letterSpacing: 0,
                                ),
                          ),
                          const SizedBox(height: 22),
                          TextField(
                            controller: _newPasswordController,
                            obscureText: true,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: '새 비밀번호',
                              prefixIcon: Icon(Icons.lock_reset_rounded),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _confirmPasswordController,
                            obscureText: true,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) {
                              if (!_busy) {
                                _save();
                              }
                            },
                            decoration: const InputDecoration(
                              labelText: '새 비밀번호 확인',
                              prefixIcon: Icon(Icons.check_circle_outline),
                            ),
                          ),
                          if (_message != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _message!,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: CloudColors.textSecondary,
                                    fontSize: 12,
                                    height: 1.4,
                                    letterSpacing: 0,
                                  ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: _busy ? null : _save,
                              icon: _busy
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.check_rounded),
                              label: Text(_busy ? '변경 중' : '비밀번호 변경'),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: TextButton(
                              onPressed: _busy ? null : _cancel,
                              child: const Text('로그인으로 돌아가기'),
                            ),
                          ),
                        ],
                      ),
                    ),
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

class CameraCaptureScreen extends StatefulWidget {
  const CameraCaptureScreen({
    super.key,
    required this.entryPoint,
  });

  final CameraEntryPoint entryPoint;

  @override
  State<CameraCaptureScreen> createState() => _CameraCaptureScreenState();
}

class _CameraCaptureScreenState extends State<CameraCaptureScreen> {
  bool _isCapturing = false;

  Future<void> _capture() async {
    if (_isCapturing) {
      return;
    }
    setState(() => _isCapturing = true);
    final result = await _recordSkyCapture();
    if (!mounted) {
      return;
    }
    setState(() => _isCapturing = false);

    switch (result.status) {
      case _CaptureSaveStatus.saved:
        final capture = result.capture;
        if (capture == null) {
          _showCaptureFailedNotice(context);
          return;
        }
        _completeCameraCapture(
          context,
          widget.entryPoint,
          capture,
          result.newBadgeIds,
        );
      case _CaptureSaveStatus.authRequired:
        _openAuthScreen(context);
      case _CaptureSaveStatus.captureFailed:
        _showCaptureFailedNotice(context);
      case _CaptureSaveStatus.analysisFailed:
        _showCaptureFailedNotice(context);
      case _CaptureSaveStatus.invalidSkyPhoto:
        _showInvalidSkyPhotoNotice(context);
    }
  }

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
                        onTap: () => _cancelCamera(context, widget.entryPoint),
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
                        onTap: _isCapturing ? null : _capture,
                        busy: _isCapturing,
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

void _showInvalidSkyPhotoNotice(BuildContext context) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text('하늘이 잘 보이는 사진을 다시 담아주세요.'),
        duration: Duration(seconds: 2),
      ),
    );
}

void _showCaptureFailedNotice(BuildContext context) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text('사진을 담지 못했어요. 카메라 권한을 확인해 주세요.'),
        duration: Duration(seconds: 2),
      ),
    );
}

void _showFeedSharedNotice(BuildContext context, {required bool editing}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          editing ? '피드 글을 수정했어요.' : '오늘의 하늘을 피드에 공유했어요.',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
}

void _showFeedShareFailedNotice(
  BuildContext context, {
  String message = '피드에 공유하지 못했어요. 잠시 후 다시 시도해 주세요.',
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
      ),
    );
}

void _showFeedLikeFailedNotice(BuildContext context) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text('하트를 반영하지 못했어요. 잠시 후 다시 시도해 주세요.'),
        duration: Duration(seconds: 2),
      ),
    );
}

void _showFeedCommentFailedNotice(BuildContext context) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text('댓글을 반영하지 못했어요. 잠시 후 다시 시도해 주세요.'),
        duration: Duration(seconds: 2),
      ),
    );
}

void _showFeedCommentUnavailableNotice(BuildContext context) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text('댓글 기능은 피드 연결 후 사용할 수 있어요.'),
        duration: Duration(seconds: 2),
      ),
    );
}

void _showNoShareableCaptureNotice(BuildContext context) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text('공유할 수 있는 최근 하늘 사진이 없어요.'),
        duration: Duration(seconds: 2),
      ),
    );
}

void _showPasswordChangedNotice(BuildContext context) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text('비밀번호를 변경했어요.'),
        duration: Duration(seconds: 2),
      ),
    );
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
      color: Colors.black.withValues(alpha: 0.22),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: Colors.white, size: 24),
        ),
      ),
    );
  }
}

class _CameraShutterButton extends StatelessWidget {
  const _CameraShutterButton({
    required this.onTap,
    required this.busy,
  });

  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 112,
        height: 112,
        child: Center(
          child: Material(
            color: Colors.white.withValues(alpha: 0.88),
            shape: const CircleBorder(),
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
              child: busy
                  ? const SizedBox(
                      width: 30,
                      height: 30,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        color: CloudColors.accent,
                      ),
                    )
                  : Container(
                      width: 58,
                      height: 58,
                      decoration: const BoxDecoration(
                        color: CloudColors.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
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

  void _openCaptureNoticeLocation(
    _CaptureDexNotice notice,
    List<_AtlasSectionData> sections,
  ) {
    final targetIndex = sections.indexWhere(
      (section) =>
          section.items.any((item) => item.cloudType == notice.cloudType),
    );
    if (targetIndex != -1 && targetIndex != _selectedIndex) {
      setState(() => _selectedIndex = targetIndex);
    }
    _markCloudTypeViewed(notice.cloudType, notice);
  }

  void _markCloudTypeViewed(
    CloudType cloudType, [
    _CaptureDexNotice? notice,
  ]) {
    final currentNotice = notice ?? _captureDexNotice.value;
    if (currentNotice != null && currentNotice.cloudType == cloudType) {
      _clearCaptureDexNotice(currentNotice);
    }
    unawaited(_clearUnseenCloudTypes([cloudType]));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<_AuthSessionSnapshot>(
      valueListenable: _authSession,
      builder: (context, auth, _) {
        return ValueListenableBuilder<app_data.AppState>(
          valueListenable: _appState,
          builder: (context, appState, _) {
            final visibleState =
                auth.isSignedIn ? appState : app_data.AppState.empty();
            final sections = _buildAtlasSections(visibleState);
            final section = sections[_selectedIndex];
            final highlightedCloudTypes =
                _unseenCloudTypesForState(visibleState);

            return ValueListenableBuilder<_CaptureDexNotice?>(
              valueListenable: _captureDexNotice,
              builder: (context, captureNotice, _) {
                return ValueListenableBuilder<_AchievementNotice?>(
                  valueListenable: _achievementNotice,
                  builder: (context, achievementNotice, _) {
                    final hasTopNotice =
                        captureNotice != null || achievementNotice != null;

                    return Scaffold(
                      backgroundColor: CloudColors.background,
                      body: Stack(
                        children: [
                          CustomScrollView(
                            slivers: [
                              SliverToBoxAdapter(
                                child: _CloudDexHeader(
                                  totalCount:
                                      _collectedCloudCount(visibleState),
                                  totalGoal: _atlasGoalCount(sections),
                                ),
                              ),
                              if (captureNotice != null)
                                SliverToBoxAdapter(
                                  child: _CloudDexTopNoticePadding(
                                    top: CloudLayout.pageTopGap,
                                    child: _CloudDexCaptureNoticeCard(
                                      onViewMoment: () {
                                        _openCaptureNoticeLocation(
                                          captureNotice,
                                          sections,
                                        );
                                      },
                                      onSendToFriend: () {
                                        final capture = _captureById(
                                          visibleState,
                                          captureNotice.captureId,
                                        );
                                        if (capture == null ||
                                            !_hasCapturedPhotoData(
                                              capture.photoDataUrl,
                                            )) {
                                          ScaffoldMessenger.of(context)
                                            ..hideCurrentSnackBar()
                                            ..showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  '친구에게 보낼 사진을 찾지 못했어요.',
                                                ),
                                              ),
                                            );
                                          return;
                                        }
                                        Navigator.of(context).push(
                                          _softPageRoute(
                                            SkyFriendSendScreen(
                                                capture: capture),
                                          ),
                                        );
                                      },
                                      onDismiss: () {
                                        _clearCaptureDexNotice(captureNotice);
                                      },
                                    ),
                                  ),
                                ),
                              if (achievementNotice != null)
                                SliverToBoxAdapter(
                                  child: _CloudDexTopNoticePadding(
                                    top: captureNotice == null
                                        ? CloudLayout.pageTopGap
                                        : 10,
                                    child: _AchievementEarnedNoticeCard(
                                      notice: achievementNotice,
                                      onViewAchievements: () {
                                        final highlightBadgeIds =
                                            achievementNotice.badgeIds;
                                        unawaited(_markAchievementsViewed());
                                        Navigator.of(context).push(
                                          _softPageRoute(
                                            AchievementListScreen(
                                              highlightBadgeIds:
                                                  highlightBadgeIds,
                                            ),
                                          ),
                                        );
                                      },
                                      onDismiss: () {
                                        _clearAchievementNotice(
                                          achievementNotice,
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              SliverToBoxAdapter(
                                child: _CloudDexTopNoticePadding(
                                  top: hasTopNotice
                                      ? 14
                                      : CloudLayout.pageTopGap,
                                  child: _CloudDexCategoryTabs(
                                    sections: sections,
                                    selectedIndex: _selectedIndex,
                                    onSelected: (index) {
                                      setState(() => _selectedIndex = index);
                                    },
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
                                          physics:
                                              const NeverScrollableScrollPhysics(),
                                          gridDelegate:
                                              const SliverGridDelegateWithMaxCrossAxisExtent(
                                            maxCrossAxisExtent: 136,
                                            mainAxisExtent: 148,
                                            mainAxisSpacing: 14,
                                            crossAxisSpacing: 12,
                                          ),
                                          itemCount: section.items.length,
                                          itemBuilder: (context, index) {
                                            final item = section.items[index];
                                            final highlighted =
                                                highlightedCloudTypes
                                                    .contains(item.cloudType);
                                            final canClearNotice =
                                                captureNotice?.cloudType ==
                                                    item.cloudType;
                                            return _CloudDexCard(
                                              data: item,
                                              highlighted: highlighted,
                                              onViewed: highlighted ||
                                                      canClearNotice
                                                  ? () => _markCloudTypeViewed(
                                                        item.cloudType,
                                                      )
                                                  : null,
                                            );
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
              },
            );
          },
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

class _CloudDexTopNoticePadding extends StatelessWidget {
  const _CloudDexTopNoticePadding({
    required this.top,
    required this.child,
  });

  final double top;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(maxWidth: CloudLayout.maxContentWidth),
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              CloudLayout.screenPadding,
              top,
              CloudLayout.screenPadding,
              0,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _CloudDexCaptureNoticeCard extends StatelessWidget {
  const _CloudDexCaptureNoticeCard({
    required this.onViewMoment,
    required this.onSendToFriend,
    required this.onDismiss,
  });

  final VoidCallback onViewMoment;
  final VoidCallback onSendToFriend;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 12, 14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.92)),
        boxShadow: [
          BoxShadow(
            color: CloudColors.accent.withValues(alpha: 0.10),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: CloudColors.accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.auto_stories_rounded,
                  color: CloudColors.accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '오늘의 하늘이 도감에 담겼어요',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: CloudColors.textPrimary,
                            fontSize: 15,
                            height: 1.28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '도감에서 담은 순간을 다시 볼 수 있어요.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: CloudColors.textSecondary,
                            fontSize: 12,
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onDismiss,
                tooltip: '닫기',
                icon: const Icon(Icons.close_rounded),
                color: CloudColors.textSecondary,
                iconSize: 20,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 2,
              children: [
                _CloudDexNoticeActionButton(
                  onPressed: onSendToFriend,
                  label: '친구에게 보내기',
                  color: CloudColors.textSecondary,
                ),
                _CloudDexNoticeActionButton(
                  onPressed: onViewMoment,
                  label: '담긴 순간 보기',
                  color: CloudColors.accent,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CloudDexNoticeActionButton extends StatelessWidget {
  const _CloudDexNoticeActionButton({
    required this.label,
    required this.onPressed,
    required this.color,
  });

  final String label;
  final VoidCallback onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: color,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
            ),
      ),
      child: Text(label),
    );
  }
}

class _AchievementEarnedNoticeCard extends StatelessWidget {
  const _AchievementEarnedNoticeCard({
    required this.notice,
    required this.onViewAchievements,
    required this.onDismiss,
  });

  final _AchievementNotice notice;
  final VoidCallback onViewAchievements;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final count = notice.badgeIds.length;
    final title = count <= 1 ? '새 업적을 획득했어요' : '새 업적 $count개를 획득했어요';

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 15, 12, 13),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.92)),
        boxShadow: [
          BoxShadow(
            color: HomeScreen._amber.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: HomeScreen._amber.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.emoji_events_rounded,
              color: HomeScreen._amber,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: CloudColors.textPrimary,
                        fontSize: 14.5,
                        height: 1.28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  '업적 화면에서 새 배지를 확인할 수 있어요.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: CloudColors.textSecondary,
                        fontSize: 12,
                        height: 1.35,
                        letterSpacing: 0,
                      ),
                ),
              ],
            ),
          ),
          _CloudDexNoticeActionButton(
            onPressed: onViewAchievements,
            label: '업적 보기',
            color: HomeScreen._amber,
          ),
          IconButton(
            onPressed: onDismiss,
            tooltip: '닫기',
            icon: const Icon(Icons.close_rounded),
            color: CloudColors.textSecondary,
            iconSize: 20,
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
  const _CloudDexCard({
    required this.data,
    this.highlighted = false,
    this.onViewed,
  });

  final _AtlasItemData data;
  final bool highlighted;
  final VoidCallback? onViewed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    final isHighlighted = data.collected && highlighted;
    final border = isHighlighted
        ? Border.all(
            color: CloudColors.accent.withValues(alpha: 0.86),
            width: 1.4,
          )
        : data.collected
            ? Border.all(color: Colors.white.withValues(alpha: 0.9))
            : Border.all(
                color: CloudColors.lockBorder,
                style: BorderStyle.solid,
              );
    final cardShadowColor = isHighlighted ? CloudColors.accent : data.color;
    final cardImageTintColor = isHighlighted ? CloudColors.accent : data.color;
    final cardSurfaceColor = isHighlighted
        ? Color.alphaBlend(
            CloudColors.accent.withValues(alpha: 0.045),
            CloudColors.surfaceWarm,
          )
        : CloudColors.surfaceWarm;
    final shadows = data.collected
        ? [
            BoxShadow(
              color: cardShadowColor.withValues(
                alpha: isHighlighted ? 0.22 : 0.14,
              ),
              blurRadius: isHighlighted ? 30 : 24,
              spreadRadius: -5,
              offset: const Offset(0, 13),
            ),
            const BoxShadow(
              color: Color(0x185A465A),
              blurRadius: 18,
              spreadRadius: -6,
              offset: Offset(0, 9),
            ),
          ]
        : null;

    final card = Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: shadows,
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: radius,
        border: border,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: data.collected ? cardSurfaceColor : CloudColors.lockSurface,
            borderRadius: radius,
          ),
          child: data.collected
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset(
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
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Colors.white.withValues(
                                    alpha: isHighlighted ? 0.30 : 0.22,
                                  ),
                                  cardImageTintColor.withValues(
                                    alpha: isHighlighted ? 0.12 : 0.04,
                                  ),
                                  Colors.white.withValues(alpha: 0.02),
                                ],
                                stops: const [0, 0.46, 1],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  data.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyLarge
                                      ?.copyWith(
                                        color: CloudColors.textPrimary,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0,
                                      ),
                                ),
                              ),
                              if (isHighlighted)
                                const Padding(
                                  padding: EdgeInsets.only(left: 6),
                                  child: _CloudDexFreshDot(),
                                ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            data.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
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
        ),
      ),
    );

    if (!data.collected) {
      return card;
    }

    return Material(
      color: Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: () {
          onViewed?.call();
          Navigator.of(context).push(
            _softPageRoute(_CloudDexDetailScreen(data: data)),
          );
        },
        child: card,
      ),
    );
  }
}

class _CloudDexFreshDot extends StatelessWidget {
  const _CloudDexFreshDot();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFE86161),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.2),
      ),
      child: const SizedBox(width: 8, height: 8),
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
          ValueListenableBuilder<app_data.AppState>(
            valueListenable: _appState,
            builder: (context, appState, _) {
              final photoUrls = _cloudMomentPhotoUrls(data, appState);
              final previewUrls = photoUrls.take(3).toList(growable: false);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '이 구름을 담은 순간 · ${photoUrls.length}장',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: CloudColors.textSecondary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0,
                                  ),
                        ),
                      ),
                      if (photoUrls.length > 3)
                        TextButton(
                          onPressed: () {
                            _showCloudMomentGallerySheet(
                              context,
                              data: data,
                              photoUrls: photoUrls,
                            );
                          },
                          style: TextButton.styleFrom(
                            backgroundColor:
                                CloudColors.accent.withValues(alpha: 0.1),
                            foregroundColor: CloudColors.accent,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            minimumSize: const Size(0, 34),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('전체 보기'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _CapturedMomentGrid(
                    data: data,
                    photoUrls: previewUrls,
                    hiddenCount: photoUrls.length - previewUrls.length,
                  ),
                ],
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
    required this.hiddenCount,
  });

  final _AtlasItemData data;
  final List<String> photoUrls;
  final int hiddenCount;

  @override
  Widget build(BuildContext context) {
    if (photoUrls.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: CloudColors.surfaceWarm,
          borderRadius: BorderRadius.circular(CloudRadius.card),
          border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: data.color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.photo_camera_rounded,
                color: data.color,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '아직 이 구름을 담은 순간이 없어요',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: CloudColors.textSecondary,
                      fontSize: 13,
                      height: 1.45,
                      letterSpacing: 0,
                    ),
              ),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final rawCardWidth = (constraints.maxWidth - 20) / 3;
        final cardWidth = rawCardWidth > 124 ? 124.0 : rawCardWidth;

        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (var index = 0; index < photoUrls.length; index++)
              SizedBox(
                width: cardWidth,
                child: AspectRatio(
                  aspectRatio: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: CloudShadow.card,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: _CapturedMomentTile(
                        data: data,
                        index: index,
                        photoUrl: photoUrls[index],
                        hiddenCount:
                            index == photoUrls.length - 1 ? hiddenCount : 0,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CapturedMomentTile extends StatelessWidget {
  const _CapturedMomentTile({
    required this.data,
    required this.index,
    required this.photoUrl,
    required this.hiddenCount,
  });

  final _AtlasItemData data;
  final int index;
  final String? photoUrl;
  final int hiddenCount;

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
        _SkyPhotoImage(
          source: url,
          fit: BoxFit.cover,
          fallback: fallback,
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
        if (hiddenCount > 0)
          Container(
            alignment: Alignment.center,
            color: Colors.black.withValues(alpha: 0.34),
            child: Text(
              '+$hiddenCount',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                  ),
            ),
          ),
      ],
    );
  }
}

void _showCloudMomentGallerySheet(
  BuildContext context, {
  required _AtlasItemData data,
  required List<String> photoUrls,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => _CloudMomentGallerySheet(
      data: data,
      photoUrls: photoUrls,
    ),
  );
}

class _CloudMomentGallerySheet extends StatelessWidget {
  const _CloudMomentGallerySheet({
    required this.data,
    required this.photoUrls,
  });

  final _AtlasItemData data;
  final List<String> photoUrls;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.78;
    return Container(
      height: height,
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
      decoration: const BoxDecoration(
        color: CloudColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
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
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${data.name}을 담은 순간',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: CloudColors.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0,
                        ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${photoUrls.length}장',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: CloudColors.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: GridView.builder(
                padding: EdgeInsets.zero,
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 150,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                ),
                itemCount: photoUrls.length,
                itemBuilder: (context, index) {
                  final fallback = CustomPaint(
                    painter: _CapturedMomentPainter(
                      type: data.drawingType,
                      color: _momentColor(data.color, index),
                      index: index,
                    ),
                    child: const SizedBox.expand(),
                  );
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: _SkyPhotoImage(
                      source: photoUrls[index],
                      fit: BoxFit.contain,
                      fallback: fallback,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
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
  return data.info.description;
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
  final captures = _visibleDomainCaptures(state)
      .where((capture) => _captureBelongsToCloud(capture, data))
      .where((capture) => capture.photoDataUrl != null)
      .toList()
    ..sort((a, b) => b.capturedAt.compareTo(a.capturedAt));

  return captures
      .map((capture) => capture.photoDataUrl)
      .whereType<String>()
      .toList(growable: false);
}

bool _captureBelongsToCloud(app_data.SkyCapture capture, _AtlasItemData data) {
  if (_legacyCloudType(capture.cloudType) == data.cloudType) {
    return true;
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
  String? _lastTimelapseSyncSignature;

  void _scheduleTimelapseRecordSync(
    app_data.AppState state,
    DateTime today,
  ) {
    final signature =
        '${_dateOnlyFrom(today).toIso8601String()}:${state.captures.length}:${state.timelapseRecords.length}';
    if (_lastTimelapseSyncSignature == signature) {
      return;
    }
    _lastTimelapseSyncSignature = signature;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      unawaited(_syncTimelapseRecords(today));
    });
  }

  Future<void> _syncTimelapseRecords(DateTime today) async {
    final current = _appState.value;
    final next = app_data.ensureTimelapseRecords(
      currentState: current,
      today: today,
      createdAt: DateTime.now(),
    );
    if (next.timelapseRecords.length == current.timelapseRecords.length) {
      return;
    }
    _appState.value = next;
    await _persistCurrentUserAppState(next);
  }

  void _openTimelapsePlayer(_TimelapseItem item) {
    Navigator.of(context).push(
      _softPageRoute(_TimelapsePlayerScreen(item: item)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<_AuthSessionSnapshot>(
      valueListenable: _authSession,
      builder: (context, auth, _) {
        return ValueListenableBuilder<app_data.AppState>(
          valueListenable: _appState,
          builder: (context, appState, _) {
            final visibleState =
                auth.isSignedIn ? appState : app_data.AppState.empty();
            final today = _todayDate();
            if (auth.isSignedIn) {
              _scheduleTimelapseRecordSync(visibleState, today);
            }
            final sections = _timelapseSectionsForState(visibleState);
            final selectedIndex = _selectedIndex.clamp(0, sections.length - 1);
            final section = sections[selectedIndex];

            return Scaffold(
              backgroundColor: CloudColors.background,
              body: Stack(
                children: [
                  CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: _TimelapseHeader(
                          section: section,
                        ),
                      ),
                      if (!auth.isSignedIn)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              CloudLayout.screenPadding,
                              CloudLayout.pageTopGap,
                              CloudLayout.screenPadding,
                              CloudLayout.bottomNavClearance,
                            ),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                    maxWidth: CloudLayout.maxContentWidth),
                                child: const _AuthPromptCard(
                                  title: '로그인하면 타임랩스가 열려요',
                                  description: '촬영 기록을 남기면 시간별 하늘 변화가 여기에 쌓여요.',
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (auth.isSignedIn) ...[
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
                                    sections: sections,
                                    selectedIndex: selectedIndex,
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
                                child: section.items.isNotEmpty
                                    ? Column(
                                        children: [
                                          for (var i = 0;
                                              i < section.items.length;
                                              i++) ...[
                                            _TimelapseCard(
                                              item: section.items[i],
                                              onTap: () => _openTimelapsePlayer(
                                                section.items[i],
                                              ),
                                            ),
                                            if (i != section.items.length - 1)
                                              const SizedBox(height: 14),
                                          ],
                                        ],
                                      )
                                    : _TimelapseEmptyState(
                                        title: section.emptyTitle,
                                        description: section.emptyDescription,
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const Align(
                    alignment: Alignment.bottomCenter,
                    child: _MainBottomNav(activeTab: _MainTab.timelapse),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _TimelapseHeader extends StatelessWidget {
  const _TimelapseHeader({
    required this.section,
  });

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

class _TimelapseEmptyState extends StatelessWidget {
  const _TimelapseEmptyState({
    required this.title,
    required this.description,
  });

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.74),
        borderRadius: BorderRadius.circular(CloudRadius.card),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        boxShadow: CloudShadow.card,
      ),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: CloudColors.accent.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.movie_creation_outlined,
              color: CloudColors.accent,
              size: 26,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: CloudColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            description,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: CloudColors.textSecondary,
                  fontSize: 13,
                  height: 1.45,
                  letterSpacing: 0,
                ),
          ),
        ],
      ),
    );
  }
}

class _TimelapseCard extends StatelessWidget {
  const _TimelapseCard({
    required this.item,
    required this.onTap,
  });

  final _TimelapseItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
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
                      _SkyPhotoImage(
                        source: item.thumbnailPhotoDataUrl,
                        fit: BoxFit.cover,
                        fallback: CustomPaint(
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
                              CloudColors.textPrimary.withValues(alpha: 0.12),
                            ],
                          ),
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
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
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
        ),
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

class _TimelapsePlayerScreen extends StatefulWidget {
  const _TimelapsePlayerScreen({
    required this.item,
  });

  final _TimelapseItem item;

  @override
  State<_TimelapsePlayerScreen> createState() => _TimelapsePlayerScreenState();
}

class _TimelapsePlayerScreenState extends State<_TimelapsePlayerScreen> {
  Timer? _timer;
  int _frameIndex = 0;
  bool _playing = true;

  List<String> get _frames => widget.item.framePhotoDataUrls;

  @override
  void initState() {
    super.initState();
    if (_frames.length > 1) {
      _startTimer();
    } else {
      _playing = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 900), (_) {
      if (!mounted || _frames.isEmpty) {
        return;
      }
      setState(() {
        _frameIndex = (_frameIndex + 1) % _frames.length;
      });
    });
  }

  void _togglePlayback() {
    if (_frames.length <= 1) {
      return;
    }
    setState(() {
      _playing = !_playing;
    });
    if (_playing) {
      _startTimer();
    } else {
      _timer?.cancel();
    }
  }

  void _showPreviousFrame() {
    if (_frames.isEmpty) {
      return;
    }
    setState(() {
      _frameIndex = (_frameIndex - 1 + _frames.length) % _frames.length;
    });
  }

  void _showNextFrame() {
    if (_frames.isEmpty) {
      return;
    }
    setState(() {
      _frameIndex = (_frameIndex + 1) % _frames.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frames.isEmpty ? null : _frames[_frameIndex];
    return Scaffold(
      backgroundColor: CloudColors.background,
      body: Stack(
        children: [
          const Positioned.fill(child: SkyBackdrop()),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                CloudLayout.screenPadding,
                20,
                CloudLayout.screenPadding,
                24,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: CloudLayout.maxContentWidth,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _FeedBackButton(
                            onTap: () => Navigator.of(context).pop(),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              widget.item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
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
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        widget.item.range,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: CloudColors.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0,
                            ),
                      ),
                      const SizedBox(height: 18),
                      Expanded(
                        child: Center(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: AspectRatio(
                              aspectRatio: 16 / 9,
                              child: ColoredBox(
                                color: CloudColors.textPrimary,
                                child: _SkyPhotoImage(
                                  source: frame,
                                  fit: BoxFit.contain,
                                  fallback: CustomPaint(
                                    painter: _FeedCloudPainter(
                                      accentColor: widget.item.color,
                                      drawingType: widget.item.drawingType,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.9),
                          ),
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: '이전 사진',
                              onPressed: _showPreviousFrame,
                              icon: const Icon(Icons.skip_previous_rounded),
                              color: CloudColors.textSecondary,
                            ),
                            IconButton.filled(
                              tooltip: _playing ? '일시정지' : '재생',
                              onPressed: _togglePlayback,
                              style: IconButton.styleFrom(
                                backgroundColor: CloudColors.accent,
                                foregroundColor: Colors.white,
                              ),
                              icon: Icon(
                                _playing
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                              ),
                            ),
                            IconButton(
                              tooltip: '다음 사진',
                              onPressed: _showNextFrame,
                              icon: const Icon(Icons.skip_next_rounded),
                              color: CloudColors.textSecondary,
                            ),
                            const Spacer(),
                            Text(
                              _frames.isEmpty
                                  ? '0 / 0'
                                  : '${_frameIndex + 1} / ${_frames.length}',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: CloudColors.textSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0,
                                  ),
                            ),
                          ],
                        ),
                      ),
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

class _TimelapseSection {
  const _TimelapseSection({
    required this.label,
    required this.title,
    required this.description,
    required this.emptyTitle,
    required this.emptyDescription,
    required this.items,
  });

  final String label;
  final String title;
  final String description;
  final String emptyTitle;
  final String emptyDescription;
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
    required this.thumbnailPhotoDataUrl,
    required this.framePhotoDataUrls,
  });

  final String title;
  final String range;
  final String count;
  final String duration;
  final Color color;
  final _DexDrawingType drawingType;
  final String thumbnailPhotoDataUrl;
  final List<String> framePhotoDataUrls;
}

List<_TimelapseSection> _timelapseSectionsForState(
  app_data.AppState state,
) {
  final records = [...state.timelapseRecords]..sort((a, b) {
      final periodCompare = b.periodEnd.compareTo(a.periodEnd);
      if (periodCompare != 0) {
        return periodCompare;
      }
      return b.createdAt.compareTo(a.createdAt);
    });
  return [
    _weeklyTimelapseSection(records),
    _seasonalTimelapseSection(records),
    _yearlyTimelapseSection(records),
  ];
}

_TimelapseSection _weeklyTimelapseSection(
  List<app_data.TimelapseRecord> records,
) {
  final items = _timelapseItemsForType(records, app_data.TimelapseType.weekly);

  return _TimelapseSection(
    label: '일주일',
    title: '주간 타임랩스',
    description: items.isEmpty
        ? '한 주가 끝나면 타임랩스를 볼 수 있어요'
        : '완료된 주간 하늘을 실제 사진으로 이어 만든 기록이에요',
    emptyTitle: '완성된 주간 타임랩스가 없어요',
    emptyDescription: '지난 주에 사진을 담았다면 잠시 후 이곳에 저장돼요.',
    items: items,
  );
}

_TimelapseSection _seasonalTimelapseSection(
  List<app_data.TimelapseRecord> records,
) {
  final items =
      _timelapseItemsForType(records, app_data.TimelapseType.seasonal);

  return _TimelapseSection(
    label: '계절별',
    title: '계절 타임랩스',
    description:
        items.isEmpty ? '계절이 끝나면 타임랩스를 볼 수 있어요' : '지난 계절에 담은 하늘을 이어 만든 기록이에요',
    emptyTitle: '지난 계절에 담은 하늘이 없어요',
    emptyDescription: '현재 계절이 끝나면 새 계절 타임랩스를 확인할 수 있어요.',
    items: items,
  );
}

_TimelapseSection _yearlyTimelapseSection(
  List<app_data.TimelapseRecord> records,
) {
  final items = _timelapseItemsForType(records, app_data.TimelapseType.yearly);

  return _TimelapseSection(
    label: '1년',
    title: '연간 타임랩스',
    description:
        items.isEmpty ? '올해가 끝나면 타임랩스를 볼 수 있어요' : '지난 해에 담은 하늘을 이어 만든 긴 기록이에요',
    emptyTitle: '지난 해에 담은 하늘이 없어요',
    emptyDescription: '올해가 끝나면 1년 동안 담은 하늘을 이어볼 수 있어요.',
    items: items,
  );
}

List<_TimelapseItem> _timelapseItemsForType(
  List<app_data.TimelapseRecord> records,
  app_data.TimelapseType type,
) {
  return [
    for (final record in records)
      if (record.type == type && record.framePhotoDataUrls.isNotEmpty)
        _timelapseItemFromRecord(record),
  ];
}

_TimelapseItem _timelapseItemFromRecord(app_data.TimelapseRecord record) {
  final cloudType = _timelapseCoverCloudType(record.coverCloudType);
  return _TimelapseItem(
    title: record.title,
    range: record.rangeLabel,
    count: '${record.framePhotoDataUrls.length}장',
    duration: _timelapseDurationLabel(record.framePhotoDataUrls.length),
    color: _legacyColorForCloudType(cloudType),
    drawingType: _legacyDrawingForCloudType(cloudType),
    thumbnailPhotoDataUrl: record.thumbnailPhotoDataUrl,
    framePhotoDataUrls: record.framePhotoDataUrls,
  );
}

app_data.CloudType _timelapseCoverDomainCloudType(String value) {
  for (final type in app_data.CloudType.values) {
    if (type.name == value) {
      return type;
    }
  }
  return app_data.CloudType.cumulus;
}

CloudType _timelapseCoverCloudType(String value) {
  return _legacyCloudType(_timelapseCoverDomainCloudType(value));
}

String _timelapseDurationLabel(int captureCount) {
  final seconds = (captureCount * 4).clamp(6, 45).toInt();
  return '00:${seconds.toString().padLeft(2, '0')}';
}

Color _demoStyleColor(String styleKey) {
  return switch (styleKey) {
    'cirrus_rose' || 'stratocumulus_rose' => HomeScreen._rose,
    'cumulus_mint' || 'cirrocumulus' => HomeScreen._mint,
    'altocumulus' => HomeScreen._amber,
    _ => HomeScreen._blue,
  };
}

_DexDrawingType _demoStyleDrawingType(String styleKey) {
  return switch (styleKey) {
    'cirrus_rose' => _DexDrawingType.cirrus,
    'cirrocumulus' => _DexDrawingType.cirrocumulus,
    'altocumulus' => _DexDrawingType.altocumulus,
    'stratocumulus_rose' => _DexDrawingType.stratocumulus,
    _ => _DexDrawingType.cumulus,
  };
}

class MySkyScreen extends StatelessWidget {
  const MySkyScreen({super.key});

  void _openAchievements(BuildContext context) {
    final highlightBadgeIds =
        List<String>.unmodifiable(_appState.value.unseenBadgeIds);
    unawaited(_markAchievementsViewed());
    Navigator.of(context).push(
      _softPageRoute(
        AchievementListScreen(highlightBadgeIds: highlightBadgeIds),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<_AuthSessionSnapshot>(
      valueListenable: _authSession,
      builder: (context, auth, _) {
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
                          child: auth.isSignedIn
                              ? Column(
                                  children: [
                                    _AccountActionCard(
                                      displayName: auth.displayName,
                                      email: auth.email,
                                    ),
                                    const SizedBox(
                                        height: CloudLayout.sectionGap),
                                    const _MyStatsRow(),
                                    const SizedBox(
                                        height: CloudLayout.sectionGap),
                                    _MyAchievementPreview(
                                      onViewAll: () =>
                                          _openAchievements(context),
                                    ),
                                    const SizedBox(
                                        height: CloudLayout.sectionGap),
                                    const _MySkyCalendar(),
                                  ],
                                )
                              : const _AuthPromptCard(
                                  title: '로그인이 필요해요',
                                  description:
                                      '로그인하면 촬영 기록, 배지, 수집 통계를 확인할 수 있어요.',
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
      },
    );
  }
}

class _AccountActionCard extends StatelessWidget {
  const _AccountActionCard({
    this.displayName,
    this.email,
  });

  final String? displayName;
  final String? email;

  void _editDisplayName(BuildContext context) {
    Navigator.of(context).push(
      _softPageRoute(const DisplayNameScreen(requiredSetup: false)),
    );
  }

  void _changePassword(BuildContext context) {
    Navigator.of(context).push(
      _softPageRoute(const PasswordChangeScreen()),
    );
  }

  void _openFriends(BuildContext context) {
    Navigator.of(context).push(
      _softPageRoute(const FriendsScreen()),
    );
  }

  Future<void> _signOut(BuildContext context) async {
    await _persistCurrentUserAppState(_appState.value);
    await _supabaseAppService.signOut();
    _syncAuthSession();
    _appState.value = app_data.AppState.empty();
    if (!context.mounted) {
      return;
    }
    _activeMainTab.value = _MainTab.dex;
  }

  @override
  Widget build(BuildContext context) {
    final name = displayName == null || displayName!.trim().isEmpty
        ? '하늘'
        : displayName!;
    final actionTextStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: CloudColors.textSecondary,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0,
        );
    final actionButtonStyle = TextButton.styleFrom(
      foregroundColor: CloudColors.textSecondary,
      padding: EdgeInsets.zero,
      minimumSize: const Size(0, 24),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      textStyle: actionTextStyle,
    );
    final actionSeparatorStyle = actionTextStyle?.copyWith(
      color: CloudColors.textSecondary.withValues(alpha: 0.58),
      fontWeight: FontWeight.w500,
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
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.person_rounded, color: CloudColors.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: CloudColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                ),
                if (email != null && email!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    email!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: CloudColors.textSecondary,
                          fontSize: 11,
                          letterSpacing: 0,
                        ),
                  ),
                ],
                const SizedBox(height: 7),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 2,
                  children: [
                    TextButton(
                      style: actionButtonStyle,
                      onPressed: () => _editDisplayName(context),
                      child: const Text('이름 수정'),
                    ),
                    Text('·', style: actionSeparatorStyle),
                    TextButton(
                      style: actionButtonStyle,
                      onPressed: () => _changePassword(context),
                      child: const Text('비밀번호 변경'),
                    ),
                    Text('·', style: actionSeparatorStyle),
                    TextButton(
                      style: actionButtonStyle,
                      onPressed: () => _openFriends(context),
                      child: const Text('친구'),
                    ),
                    Text('·', style: actionSeparatorStyle),
                    TextButton(
                      style: actionButtonStyle,
                      onPressed: () => _signOut(context),
                      child: const Text('로그아웃'),
                    ),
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

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final TextEditingController _friendCodeController = TextEditingController();
  app_data.FriendDashboard? _dashboard;
  bool _loading = true;
  bool _sending = false;
  String? _acceptingRequestId;
  String? _message;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  @override
  void dispose() {
    _friendCodeController.dispose();
    super.dispose();
  }

  Future<void> _loadDashboard() async {
    final userId = _currentUserId;
    final repository = _remoteFriendRepository();
    if (userId == null || repository == null) {
      if (!mounted) {
        return;
      }
      setState(() {
        _dashboard = null;
        _loading = false;
        _message = repository == null
            ? '친구 기능은 Supabase 연결 후 사용할 수 있어요.'
            : '로그인 후 친구 기능을 사용할 수 있어요.';
      });
      return;
    }

    setState(() => _loading = true);
    try {
      final dashboard = await repository.fetchDashboard(
        userId: userId,
        displayName: _currentDisplayName(),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _dashboard = dashboard;
        _loading = false;
        _message = null;
      });
      unawaited(_applyFriendAchievementProgress(dashboard.friends.length));
    } catch (error, stackTrace) {
      debugPrint('Friend dashboard load failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) {
        return;
      }
      setState(() {
        _dashboard = null;
        _loading = false;
        _message = '친구 정보를 불러오지 못했어요. 잠시 후 다시 시도해 주세요.';
      });
    }
  }

  Future<void> _sendFriendRequest() async {
    final userId = _currentUserId;
    final repository = _remoteFriendRepository();
    if (userId == null || repository == null || _sending) {
      return;
    }

    setState(() {
      _sending = true;
      _message = null;
    });

    try {
      await repository.sendFriendRequest(
        requesterId: userId,
        friendCode: _friendCodeController.text,
      );
      _friendCodeController.clear();
      await _loadDashboard();
      if (!mounted) {
        return;
      }
      setState(() {
        _message = '친구 요청을 보냈어요.';
      });
    } on app_data.FriendFeatureException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _message = error.message;
      });
    } catch (error, stackTrace) {
      debugPrint('Friend request failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) {
        return;
      }
      setState(() {
        _message = '친구 요청을 보내지 못했어요.';
      });
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  Future<void> _acceptFriendRequest(app_data.FriendListItem item) async {
    final userId = _currentUserId;
    final repository = _remoteFriendRepository();
    if (userId == null ||
        repository == null ||
        _acceptingRequestId == item.friendship.id) {
      return;
    }

    setState(() {
      _acceptingRequestId = item.friendship.id;
      _message = null;
    });

    try {
      await repository.acceptFriendRequest(
        friendshipId: item.friendship.id,
        userId: userId,
      );
      await _loadDashboard();
      if (!mounted) {
        return;
      }
      setState(() {
        _message = '${item.profile.displayName}님과 하늘 친구가 되었어요.';
      });
    } catch (error, stackTrace) {
      debugPrint('Friend accept failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) {
        return;
      }
      setState(() {
        _message = '친구 요청을 수락하지 못했어요.';
      });
    } finally {
      if (mounted) {
        setState(() => _acceptingRequestId = null);
      }
    }
  }

  void _copyFriendCode(String friendCode) {
    Clipboard.setData(ClipboardData(text: friendCode));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('친구 코드를 복사했어요.')),
    );
  }

  void _openConversation(app_data.FriendListItem item) {
    Navigator.of(context).push(
      _softPageRoute(
        SkyConversationScreen(friend: item.profile),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = _dashboard;
    return Scaffold(
      backgroundColor: CloudColors.background,
      body: Stack(
        children: [
          const Positioned.fill(child: SkyBackdrop()),
          SafeArea(
            child: RefreshIndicator(
              color: CloudColors.accent,
              onRefresh: _loadDashboard,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        CloudLayout.screenPadding,
                        20,
                        CloudLayout.screenPadding,
                        8,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: CloudLayout.maxContentWidth,
                          ),
                          child: Row(
                            children: [
                              _FeedBackButton(
                                onTap: () => Navigator.of(context).pop(),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                '하늘 친구',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(
                                      color: CloudColors.textPrimary,
                                      fontSize: 26,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        CloudLayout.screenPadding,
                        12,
                        CloudLayout.screenPadding,
                        28,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: CloudLayout.maxContentWidth,
                          ),
                          child: _loading
                              ? const _FriendPanel(
                                  child: Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(18),
                                      child: CircularProgressIndicator(
                                        color: CloudColors.accent,
                                      ),
                                    ),
                                  ),
                                )
                              : Column(
                                  children: [
                                    if (dashboard == null)
                                      _FriendPanel(
                                        child: _FriendEmptyText(
                                          _message ?? '친구 정보를 불러오지 못했어요.',
                                        ),
                                      )
                                    else ...[
                                      _FriendCodePanel(
                                        profile: dashboard.myProfile,
                                        onCopy: _copyFriendCode,
                                      ),
                                      const SizedBox(height: 12),
                                      _FriendRequestPanel(
                                        controller: _friendCodeController,
                                        sending: _sending,
                                        onSend: _sendFriendRequest,
                                      ),
                                      const SizedBox(height: 12),
                                      if (_message != null)
                                        _FriendPanel(
                                          child: Text(
                                            _message!,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color:
                                                      CloudColors.textSecondary,
                                                  fontSize: 12,
                                                  height: 1.4,
                                                  letterSpacing: 0,
                                                ),
                                          ),
                                        ),
                                      if (_message != null)
                                        const SizedBox(height: 12),
                                      _FriendListPanel(
                                        title:
                                            '받은 요청 ${dashboard.receivedRequests.length}',
                                        emptyText: '받은 친구 요청이 없어요.',
                                        items: dashboard.receivedRequests,
                                        acceptingRequestId: _acceptingRequestId,
                                        onAccept: _acceptFriendRequest,
                                      ),
                                      const SizedBox(height: 12),
                                      _FriendListPanel(
                                        title: '친구 ${dashboard.friends.length}',
                                        emptyText: '아직 연결된 하늘 친구가 없어요.',
                                        items: dashboard.friends,
                                        onOpenConversation: _openConversation,
                                      ),
                                      const SizedBox(height: 12),
                                      _FriendListPanel(
                                        title:
                                            '보낸 요청 ${dashboard.sentRequests.length}',
                                        emptyText: '보낸 친구 요청이 없어요.',
                                        items: dashboard.sentRequests,
                                        trailingLabel: '대기 중',
                                      ),
                                    ],
                                  ],
                                ),
                        ),
                      ),
                    ),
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

class _FriendPanel extends StatelessWidget {
  const _FriendPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(CloudRadius.card),
        border: Border.all(color: Colors.white.withValues(alpha: 0.92)),
        boxShadow: CloudShadow.card,
      ),
      child: child,
    );
  }
}

class _FriendCodePanel extends StatelessWidget {
  const _FriendCodePanel({
    required this.profile,
    required this.onCopy,
  });

  final app_data.UserProfile profile;
  final ValueChanged<String> onCopy;

  @override
  Widget build(BuildContext context) {
    return _FriendPanel(
      child: Row(
        children: [
          const Icon(Icons.people_alt_rounded, color: CloudColors.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '내 친구 코드',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: CloudColors.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  profile.friendCode,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: CloudColors.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.8,
                      ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: '친구 코드 복사',
            onPressed: () => onCopy(profile.friendCode),
            icon: const Icon(Icons.copy_rounded),
            color: CloudColors.accent,
          ),
        ],
      ),
    );
  }
}

class _FriendRequestPanel extends StatelessWidget {
  const _FriendRequestPanel({
    required this.controller,
    required this.sending,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return _FriendPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '친구 코드 입력',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: CloudColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0,
                ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) {
                    if (!sending) {
                      onSend();
                    }
                  },
                  decoration: const InputDecoration(
                    hintText: '예: GROOM7A',
                    prefixIcon: Icon(Icons.tag_rounded),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: sending ? null : onSend,
                child: Text(sending ? '전송 중' : '요청'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FriendListPanel extends StatelessWidget {
  const _FriendListPanel({
    required this.title,
    required this.emptyText,
    required this.items,
    this.acceptingRequestId,
    this.onAccept,
    this.onOpenConversation,
    this.conversationLabel = '하늘 대화',
    this.trailingLabel,
  });

  final String title;
  final String emptyText;
  final List<app_data.FriendListItem> items;
  final String? acceptingRequestId;
  final ValueChanged<app_data.FriendListItem>? onAccept;
  final ValueChanged<app_data.FriendListItem>? onOpenConversation;
  final String conversationLabel;
  final String? trailingLabel;

  @override
  Widget build(BuildContext context) {
    return _FriendPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: CloudColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0,
                ),
          ),
          const SizedBox(height: 10),
          if (items.isEmpty)
            _FriendEmptyText(emptyText)
          else
            for (var index = 0; index < items.length; index += 1) ...[
              if (index > 0)
                Divider(
                  height: 18,
                  color: CloudColors.lockBorder.withValues(alpha: 0.58),
                ),
              _FriendListTile(
                item: items[index],
                accepting: acceptingRequestId == items[index].friendship.id,
                onAccept: onAccept,
                onOpenConversation: onOpenConversation,
                conversationLabel: conversationLabel,
                trailingLabel: trailingLabel,
              ),
            ],
        ],
      ),
    );
  }
}

class _FriendListTile extends StatelessWidget {
  const _FriendListTile({
    required this.item,
    required this.accepting,
    this.onAccept,
    this.onOpenConversation,
    this.conversationLabel = '하늘 대화',
    this.trailingLabel,
  });

  final app_data.FriendListItem item;
  final bool accepting;
  final ValueChanged<app_data.FriendListItem>? onAccept;
  final ValueChanged<app_data.FriendListItem>? onOpenConversation;
  final String conversationLabel;
  final String? trailingLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        CircleAvatar(
          radius: 17,
          backgroundColor: CloudColors.accent.withValues(alpha: 0.12),
          child: const Icon(
            Icons.person_rounded,
            size: 18,
            color: CloudColors.accent,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.profile.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: CloudColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                item.profile.friendCode,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: CloudColors.textSecondary,
                      fontSize: 11,
                      letterSpacing: 0.6,
                    ),
              ),
            ],
          ),
        ),
        if (onAccept != null)
          TextButton(
            onPressed: accepting ? null : () => onAccept!(item),
            child: Text(accepting ? '수락 중' : '수락'),
          )
        else if (onOpenConversation != null)
          TextButton.icon(
            onPressed: () => onOpenConversation!(item),
            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 15),
            label: Text(conversationLabel),
          )
        else if (trailingLabel != null)
          Text(
            trailingLabel!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: CloudColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                ),
          ),
      ],
    );
  }
}

class _FriendEmptyText extends StatelessWidget {
  const _FriendEmptyText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: CloudColors.textSecondary,
            fontSize: 12,
            height: 1.45,
            letterSpacing: 0,
          ),
    );
  }
}

class SkyFriendSendScreen extends StatefulWidget {
  const SkyFriendSendScreen({
    super.key,
    required this.capture,
  });

  final app_data.SkyCapture capture;

  @override
  State<SkyFriendSendScreen> createState() => _SkyFriendSendScreenState();
}

class _SkyFriendSendScreenState extends State<SkyFriendSendScreen> {
  app_data.FriendDashboard? _dashboard;
  bool _loading = true;
  String? _message;

  @override
  void initState() {
    super.initState();
    _loadFriends();
  }

  Future<void> _loadFriends() async {
    final userId = _currentUserId;
    final repository = _remoteFriendRepository();
    if (userId == null || repository == null) {
      if (!mounted) {
        return;
      }
      setState(() {
        _dashboard = null;
        _loading = false;
        _message = repository == null
            ? '친구 기능은 Supabase 연결 후 사용할 수 있어요.'
            : '로그인 후 친구에게 하늘을 보낼 수 있어요.';
      });
      return;
    }

    setState(() => _loading = true);
    try {
      final dashboard = await repository.fetchDashboard(
        userId: userId,
        displayName: _currentDisplayName(),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _dashboard = dashboard;
        _loading = false;
        _message = null;
      });
    } catch (error, stackTrace) {
      debugPrint('Friend send list load failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) {
        return;
      }
      setState(() {
        _dashboard = null;
        _loading = false;
        _message = '친구 목록을 불러오지 못했어요.';
      });
    }
  }

  void _openConversation(app_data.FriendListItem item) {
    Navigator.of(context).pushReplacement(
      _softPageRoute(
        SkyConversationScreen(
          friend: item.profile,
          initialCapture: widget.capture,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = _dashboard;
    return Scaffold(
      backgroundColor: CloudColors.background,
      body: Stack(
        children: [
          const Positioned.fill(child: SkyBackdrop()),
          SafeArea(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      CloudLayout.screenPadding,
                      20,
                      CloudLayout.screenPadding,
                      8,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: CloudLayout.maxContentWidth,
                        ),
                        child: Row(
                          children: [
                            _FeedBackButton(
                              onTap: () => Navigator.of(context).pop(),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                '친구에게 보내기',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(
                                      color: CloudColors.textPrimary,
                                      fontSize: 25,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0,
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
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      CloudLayout.screenPadding,
                      12,
                      CloudLayout.screenPadding,
                      CloudLayout.bottomNavClearance,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: CloudLayout.maxContentWidth,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _FriendPanel(
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: SizedBox(
                                      width: 72,
                                      height: 72,
                                      child: _SkyPhotoImage(
                                        source: widget.capture.photoDataUrl,
                                        fit: BoxFit.cover,
                                        fallback: Container(
                                          color: CloudColors.lockSurface,
                                          child: const Icon(
                                            Icons.image_outlined,
                                            color: CloudColors.textMuted,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          widget.capture.cloudName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                color: CloudColors.textPrimary,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 0,
                                              ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '보낼 친구를 선택하면 대화방에서 멘트를 적을 수 있어요.',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color:
                                                    CloudColors.textSecondary,
                                                fontSize: 12,
                                                height: 1.4,
                                                letterSpacing: 0,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (_loading)
                              const _FriendPanel(
                                child: Center(
                                  child: Padding(
                                    padding: EdgeInsets.all(18),
                                    child: CircularProgressIndicator(
                                      color: CloudColors.accent,
                                    ),
                                  ),
                                ),
                              )
                            else if (dashboard == null)
                              _FriendPanel(
                                child: _FriendEmptyText(
                                  _message ?? '친구 목록을 불러오지 못했어요.',
                                ),
                              )
                            else
                              _FriendListPanel(
                                title: '보낼 친구 ${dashboard.friends.length}',
                                emptyText: '아직 연결된 하늘 친구가 없어요.',
                                items: dashboard.friends,
                                onOpenConversation: _openConversation,
                                conversationLabel: '보내기',
                              ),
                          ],
                        ),
                      ),
                    ),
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

class SkyConversationScreen extends StatefulWidget {
  const SkyConversationScreen({
    super.key,
    required this.friend,
    this.initialCapture,
  });

  final app_data.UserProfile friend;
  final app_data.SkyCapture? initialCapture;

  @override
  State<SkyConversationScreen> createState() => _SkyConversationScreenState();
}

class _SkyConversationScreenState extends State<SkyConversationScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  app_data.SkyConversation? _conversation;
  List<app_data.SkyMessage> _messages = const [];
  app_data.SkyCapture? _pendingCapture;
  bool _loading = true;
  bool _sending = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _pendingCapture = widget.initialCapture;
    _openConversation();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _openConversation() async {
    await _tryOpenConversation(showLoading: true);
  }

  Future<app_data.SkyConversation?> _tryOpenConversation({
    required bool showLoading,
  }) async {
    final userId = _currentUserId;
    final repository = _remoteChatRepository();
    if (userId == null || repository == null) {
      if (!mounted) {
        return null;
      }
      setState(() {
        _loading = false;
        _message = repository == null
            ? '하늘 대화는 Supabase 연결 후 사용할 수 있어요.'
            : '로그인 후 하늘 대화를 사용할 수 있어요.';
      });
      return null;
    }

    if (showLoading) {
      setState(() {
        _loading = true;
        _message = null;
      });
    } else {
      setState(() => _message = '대화방 연결을 다시 시도하고 있어요.');
    }

    try {
      final conversation = await repository.openDirectConversation(
        currentUserId: userId,
        friendUserId: widget.friend.userId,
      );
      final messages = await repository.fetchMessages(
        conversationId: conversation.id,
      );
      if (!mounted) {
        return null;
      }
      setState(() {
        _conversation = conversation;
        _messages = messages;
        _loading = false;
        _message = null;
      });
      _scrollToBottom();
      return conversation;
    } catch (error, stackTrace) {
      debugPrint('Conversation open failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) {
        return null;
      }
      setState(() {
        _loading = false;
        _message = '대화방을 열지 못했어요. 잠시 후 다시 시도해 주세요.';
      });
      return null;
    }
  }

  Future<void> _reloadMessages() async {
    final repository = _remoteChatRepository();
    final conversation = _conversation;
    if (repository == null || conversation == null) {
      return;
    }
    final messages = await repository.fetchMessages(
      conversationId: conversation.id,
    );
    if (!mounted) {
      return;
    }
    setState(() => _messages = messages);
    _scrollToBottom();
  }

  Future<void> _sendMessage() async {
    if (_sending) {
      return;
    }
    final userId = _currentUserId;
    final repository = _remoteChatRepository();
    var conversation = _conversation;
    final body = _messageController.text.trim();
    final capture = _pendingCapture;
    if (userId == null || repository == null) {
      return;
    }
    if (body.isEmpty && capture == null) {
      setState(() => _message = '보낼 내용을 입력해 주세요.');
      return;
    }

    setState(() {
      _sending = true;
      _message = null;
    });

    try {
      conversation ??= await _tryOpenConversation(showLoading: false);
      if (conversation == null) {
        if (mounted) {
          setState(() => _sending = false);
        }
        return;
      }

      String? imagePath;
      if (capture != null) {
        final payload = _feedImageUploadPayload(capture.photoDataUrl);
        if (payload == null) {
          throw const app_data.ChatFeatureException('사진을 보낼 수 없어요.');
        }
        imagePath = await repository.uploadChatImage(
          userId: userId,
          fileName: 'chat_${capture.id}.${payload.extension}',
          bytes: payload.bytes,
          contentType: payload.contentType,
        );
      }

      await repository.createMessage(
        conversationId: conversation.id,
        senderId: userId,
        body: body,
        imagePath: imagePath,
        cloudType: capture?.cloudType.name,
        cloudName: capture?.cloudName,
        sourceCaptureId: capture?.id,
      );
      if (!mounted) {
        return;
      }
      _messageController.clear();
      setState(() {
        _pendingCapture = null;
        _sending = false;
      });
      await _reloadMessages();
    } catch (error, stackTrace) {
      debugPrint('Message send failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) {
        return;
      }
      setState(() {
        _sending = false;
        _message = error is app_data.ChatFeatureException
            ? error.message
            : '메시지를 보내지 못했어요.';
      });
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) {
        return;
      }
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _openPhotoPicker() {
    final captures = _shareablePhotoCaptures(_appState.value);
    if (captures.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('보낼 수 있는 촬영 사진이 없어요.')),
        );
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.62,
          minChildSize: 0.34,
          maxChildSize: 0.86,
          builder: (context, scrollController) {
            return _ChatPhotoPickerSheet(
              captures: captures,
              scrollController: scrollController,
              onSelected: (capture) {
                Navigator.of(sheetContext).pop();
                setState(() => _pendingCapture = capture);
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = _currentUserId;
    return Scaffold(
      backgroundColor: CloudColors.background,
      body: Stack(
        children: [
          const Positioned.fill(child: SkyBackdrop()),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    CloudLayout.screenPadding,
                    16,
                    CloudLayout.screenPadding,
                    10,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: CloudLayout.maxContentWidth,
                      ),
                      child: Row(
                        children: [
                          _FeedBackButton(
                            onTap: () => Navigator.of(context).pop(),
                          ),
                          const SizedBox(width: 12),
                          CircleAvatar(
                            radius: 18,
                            backgroundColor:
                                CloudColors.accent.withValues(alpha: 0.12),
                            child: const Icon(
                              Icons.person_rounded,
                              size: 19,
                              color: CloudColors.accent,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.friend.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyLarge
                                      ?.copyWith(
                                        color: CloudColors.textPrimary,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0,
                                      ),
                                ),
                                Text(
                                  '하늘 대화',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: CloudColors.textSecondary,
                                        fontSize: 11,
                                        letterSpacing: 0,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: '새로고침',
                            onPressed: _loading ? null : _reloadMessages,
                            icon: const Icon(Icons.refresh_rounded),
                            color: CloudColors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: CloudLayout.maxContentWidth,
                      ),
                      child: _loading
                          ? const Center(
                              child: CircularProgressIndicator(
                                color: CloudColors.accent,
                              ),
                            )
                          : _message != null && _messages.isEmpty
                              ? _ChatEmptyPanel(message: _message!)
                              : ListView.builder(
                                  controller: _scrollController,
                                  padding: const EdgeInsets.fromLTRB(
                                    CloudLayout.screenPadding,
                                    10,
                                    CloudLayout.screenPadding,
                                    18,
                                  ),
                                  itemCount:
                                      _messages.isEmpty ? 1 : _messages.length,
                                  itemBuilder: (context, index) {
                                    if (_messages.isEmpty) {
                                      return const _ChatEmptyPanel(
                                        message: '아직 주고받은 하늘이 없어요.',
                                      );
                                    }
                                    final message = _messages[index];
                                    return _ChatMessageBubble(
                                      message: message,
                                      mine: message.senderId == currentUserId,
                                    );
                                  },
                                ),
                    ),
                  ),
                ),
                if (_message != null && _messages.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: CloudLayout.screenPadding,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: CloudLayout.maxContentWidth,
                        ),
                        child: Text(
                          _message!,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: CloudColors.textSecondary,
                                    fontSize: 12,
                                    letterSpacing: 0,
                                  ),
                        ),
                      ),
                    ),
                  ),
                _ChatInputBar(
                  controller: _messageController,
                  pendingCapture: _pendingCapture,
                  sending: _sending,
                  onAttachPhoto: _openPhotoPicker,
                  onRemovePhoto: () => setState(() => _pendingCapture = null),
                  onSend: _sendMessage,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatEmptyPanel extends StatelessWidget {
  const _ChatEmptyPanel({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: 24),
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(CloudRadius.card),
          border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
          boxShadow: CloudShadow.card,
        ),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: CloudColors.textSecondary,
                fontSize: 13,
                height: 1.4,
                letterSpacing: 0,
              ),
        ),
      ),
    );
  }
}

class _ChatMessageBubble extends StatelessWidget {
  const _ChatMessageBubble({
    required this.message,
    required this.mine,
  });

  final app_data.SkyMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final imageSource = message.imageUrl ?? message.imagePath;
    final hasImage = imageSource != null && imageSource.trim().isNotEmpty;
    final hasBody = message.body.trim().isNotEmpty;
    final cloudType = _cloudTypeFromRemote(message.cloudType);
    final fallbackColor = cloudType == null
        ? CloudColors.lockSurface
        : _legacyColorForCloudType(cloudType).withValues(alpha: 0.16);

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 330),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: mine
              ? CloudColors.accent.withValues(alpha: 0.95)
              : Colors.white.withValues(alpha: 0.84),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 6),
            bottomRight: Radius.circular(mine ? 6 : 18),
          ),
          boxShadow: CloudShadow.card,
        ),
        child: Column(
          crossAxisAlignment:
              mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasImage) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: 4 / 5,
                  child: _SkyPhotoImage(
                    source: imageSource,
                    fit: BoxFit.cover,
                    fallback: Container(
                      color: fallbackColor,
                      child: const Icon(
                        Icons.image_not_supported_outlined,
                        color: CloudColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
              if (message.cloudName != null && message.cloudName!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Text(
                    message.cloudName!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: mine
                              ? Colors.white.withValues(alpha: 0.86)
                              : CloudColors.textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0,
                        ),
                  ),
                ),
            ],
            if (hasBody) ...[
              if (hasImage) const SizedBox(height: 8),
              Text(
                message.body,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: mine ? Colors.white : CloudColors.textPrimary,
                      fontSize: 13,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
              ),
            ],
            const SizedBox(height: 5),
            Text(
              _formatChatMessageTime(message.createdAt),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: mine
                        ? Colors.white.withValues(alpha: 0.72)
                        : CloudColors.textMuted,
                    fontSize: 10,
                    letterSpacing: 0,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatInputBar extends StatelessWidget {
  const _ChatInputBar({
    required this.controller,
    required this.pendingCapture,
    required this.sending,
    required this.onAttachPhoto,
    required this.onRemovePhoto,
    required this.onSend,
  });

  final TextEditingController controller;
  final app_data.SkyCapture? pendingCapture;
  final bool sending;
  final VoidCallback onAttachPhoto;
  final VoidCallback onRemovePhoto;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final capture = pendingCapture;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          CloudLayout.screenPadding,
          8,
          CloudLayout.screenPadding,
          12,
        ),
        decoration: BoxDecoration(
          color: CloudColors.background.withValues(alpha: 0.96),
          border: Border(
            top: BorderSide(
              color: CloudColors.lockBorder.withValues(alpha: 0.46),
            ),
          ),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: CloudLayout.maxContentWidth,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (capture != null) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.76),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox(
                            width: 48,
                            height: 48,
                            child: _SkyPhotoImage(
                              source: capture.photoDataUrl,
                              fit: BoxFit.cover,
                              fallback: Container(
                                color: CloudColors.lockSurface,
                                child: const Icon(
                                  Icons.image_outlined,
                                  color: CloudColors.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            capture.cloudName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: CloudColors.textPrimary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0,
                                    ),
                          ),
                        ),
                        IconButton(
                          tooltip: '사진 빼기',
                          onPressed: sending ? null : onRemovePhoto,
                          icon: const Icon(Icons.close_rounded),
                          color: CloudColors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ],
                Row(
                  children: [
                    IconButton(
                      tooltip: '사진 선택',
                      onPressed: sending ? null : onAttachPhoto,
                      icon: const Icon(Icons.image_rounded),
                      color: CloudColors.accent,
                    ),
                    Expanded(
                      child: TextField(
                        controller: controller,
                        enabled: !sending,
                        keyboardType: TextInputType.multiline,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.newline,
                        enableSuggestions: true,
                        autocorrect: true,
                        decoration: const InputDecoration(
                          hintText: '짧은 멘트를 남겨보세요',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: sending ? null : onSend,
                      child: Text(sending ? '전송 중' : '보내기'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatPhotoPickerSheet extends StatelessWidget {
  const _ChatPhotoPickerSheet({
    required this.captures,
    required this.scrollController,
    required this.onSelected,
  });

  final List<app_data.SkyCapture> captures;
  final ScrollController scrollController;
  final ValueChanged<app_data.SkyCapture> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: CloudColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: ListView.separated(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Text(
              '보낼 하늘 선택',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: CloudColors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0,
                  ),
            );
          }
          final capture = captures[index - 1];
          return InkWell(
            onTap: () => onSelected(capture),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.76),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 70,
                      height: 70,
                      child: _SkyPhotoImage(
                        source: capture.photoDataUrl,
                        fit: BoxFit.cover,
                        fallback: Container(
                          color: CloudColors.lockSurface,
                          child: const Icon(
                            Icons.image_outlined,
                            color: CloudColors.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          capture.cloudName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: CloudColors.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0,
                                  ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _formatCaptureDate(capture.capturedAt),
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: CloudColors.textSecondary,
                                    fontSize: 11,
                                    letterSpacing: 0,
                                  ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: CloudColors.textSecondary,
                  ),
                ],
              ),
            ),
          );
        },
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemCount: captures.length + 1,
      ),
    );
  }
}

String _formatChatMessageTime(DateTime date) {
  final local = date.toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

class _MySkyHeader extends StatelessWidget {
  const _MySkyHeader();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<_AuthSessionSnapshot>(
      valueListenable: _authSession,
      builder: (context, auth, _) {
        return ValueListenableBuilder<app_data.AppState>(
          valueListenable: _appState,
          builder: (context, appState, _) {
            final visibleState =
                auth.isSignedIn ? appState : app_data.AppState.empty();
            final displayName = auth.displayName ?? '하늘';
            final captures = _visibleDomainCaptures(visibleState);
            final firstCaptureDate = captures.isEmpty
                ? null
                : captures
                    .map((capture) => capture.capturedAt)
                    .reduce((a, b) => a.isBefore(b) ? a : b);
            final subtitle = auth.isSignedIn
                ? firstCaptureDate == null
                    ? '아직 담은 하늘이 없어요'
                    : '구름 수집가 · ${firstCaptureDate.year}년 ${firstCaptureDate.month}월부터'
                : '로그인하면 나만의 하늘 기록이 열려요';

            return Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(
                  CloudLayout.screenPadding, 20, CloudLayout.screenPadding, 26),
              decoration:
                  const BoxDecoration(gradient: CloudGradients.skyHeader),
              child: SafeArea(
                bottom: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                        maxWidth: CloudLayout.maxContentWidth),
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
                          displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    color: CloudColors.textPrimary,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0,
                                  ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          subtitle,
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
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
          },
        );
      },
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

class _MyStatsRow extends StatefulWidget {
  const _MyStatsRow();

  @override
  State<_MyStatsRow> createState() => _MyStatsRowState();
}

class _MyStatsRowState extends State<_MyStatsRow> {
  int? _friendCount;
  bool _loadingFriendCount = false;

  @override
  void initState() {
    super.initState();
    _loadFriendCount();
  }

  Future<void> _loadFriendCount() async {
    if (_loadingFriendCount) {
      return;
    }
    final userId = _currentUserId;
    final repository = _remoteFriendRepository();
    if (userId == null || repository == null) {
      if (!mounted) {
        return;
      }
      setState(() {
        _friendCount = 0;
        _loadingFriendCount = false;
      });
      return;
    }

    setState(() => _loadingFriendCount = true);
    try {
      final dashboard = await repository.fetchDashboard(
        userId: userId,
        displayName: _currentDisplayName(),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _friendCount = dashboard.friends.length;
        _loadingFriendCount = false;
      });
    } catch (error, stackTrace) {
      debugPrint('Friend count fetch failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) {
        return;
      }
      setState(() {
        _friendCount = null;
        _loadingFriendCount = false;
      });
    }
  }

  Future<void> _openFriends() async {
    await Navigator.of(context).push(
      _softPageRoute(const FriendsScreen()),
    );
    if (!mounted) {
      return;
    }
    unawaited(_loadFriendCount());
  }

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
            Expanded(
              child: _MyStatCard(
                value: _loadingFriendCount
                    ? '-'
                    : _friendCount == null
                        ? '-'
                        : '$_friendCount',
                label: '하늘 친구',
                onTap: _openFriends,
              ),
            ),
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
    this.onTap,
  });

  final String value;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(CloudRadius.card);
    final child = Container(
      height: 82,
      decoration: BoxDecoration(
        color: CloudColors.surface,
        borderRadius: radius,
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

    if (onTap == null) {
      return child;
    }

    return Material(
      color: Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: child,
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
        final hasUnseenBadges = appState.unseenBadgeIds.isNotEmpty;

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
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            '업적 · $earnedCount개 획득',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                Theme.of(context).textTheme.bodyLarge?.copyWith(
                                      color: CloudColors.textPrimary,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0,
                                    ),
                          ),
                        ),
                        if (hasUnseenBadges)
                          const Padding(
                            padding: EdgeInsets.only(left: 7),
                            child: _MainNavFreshDot(),
                          ),
                      ],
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
        final monthCaptures = Map<DateTime, List<_CalendarSkyData>>.fromEntries(
          visibleCaptures.entries.where(
            (entry) =>
                entry.key.year == _visibleMonth.year &&
                entry.key.month == _visibleMonth.month,
          ),
        );
        final monthCaptureCount = monthCaptures.values.fold<int>(
          0,
          (sum, captures) => sum + captures.length,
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
                monthCaptures.isEmpty
                    ? '아직 이 달에 담은 하늘이 없어요'
                    : '${monthCaptures.length}일에 $monthCaptureCount장의 하늘을 담았어요 · 날짜를 눌러보세요',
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
  final Map<DateTime, List<_CalendarSkyData>> capturedDays;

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
            final captures = date == null ? null : capturedDays[date];
            final isSelected = date == _todayDate();

            return _CalendarDayCell(
              day: date == null ? null : day,
              captures: captures,
              selected: isSelected,
              onTap: captures == null || captures.isEmpty
                  ? null
                  : () => _showSkyDayDetail(context, date!, captures),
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
    required this.captures,
    required this.selected,
    required this.onTap,
  });

  final int? day;
  final List<_CalendarSkyData>? captures;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final data = captures == null || captures!.isEmpty
        ? null
        : _representativeCalendarSkyData(captures!);
    final captureCount = captures?.length ?? 0;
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
                ? data.color.withValues(alpha: 0.24)
                : CloudColors.surfaceWarm.withValues(alpha: 0.38),
            borderRadius: BorderRadius.circular(CloudRadius.tile),
            border: selected
                ? Border.all(color: CloudColors.accent, width: 2)
                : Border.all(
                    color: Colors.white.withValues(alpha: hasPhoto ? 0.46 : 0),
                  ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Align(
                alignment: Alignment.bottomRight,
                child: Text(
                  day == null ? '' : '$day',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: hasPhoto ? Colors.white : CloudColors.textMuted,
                        fontSize: 9,
                        fontWeight:
                            hasPhoto ? FontWeight.w700 : FontWeight.w400,
                      ),
                ),
              ),
              if (captureCount > 1)
                Align(
                  alignment: Alignment.topRight,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.86),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '+${captureCount - 1}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: CloudColors.accent,
                            fontSize: 8,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0,
                          ),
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

void _showSkyDayDetail(
  BuildContext context,
  DateTime date,
  List<_CalendarSkyData> captures,
) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (context) => _SkyDayDetailSheet(date: date, captures: captures),
  );
}

class _SkyDayDetailSheet extends StatelessWidget {
  const _SkyDayDetailSheet({
    required this.date,
    required this.captures,
  });

  final DateTime date;
  final List<_CalendarSkyData> captures;

  @override
  Widget build(BuildContext context) {
    final dayCaptures = _sortedCalendarSkyData(captures);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 26),
      decoration: const BoxDecoration(
        color: CloudColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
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
              if (dayCaptures.length > 1) ...[
                const SizedBox(height: 6),
                Text(
                  '${dayCaptures.length}장의 하늘을 담았어요',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: CloudColors.textSecondary,
                        fontSize: 12,
                        letterSpacing: 0,
                      ),
                ),
              ],
              const SizedBox(height: 12),
              for (var index = 0; index < dayCaptures.length; index++) ...[
                _SkyDayCaptureDetail(data: dayCaptures[index]),
                if (index != dayCaptures.length - 1) ...[
                  const SizedBox(height: 16),
                  Divider(
                    color: CloudColors.lockBorder.withValues(alpha: 0.44),
                    height: 1,
                  ),
                  const SizedBox(height: 16),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SkyDayCaptureDetail extends StatelessWidget {
  const _SkyDayCaptureDetail({required this.data});

  final _CalendarSkyData data;

  @override
  Widget build(BuildContext context) {
    final fallback = CustomPaint(
      painter: _FeedCloudPainter(
        accentColor: data.color,
        drawingType: data.drawingType,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: _SkyPhotoImage(
              source: data.photoDataUrl,
              fit: BoxFit.cover,
              fallback: fallback,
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
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _MiniScorePill(label: '구도', score: data.scoreDetail.composition),
            _MiniScorePill(label: '색감', score: data.scoreDetail.color),
            _MiniScorePill(label: '선명도', score: data.scoreDetail.sharpness),
          ],
        ),
      ],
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
    required this.capturedAt,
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
  final DateTime capturedAt;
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
        final visibleState = _isSignedIn ? appState : app_data.AppState.empty();
        final latest = _latestCaptureEntry(visibleState);
        final latestCapture = _latestVisiblePhotoCapture(visibleState);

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
                if (latestCapture != null) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _openFeedComposeSheet(
                        context,
                        initialCapture: latestCapture,
                      ),
                      icon: const Icon(Icons.ios_share_rounded),
                      label: const Text('피드에 공유하기'),
                    ),
                  ),
                ],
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
      child: _SkyPhotoImage(
        source: photoDataUrl,
        fit: BoxFit.cover,
        fallback: fallback,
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
                  '하늘을 담으면 특별한 발견 소식이 이곳에 표시돼요.',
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
    return ValueListenableBuilder<app_data.AppState>(
      valueListenable: _appState,
      builder: (context, appState, _) {
        final captureCount = _capturedSkyCount(appState);
        final regionCount = _capturedRegionCount(appState);
        final mapValue = regionCount == 0 ? '기록 없음' : '$regionCount곳 기록';
        final timelapseValue = captureCount == 0 ? '준비 중' : '$captureCount장 기록';

        return Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _ShortcutTile(
                    icon: Icons.map_rounded,
                    title: '하늘 지도',
                    value: mapValue,
                    color: HomeScreen._blue,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: _DynamicPhotoScoreTile(),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _ShortcutTile(
                    icon: Icons.movie_creation_rounded,
                    title: '타임랩스',
                    value: timelapseValue,
                    color: HomeScreen._mint,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: _DynamicAiExplanationTile(),
                ),
              ],
            ),
          ],
        );
      },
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
        final hasScore = score != null && score.total > 0;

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
              if (hasScore)
                Wrap(
                  spacing: 5,
                  runSpacing: 5,
                  children: [
                    _MiniScorePill(label: '구도', score: score.composition),
                    _MiniScorePill(label: '색감', score: score.color),
                    _MiniScorePill(label: '선명도', score: score.sharpness),
                  ],
                )
              else
                const Text(
                  '촬영 후 점수가 표시돼요',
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
                      confidence == null ? 'AI 설명' : 'AI 분석 · $confidence',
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
        final visibleState = _isSignedIn ? appState : app_data.AppState.empty();
        final sections = _buildAtlasSections(visibleState);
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

Set<CloudType> _unseenCloudTypesForState(app_data.AppState state) {
  final types = <CloudType>{};
  for (final name in state.unseenCloudTypeNames) {
    try {
      types.add(CloudType.values.byName(name));
    } on ArgumentError {
      continue;
    }
  }
  return types;
}

_AtlasSectionData _sectionWithCapturedItems(
  _AtlasSectionData section,
  Set<CloudType> capturedTypes,
) {
  final items = [
    for (final item in section.items)
      _AtlasItemData(
        cloudType: item.cloudType,
        icon: item.icon,
        color: capturedTypes.contains(item.cloudType)
            ? _atlasColorFor(item.cloudType)
            : HomeScreen._locked,
        drawingType: item.drawingType,
        collected: capturedTypes.contains(item.cloudType),
      ),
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
    required this.items,
    this.count = '0 / 0',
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
    required this.description,
  });

  final String koreanName;
  final CloudDexCategory category;
  final String imagePath;
  final String label;
  final String description;
}

final Map<CloudType, CloudDexInfo> cloudDexInfoByType = {
  for (final entry in app_data.cloudDexCatalog)
    CloudType.values.byName(entry.type.name): CloudDexInfo(
      koreanName: entry.koreanName,
      category: CloudDexCategory.values.byName(entry.category.name),
      imagePath: entry.imagePath,
      label: entry.label,
      description: entry.description,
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
    return ValueListenableBuilder<app_data.AppState>(
      valueListenable: _appState,
      builder: (context, appState, _) {
        final visibleState = _isSignedIn ? appState : app_data.AppState.empty();
        final achievements = _buildAchievementData(visibleState);
        final earnedBadges = achievements
            .where((achievement) => achievement.earned)
            .take(3)
            .toList(growable: false);
        final lockedBadges = achievements
            .where((achievement) => !achievement.earned)
            .take(3 - earnedBadges.length)
            .toList(growable: false);
        final previewBadges = [...earnedBadges, ...lockedBadges];
        final earnedCount =
            achievements.where((achievement) => achievement.earned).length;

        return _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _PanelHeader(
                title: '최근 뱃지',
                trailing: '$earnedCount개 획득',
                icon: Icons.emoji_events_rounded,
                color: HomeScreen._amber,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  for (var i = 0; i < previewBadges.length; i++) ...[
                    Expanded(
                      child: _BadgeTile(
                        icon: previewBadges[i].icon,
                        title: previewBadges[i].title,
                        color: previewBadges[i].color,
                        earned: previewBadges[i].earned,
                        assetName: previewBadges[i].assetName,
                      ),
                    ),
                    if (i != previewBadges.length - 1)
                      const SizedBox(width: 10),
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
        _openMainTab(context, _MainTab.feed);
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

enum _FeedScope {
  all,
  friends,
}

class _SkyFeedScreenState extends State<SkyFeedScreen> {
  static final _baseItems =
      _demoModeEnabled ? _demoFeedItems() : const <_FeedItemData>[];

  List<_FeedItemData> _remoteItems = const [];
  Set<String> _friendUserIds = const {};
  _FeedScope _feedScope = _FeedScope.all;
  bool _loadingRemoteFeed = true;
  bool _loadingFriendFeed = false;
  bool _remoteFeedFailed = false;
  bool _remoteFeedAvailable = false;
  bool _friendFeedFailed = false;

  late final Map<String, bool> _likedById = {
    for (final item in _baseItems) item.id: item.likedByMe,
  };
  late final Map<String, int> _likeCounts = {
    for (final item in _baseItems) item.id: item.likeCount,
  };
  final Set<String> _pulsingLikes = <String>{};
  final Set<String> _syncingLikeIds = <String>{};

  @override
  void initState() {
    super.initState();
    _feedRefreshSignal.addListener(_handleFeedRefreshSignal);
    _loadRemoteFeed();
    _loadFriendFeedScope();
  }

  @override
  void dispose() {
    _feedRefreshSignal.removeListener(_handleFeedRefreshSignal);
    super.dispose();
  }

  void _handleFeedRefreshSignal() {
    _loadRemoteFeed();
  }

  Future<void> _refreshFeed() async {
    await Future.wait([
      _loadRemoteFeed(),
      _loadFriendFeedScope(),
    ]);
  }

  void _selectFeedScope(_FeedScope scope) {
    if (_feedScope == scope) {
      return;
    }
    setState(() {
      _feedScope = scope;
    });
    if (scope == _FeedScope.friends && _isSignedIn) {
      unawaited(_loadFriendFeedScope());
    }
  }

  Future<void> _loadRemoteFeed() async {
    final repository = _remoteFeedRepository();
    if (repository == null) {
      if (!mounted) {
        return;
      }
      setState(() {
        _remoteItems = const [];
        _loadingRemoteFeed = false;
        _remoteFeedFailed = false;
        _remoteFeedAvailable = false;
      });
      return;
    }

    setState(() {
      _loadingRemoteFeed = true;
      _remoteFeedFailed = false;
    });

    try {
      final posts = await repository.fetchPublicFeed(
        feedDate: _todayFeedDate(),
      );
      var likeStates = const <String, app_data.FeedPostLikeState>{};
      var commentCounts = const <String, int>{};
      final postIds = [for (final post in posts) post.id];
      try {
        likeStates = await repository.fetchFeedPostLikeStates(
          postIds: postIds,
          userId: _currentUserId ?? '',
        );
      } catch (error, stackTrace) {
        debugPrint('Supabase feed like fetch failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
      try {
        commentCounts = await repository.fetchFeedCommentCounts(
          postIds: postIds,
        );
      } catch (error, stackTrace) {
        debugPrint('Supabase feed comment count fetch failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
      final items = [
        for (final post in posts)
          _feedItemFromRemotePost(
            post,
            imageUrl: post.imagePath.isEmpty
                ? null
                : repository.publicImageUrl(post.imagePath),
            likeState: likeStates[post.id],
            commentCount: commentCounts[post.id] ?? 0,
          ),
      ];
      if (!mounted) {
        return;
      }
      setState(() {
        for (final item in items) {
          _likedById.remove(item.id);
          _likeCounts.remove(item.id);
        }
        _remoteItems = items;
        _loadingRemoteFeed = false;
        _remoteFeedAvailable = true;
      });
      unawaited(
        _applyFeedAchievementProgress(
          posts: _feedAchievementPostsFromItems(items),
        ),
      );
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _remoteItems = const [];
        _loadingRemoteFeed = false;
        _remoteFeedFailed = true;
        _remoteFeedAvailable = false;
      });
    }
  }

  Future<void> _loadFriendFeedScope() async {
    final repository = _remoteFriendRepository();
    final userId = _currentUserId;
    if (repository == null || userId == null) {
      if (!mounted) {
        return;
      }
      setState(() {
        _friendUserIds = const {};
        _loadingFriendFeed = false;
        _friendFeedFailed = false;
      });
      return;
    }

    setState(() {
      _loadingFriendFeed = true;
      _friendFeedFailed = false;
    });

    try {
      final dashboard = await repository.fetchDashboard(
        userId: userId,
        displayName: _currentDisplayName(),
      );
      final friendUserIds = {
        for (final item in dashboard.friends)
          if (item.profile.userId.isNotEmpty && item.profile.userId != userId)
            item.profile.userId,
      };
      if (!mounted) {
        return;
      }
      setState(() {
        _friendUserIds = friendUserIds;
        _loadingFriendFeed = false;
        _friendFeedFailed = false;
      });
      unawaited(_applyFriendAchievementProgress(dashboard.friends.length));
    } catch (error, stackTrace) {
      debugPrint('Supabase friend feed scope fetch failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) {
        return;
      }
      setState(() {
        _friendUserIds = const {};
        _loadingFriendFeed = false;
        _friendFeedFailed = true;
      });
    }
  }

  Future<void> _toggleLike(_FeedItemData item) async {
    if (_syncingLikeIds.contains(item.id)) {
      return;
    }
    final userId = _currentUserId;
    if (userId == null) {
      _openAuthScreen(context);
      return;
    }
    HapticFeedback.lightImpact();
    final previousLiked = _likedById[item.id] ?? item.likedByMe;
    final previousCount = _likeCounts[item.id] ?? item.likeCount;
    final nextLiked = !previousLiked;
    final nextCount = previousCount + (nextLiked ? 1 : -1);
    final repository = _remoteFeedRepository();
    final syncRemote = repository != null && _remoteFeedAvailable;

    setState(() {
      _likedById[item.id] = nextLiked;
      _likeCounts[item.id] = nextCount < 0 ? 0 : nextCount;
      _pulsingLikes.add(item.id);
      if (syncRemote) {
        _syncingLikeIds.add(item.id);
      }
    });

    Future<void>.delayed(const Duration(milliseconds: 250), () {
      if (!mounted) {
        return;
      }
      setState(() {
        _pulsingLikes.remove(item.id);
      });
    });

    if (repository == null || !_remoteFeedAvailable) {
      unawaited(
        _applyFeedAchievementProgress(
          firstLike: nextLiked && !previousLiked && item.ownerId != userId,
          posts: _currentFeedAchievementPosts(),
        ),
      );
      return;
    }

    try {
      final likeState = await repository.setFeedPostLiked(
        postId: item.id,
        userId: userId,
        liked: nextLiked,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _likedById[item.id] = likeState.likedByMe;
        _likeCounts[item.id] = likeState.likeCount;
      });
      unawaited(
        _applyFeedAchievementProgress(
          firstLike:
              likeState.likedByMe && !previousLiked && item.ownerId != userId,
          posts: _currentFeedAchievementPosts(),
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('Supabase feed like sync failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) {
        return;
      }
      setState(() {
        _likedById[item.id] = previousLiked;
        _likeCounts[item.id] = previousCount;
      });
      _showFeedLikeFailedNotice(context);
    } finally {
      if (mounted) {
        setState(() {
          _syncingLikeIds.remove(item.id);
        });
      }
    }
  }

  List<app_data.FeedAchievementPost> _currentFeedAchievementPosts() {
    final items = _feedItemsForState(
      appState: _appState.value,
      remoteItems: _remoteItems,
      includeLocalItems: _isSignedIn && !_remoteFeedAvailable,
    );
    return _feedAchievementPostsFromItems(items, likeCounts: _likeCounts);
  }

  void _openCommentsSheet(_FeedItemData item) {
    final repository = _remoteFeedRepository();
    if (repository == null || !_remoteFeedAvailable) {
      _showFeedCommentUnavailableNotice(context);
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final bottomInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
        return AnimatedPadding(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: EdgeInsets.only(bottom: bottomInset),
          child: DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.72,
            minChildSize: 0.34,
            maxChildSize: 0.88,
            builder: (context, scrollController) {
              return _FeedCommentsSheet(
                repository: repository,
                item: item,
                scrollController: scrollController,
                currentUserId: _currentUserId,
                authorName: _currentDisplayName(),
                onChanged: _loadRemoteFeed,
              );
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<app_data.AppState>(
      valueListenable: _appState,
      builder: (context, appState, _) {
        final signedIn = _isSignedIn;
        final allItems = _feedItemsForState(
          appState: appState,
          remoteItems: _remoteItems,
          includeLocalItems: signedIn && !_remoteFeedAvailable,
        );
        final visibleItems = _feedItemsForScope(
          items: allItems,
          scope: _feedScope,
          friendUserIds: signedIn ? _friendUserIds : const {},
        );
        final loadingVisibleFeed = _loadingRemoteFeed ||
            (_feedScope == _FeedScope.friends && _loadingFriendFeed);
        final latestCapture =
            signedIn ? _latestTodayShareablePhotoCapture(appState) : null;
        final currentUserFeedItem = _currentUserFeedItem(allItems);
        final showFeedComposeEntry = !_loadingRemoteFeed &&
            _feedScope == _FeedScope.all &&
            signedIn &&
            allItems.isNotEmpty &&
            currentUserFeedItem == null &&
            latestCapture != null;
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
                        totalCount: visibleItems.length,
                        scope: _feedScope,
                      ),
                    ),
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
                            child: _FeedScopeTabs(
                              selectedScope: _feedScope,
                              onSelected: _selectFeedScope,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (showFeedComposeEntry)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            CloudLayout.screenPadding,
                            12,
                            CloudLayout.screenPadding,
                            0,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                  maxWidth: CloudLayout.maxContentWidth),
                              child: _FeedComposeEntryButton(
                                onTap: () => _openFeedComposeSheet(
                                  context,
                                  initialCapture: latestCapture,
                                  onShared: _loadRemoteFeed,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (loadingVisibleFeed)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                              CloudLayout.screenPadding,
                              CloudLayout.pageTopGap,
                              CloudLayout.screenPadding,
                              CloudLayout.bottomNavClearance),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                  maxWidth: CloudLayout.maxContentWidth),
                              child: const _FeedLoadingState(),
                            ),
                          ),
                        ),
                      )
                    else if (visibleItems.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                              CloudLayout.screenPadding,
                              CloudLayout.pageTopGap,
                              CloudLayout.screenPadding,
                              CloudLayout.bottomNavClearance),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                  maxWidth: CloudLayout.maxContentWidth),
                              child: _FeedEmptyState(
                                latestCapture: _feedScope == _FeedScope.all
                                    ? latestCapture
                                    : null,
                                scope: _feedScope,
                                signedIn: signedIn,
                                hasFriends: _friendUserIds.isNotEmpty,
                                remoteFeedFailed: _remoteFeedFailed,
                                friendFeedFailed: _friendFeedFailed,
                                onShared: _loadRemoteFeed,
                                onLogin: () => _openAuthScreen(context),
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                            CloudLayout.screenPadding,
                            showFeedComposeEntry ? 12.0 : 12.0,
                            CloudLayout.screenPadding,
                            CloudLayout.bottomNavClearance),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final item = visibleItems[index];
                              return Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                      maxWidth: CloudLayout.maxContentWidth),
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      bottom: index == visibleItems.length - 1
                                          ? 0
                                          : 16,
                                    ),
                                    child: _FeedPostCard(
                                      item: item,
                                      liked:
                                          _likedById[item.id] ?? item.likedByMe,
                                      likeCount: _likeCounts[item.id] ??
                                          item.likeCount,
                                      pulsing: _pulsingLikes.contains(item.id),
                                      onLike: () {
                                        _toggleLike(item);
                                      },
                                      onComment: () {
                                        _openCommentsSheet(item);
                                      },
                                      onEdit: item.ownerId == _currentUserId
                                          ? () => _openFeedComposeSheet(
                                                context,
                                                initialCapture:
                                                    _captureForFeedItem(
                                                  appState,
                                                  item,
                                                ),
                                                editingItem: item,
                                                initialCaption: item.caption,
                                                editing: true,
                                                onShared: _loadRemoteFeed,
                                              )
                                          : null,
                                    ),
                                  ),
                                ),
                              );
                            },
                            childCount: visibleItems.length,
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

List<_FeedItemData> _feedItemsForState({
  required app_data.AppState appState,
  required List<_FeedItemData> remoteItems,
  required bool includeLocalItems,
}) {
  final items = <_FeedItemData>[];
  final ownerIds = <String>{};

  if (includeLocalItems) {
    for (final item in _localFeedItemsForState(appState)) {
      if (ownerIds.add(item.ownerId)) {
        items.add(item);
      }
    }
  }

  for (final item in remoteItems) {
    if (ownerIds.add(item.ownerId)) {
      items.add(item);
    }
  }

  if (_demoModeEnabled) {
    for (final item in _SkyFeedScreenState._baseItems) {
      if (ownerIds.add(item.ownerId)) {
        items.add(item);
      }
    }
  }
  return items;
}

List<_FeedItemData> _feedItemsForScope({
  required List<_FeedItemData> items,
  required _FeedScope scope,
  required Set<String> friendUserIds,
}) {
  return switch (scope) {
    _FeedScope.all => items,
    _FeedScope.friends => [
        for (final item in items)
          if (friendUserIds.contains(item.ownerId)) item,
      ],
  };
}

List<app_data.FeedAchievementPost> _feedAchievementPostsFromItems(
  Iterable<_FeedItemData> items, {
  Map<String, int> likeCounts = const <String, int>{},
}) {
  return [
    for (final item in items)
      app_data.FeedAchievementPost(
        ownerId: item.ownerId,
        feedDate: item.feedDate,
        likeCount: likeCounts[item.id] ?? item.likeCount,
        scoreTotal: item.scoreTotal,
      ),
  ];
}

List<_FeedItemData> _localFeedItemsForState(app_data.AppState state) {
  final capturesById = {
    for (final capture in _visibleDomainCaptures(state)) capture.id: capture,
  };
  final items = <_FeedItemData>[];
  for (final post in _visibleSharedFeedPosts(state)) {
    final capture = capturesById[post.sourceCaptureId];
    if (capture == null) {
      continue;
    }
    items.add(_feedItemFromLocalPost(post, capture));
  }
  return items;
}

_FeedItemData _feedItemFromLocalPost(
  app_data.FeedPost post,
  app_data.SkyCapture capture,
) {
  final cloudType = _legacyCloudType(capture.cloudType);
  final typeInfo = cloudDexInfoByType[cloudType];
  final region = _regionNameForLocation(capture.locationLabel);

  return _FeedItemData(
    id: post.id,
    ownerId: post.ownerId,
    sourceCaptureId: post.sourceCaptureId,
    cloudName: capture.cloudName,
    category: typeInfo == null ? '오늘의 하늘' : _categoryFeedLabel(typeInfo),
    authorName: post.authorName,
    authorRegion: region,
    mood: '사진 점수 ${capture.score.total}',
    caption: post.caption,
    likeCount: post.likeCount,
    likedByMe: post.likedByMe,
    commentCount: 0,
    feedDate: post.feedDate,
    scoreTotal: capture.score.total,
    timeOfDay: _feedTimeOfDay(post.createdAt),
    createdAt: _relativeFeedTime(post.createdAt),
    color: _legacyColorForCloudType(cloudType),
    drawingType: _legacyDrawingForCloudType(cloudType),
    photoDataUrl: capture.photoDataUrl,
    cropX: post.cropX,
    cropY: post.cropY,
  );
}

_FeedItemData _feedItemFromRemotePost(
  app_data.RemoteFeedPost post, {
  required String? imageUrl,
  app_data.FeedPostLikeState? likeState,
  int commentCount = 0,
}) {
  final cloudType = _cloudTypeFromRemote(post.cloudType);
  final typeInfo = cloudType == null ? null : cloudDexInfoByType[cloudType];
  final color = cloudType == null
      ? CloudColors.accent
      : _legacyColorForCloudType(cloudType);
  final drawingType = cloudType == null
      ? _DexDrawingType.cumulus
      : _legacyDrawingForCloudType(cloudType);
  final region = post.locationLabel == null || post.locationLabel!.isEmpty
      ? '위치 미공개'
      : _regionNameForLocation(post.locationLabel!);

  return _FeedItemData(
    id: post.id,
    ownerId: post.userId,
    sourceCaptureId: post.sourceCaptureId,
    cloudName: post.cloudName ?? '오늘의 하늘',
    category: typeInfo == null ? '오늘의 하늘' : _categoryFeedLabel(typeInfo),
    authorName: post.authorName,
    authorRegion: region,
    mood: post.scoreTotal == null ? '오늘의 하늘' : '사진 점수 ${post.scoreTotal}',
    caption: post.caption,
    likeCount: likeState?.likeCount ?? post.likeCount,
    likedByMe: likeState?.likedByMe ?? post.likedByMe,
    commentCount: commentCount,
    feedDate: post.feedDate,
    scoreTotal: post.scoreTotal,
    timeOfDay: _feedTimeOfDay(post.createdAt),
    createdAt: _relativeFeedTime(post.createdAt),
    color: color,
    drawingType: drawingType,
    photoDataUrl: imageUrl,
    cropX: post.cropX,
    cropY: post.cropY,
  );
}

CloudType? _cloudTypeFromRemote(String? value) {
  final remoteValue = value?.trim();
  if (remoteValue == null || remoteValue.isEmpty) {
    return null;
  }

  for (final type in CloudType.values) {
    if (type.name == remoteValue || _snakeCase(type.name) == remoteValue) {
      return type;
    }
  }
  return null;
}

String _snakeCase(String value) {
  return value.replaceAllMapped(
    RegExp('[A-Z]'),
    (match) => '_${match.group(0)!.toLowerCase()}',
  );
}

List<_FeedItemData> _demoFeedItems() {
  return [
    for (final item in app_data.demoFeedPosts)
      _FeedItemData(
        id: item.id,
        ownerId: 'demo-${item.id}',
        sourceCaptureId: null,
        cloudName: item.cloudName,
        category: item.category,
        authorName: item.authorName,
        authorRegion: item.authorRegion,
        mood: item.mood,
        caption: item.caption,
        likeCount: item.likeCount,
        likedByMe: item.likedByMe,
        commentCount: 0,
        feedDate: _todayFeedDate(),
        scoreTotal: null,
        timeOfDay: item.timeOfDay,
        createdAt: item.createdAt,
        color: _demoStyleColor(item.styleKey),
        drawingType: _demoStyleDrawingType(item.styleKey),
        cropX: 0,
        cropY: 0,
      ),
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

String _feedTimeOfDay(DateTime date) {
  final hour = date.toLocal().hour;
  if (hour >= 17 || hour <= 5) {
    return 'sunset';
  }
  return 'day';
}

String _relativeFeedTime(DateTime date) {
  final localDate = date.toLocal();
  final difference = DateTime.now().difference(localDate);
  if (difference.isNegative || difference.inMinutes < 1) {
    return '방금 전';
  }
  if (difference.inHours < 1) {
    return '${difference.inMinutes}분 전';
  }
  if (difference.inDays < 1) {
    return '${difference.inHours}시간 전';
  }
  return '${localDate.month}월 ${localDate.day}일';
}

class _FeedItemData {
  const _FeedItemData({
    required this.id,
    required this.ownerId,
    required this.sourceCaptureId,
    required this.cloudName,
    required this.category,
    required this.authorName,
    required this.authorRegion,
    required this.mood,
    required this.caption,
    required this.likeCount,
    required this.likedByMe,
    required this.commentCount,
    required this.feedDate,
    required this.scoreTotal,
    required this.timeOfDay,
    required this.createdAt,
    required this.color,
    required this.drawingType,
    required this.cropX,
    required this.cropY,
    this.photoDataUrl,
  });

  final String id;
  final String ownerId;
  final String? sourceCaptureId;
  final String cloudName;
  final String category;
  final String authorName;
  final String authorRegion;
  final String mood;
  final String caption;
  final int likeCount;
  final bool likedByMe;
  final int commentCount;
  final DateTime feedDate;
  final int? scoreTotal;
  final String timeOfDay;
  final String createdAt;
  final Color color;
  final _DexDrawingType drawingType;
  final double cropX;
  final double cropY;
  final String? photoDataUrl;
}

class _FeedHeader extends StatelessWidget {
  const _FeedHeader({
    required this.totalCount,
    required this.scope,
  });

  final int totalCount;
  final _FeedScope scope;

  @override
  Widget build(BuildContext context) {
    final summary = switch (scope) {
      _FeedScope.all =>
        totalCount == 0 ? '아직 공유된 하늘이 없어요' : '오늘 $totalCount개의 하늘이 공유됐어요',
      _FeedScope.friends =>
        totalCount == 0 ? '친구가 공유한 하늘을 기다리고 있어요' : '친구 $totalCount명의 하늘이 공유됐어요',
    };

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
                          summary,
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

class _FeedScopeTabs extends StatelessWidget {
  const _FeedScopeTabs({
    required this.selectedScope,
    required this.onSelected,
  });

  final _FeedScope selectedScope;
  final ValueChanged<_FeedScope> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        boxShadow: CloudShadow.card,
      ),
      child: Row(
        children: [
          Expanded(
            child: _FeedScopeTab(
              label: '전체',
              icon: Icons.public_rounded,
              selected: selectedScope == _FeedScope.all,
              onTap: () => onSelected(_FeedScope.all),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _FeedScopeTab(
              label: '친구',
              icon: Icons.people_alt_rounded,
              selected: selectedScope == _FeedScope.friends,
              onTap: () => onSelected(_FeedScope.friends),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedScopeTab extends StatelessWidget {
  const _FeedScopeTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? CloudColors.accent : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          height: 40,
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 17,
                color: selected ? Colors.white : CloudColors.textSecondary,
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color:
                          selected ? Colors.white : CloudColors.textSecondary,
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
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

class _FeedComposeEntryButton extends StatelessWidget {
  const _FeedComposeEntryButton({
    required this.onTap,
  });

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          backgroundColor: CloudColors.accent,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        icon: const Icon(Icons.ios_share_rounded, size: 18),
        label: const Text('내 하늘 공유하기'),
      ),
    );
  }
}

class _FeedEmptyState extends StatelessWidget {
  const _FeedEmptyState({
    required this.latestCapture,
    required this.scope,
    required this.signedIn,
    required this.hasFriends,
    required this.remoteFeedFailed,
    required this.friendFeedFailed,
    required this.onShared,
    required this.onLogin,
  });

  final app_data.SkyCapture? latestCapture;
  final _FeedScope scope;
  final bool signedIn;
  final bool hasFriends;
  final bool remoteFeedFailed;
  final bool friendFeedFailed;
  final Future<void> Function() onShared;
  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    final capture = latestCapture;
    final title = switch (scope) {
      _FeedScope.all => '아직 공유한 하늘이 없어요',
      _FeedScope.friends => !signedIn
          ? '로그인이 필요해요'
          : friendFeedFailed
              ? '친구 피드를 불러오지 못했어요'
              : hasFriends
                  ? '아직 친구가 공유한 하늘이 없어요'
                  : '아직 연결된 하늘 친구가 없어요',
    };
    final message = switch (scope) {
      _FeedScope.all => remoteFeedFailed
          ? '피드를 불러오지 못했어요. 잠시 후 다시 시도해 주세요.'
          : capture == null
              ? '마음에 남은 하늘을 피드에 남겨보세요.'
              : '최근에 담은 하늘을 피드에 공유할 수 있어요.',
      _FeedScope.friends => !signedIn
          ? '로그인 후 친구들이 공유한 하늘을 모아볼 수 있어요.'
          : friendFeedFailed
              ? '친구 정보를 불러오지 못했어요. 잠시 후 다시 시도해 주세요.'
              : hasFriends
                  ? '친구들이 오늘의 하늘을 공유하면 여기에 모여요.'
                  : '마이페이지에서 친구 코드를 주고받아 하늘 친구를 맺어보세요.',
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.74),
        borderRadius: BorderRadius.circular(CloudRadius.card),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        boxShadow: CloudShadow.card,
      ),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: CloudColors.accent.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.dynamic_feed_outlined,
              color: CloudColors.accent,
              size: 26,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: CloudColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: CloudColors.textSecondary,
                  fontSize: 13,
                  height: 1.45,
                  letterSpacing: 0,
                ),
          ),
          if (scope == _FeedScope.all && capture != null) ...[
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _openFeedComposeSheet(
                  context,
                  initialCapture: capture,
                  onShared: onShared,
                ),
                icon: const Icon(Icons.ios_share_rounded),
                label: const Text('최근 하늘 피드에 공유하기'),
              ),
            ),
          ] else if (scope == _FeedScope.friends && !signedIn) ...[
            const SizedBox(height: 18),
            TextButton.icon(
              onPressed: onLogin,
              icon: const Icon(Icons.login_rounded, size: 18),
              label: const Text('로그인'),
              style: TextButton.styleFrom(
                foregroundColor: CloudColors.accent,
                textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0,
                    ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FeedLoadingState extends StatelessWidget {
  const _FeedLoadingState();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.74),
        borderRadius: BorderRadius.circular(CloudRadius.card),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        boxShadow: CloudShadow.card,
      ),
      child: Column(
        children: [
          SizedBox(
            width: 34,
            height: 34,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: CloudColors.accent.withValues(alpha: 0.72),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '오늘의 하늘을 불러오고 있어요',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: CloudColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                ),
          ),
        ],
      ),
    );
  }
}

class _FeedComposeSheet extends StatefulWidget {
  const _FeedComposeSheet({
    required this.scrollController,
    required this.captures,
    required this.initialCapture,
    required this.editingItem,
    required this.initialCaption,
    required this.editing,
    required this.onShare,
  });

  final ScrollController scrollController;
  final List<app_data.SkyCapture> captures;
  final app_data.SkyCapture? initialCapture;
  final _FeedItemData? editingItem;
  final String initialCaption;
  final bool editing;
  final Future<void> Function(
    app_data.SkyCapture? capture,
    String caption,
    double cropX,
    double cropY,
  ) onShare;

  @override
  State<_FeedComposeSheet> createState() => _FeedComposeSheetState();
}

class _FeedComposeSheetState extends State<_FeedComposeSheet> {
  app_data.SkyCapture? _selectedCapture;
  double _cropX = 0;
  double _cropY = 0;
  final TextEditingController _captionController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedCapture = widget.initialCapture;
    _captionController.text =
        widget.initialCaption.trim() == _defaultFeedCaption
            ? ''
            : widget.initialCaption;
  }

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(maxWidth: CloudLayout.maxContentWidth),
        child: Container(
          decoration: const BoxDecoration(
            color: CloudColors.background,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(CloudRadius.headerSheet),
            ),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              controller: widget.scrollController,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: CloudColors.textSecondary.withValues(
                          alpha: 0.22,
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    widget.editing ? '하늘 피드 수정' : '하늘 피드 작성',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: CloudColors.textPrimary,
                          fontSize: 28,
                          height: 1.1,
                          letterSpacing: 0,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.editing
                        ? '피드에 남길 사진과 말을 다시 정리해 주세요.'
                        : '공유할 사진을 고르고, 오늘 하늘에 남기고 싶은 말을 적어주세요.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: CloudColors.textSecondary,
                          fontSize: 13,
                          height: 1.45,
                          letterSpacing: 0,
                        ),
                  ),
                  const SizedBox(height: 18),
                  _buildPhotoSection(),
                  if (_selectedCapture != null) ...[
                    const SizedBox(height: 16),
                    _FeedCropPreview(
                      capture: _selectedCapture!,
                      cropX: _cropX,
                      cropY: _cropY,
                      onChanged: (cropX, cropY) {
                        setState(() {
                          _cropX = cropX;
                          _cropY = cropY;
                        });
                      },
                    ),
                  ],
                  const SizedBox(height: 20),
                  const _FeedComposeSectionTitle(label: '코멘트'),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _captionController,
                    maxLines: 3,
                    textInputAction: TextInputAction.newline,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: CloudColors.textPrimary,
                          fontSize: 14,
                          height: 1.45,
                          letterSpacing: 0,
                        ),
                    decoration: InputDecoration(
                      hintText: '오늘의 하늘을 보며 떠오른 말을 적어보세요.',
                      hintStyle:
                          Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: CloudColors.textSecondary.withValues(
                                  alpha: 0.74,
                                ),
                                fontSize: 13,
                                letterSpacing: 0,
                              ),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.82),
                      contentPadding: const EdgeInsets.all(16),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide(
                          color: CloudColors.textSecondary.withValues(
                            alpha: 0.14,
                          ),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide(
                          color: CloudColors.textSecondary.withValues(
                            alpha: 0.14,
                          ),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide(
                          color: CloudColors.accent.withValues(alpha: 0.55),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const _FeedComposeSectionTitle(label: '공개할 구름 분석 정보'),
                  const SizedBox(height: 10),
                  if (_selectedCapture != null)
                    _FeedComposeAnalysisCard(capture: _selectedCapture!)
                  else if (widget.editingItem != null)
                    _FeedComposeExistingAnalysisCard(
                      item: widget.editingItem!,
                    ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            foregroundColor: CloudColors.textSecondary,
                            side: BorderSide(
                              color: CloudColors.textSecondary.withValues(
                                alpha: 0.18,
                              ),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          child: const Text('취소'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => widget.onShare(
                            _selectedCapture,
                            _captionController.text,
                            _cropX,
                            _cropY,
                          ),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            backgroundColor: CloudColors.accent,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          icon: const Icon(Icons.ios_share_rounded),
                          label: Text(widget.editing ? '수정 완료' : '공유하기'),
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
    );
  }

  Widget _buildPhotoSection() {
    final editingItem = widget.editingItem;
    if (widget.editing && editingItem != null) {
      if (widget.captures.isEmpty) {
        return const SizedBox.shrink();
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _FeedComposeSectionTitle(label: '새 사진으로 교체'),
          const SizedBox(height: 10),
          _buildCapturePicker(),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _FeedComposeSectionTitle(label: '업로드할 사진'),
        const SizedBox(height: 10),
        _buildCapturePicker(),
      ],
    );
  }

  Widget _buildCapturePicker() {
    return SizedBox(
      height: 156,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: widget.captures.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final capture = widget.captures[index];
          return _FeedComposeCaptureOption(
            capture: capture,
            selected: _selectedCapture?.id == capture.id,
            onTap: () {
              setState(() {
                if (_selectedCapture?.id != capture.id) {
                  _cropX = 0;
                  _cropY = 0;
                }
                _selectedCapture = capture;
              });
            },
          );
        },
      ),
    );
  }
}

class _FeedComposeSectionTitle extends StatelessWidget {
  const _FeedComposeSectionTitle({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: CloudColors.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w800,
            letterSpacing: 0,
          ),
    );
  }
}

class _FeedComposeCaptureOption extends StatelessWidget {
  const _FeedComposeCaptureOption({
    required this.capture,
    required this.selected,
    required this.onTap,
  });

  final app_data.SkyCapture capture;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final imageUrl = capture.photoDataUrl;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 125,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: selected
                ? CloudColors.accent.withValues(alpha: 0.16)
                : Colors.white.withValues(alpha: 0.62),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected
                  ? CloudColors.accent
                  : Colors.white.withValues(alpha: 0.92),
              width: selected ? 2 : 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: _SkyPhotoImage(
              source: imageUrl,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
              fallback: const ColoredBox(color: Color(0xFFE6EEF5)),
            ),
          ),
        ),
      ),
    );
  }
}

class _FeedCropPreview extends StatelessWidget {
  const _FeedCropPreview({
    required this.capture,
    required this.cropX,
    required this.cropY,
    required this.onChanged,
  });

  final app_data.SkyCapture capture;
  final double cropX;
  final double cropY;
  final void Function(double cropX, double cropY) onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _FeedComposeSectionTitle(label: '피드 미리보기'),
        const SizedBox(height: 10),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240),
            child: GestureDetector(
              onPanUpdate: (details) {
                onChanged(
                  _normalizedCropValue(cropX - details.delta.dx / 96),
                  _normalizedCropValue(cropY - details.delta.dy / 128),
                );
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: AspectRatio(
                  aspectRatio: _feedImageAspectRatio,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _SkyPhotoImage(
                        source: capture.photoDataUrl,
                        fit: BoxFit.cover,
                        alignment: _feedCropAlignment(cropX, cropY),
                        filterQuality: FilterQuality.medium,
                        fallback: const ColoredBox(color: Color(0xFFE6EEF5)),
                      ),
                      Positioned(
                        left: 12,
                        bottom: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.82),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            capture.cloudName,
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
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
            ),
          ),
        ),
      ],
    );
  }
}

class _FeedComposeAnalysisCard extends StatelessWidget {
  const _FeedComposeAnalysisCard({required this.capture});

  final app_data.SkyCapture capture;

  @override
  Widget build(BuildContext context) {
    final cloudType = _legacyCloudType(capture.cloudType);
    final typeInfo = cloudDexInfoByType[cloudType];
    final category = typeInfo == null ? '오늘의 하늘' : _categoryFeedLabel(typeInfo);
    final confidence = (capture.confidence * 100).round();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _legacyColorForCloudType(cloudType).withValues(
                    alpha: 0.2,
                  ),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.cloud_rounded,
                  color: _legacyColorForCloudType(cloudType),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      capture.cloudName,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: CloudColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$category · ${capture.locationLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: CloudColors.textSecondary,
                            fontSize: 12,
                            letterSpacing: 0,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _FeedComposeInfoChip(
                icon: Icons.auto_awesome_rounded,
                label: '확신도 $confidence%',
              ),
              _FeedComposeInfoChip(
                icon: Icons.stars_rounded,
                label: '사진 점수 ${capture.score.total}',
              ),
              if (capture.similarShape != null)
                _FeedComposeInfoChip(
                  icon: Icons.favorite_rounded,
                  label: '${capture.similarShape} 닮음',
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeedComposeExistingAnalysisCard extends StatelessWidget {
  const _FeedComposeExistingAnalysisCard({required this.item});

  final _FeedItemData item;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: item.color.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.cloud_rounded,
                  color: item.color,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.cloudName,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: CloudColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${item.category} / ${item.authorRegion}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: CloudColors.textSecondary,
                            fontSize: 12,
                            letterSpacing: 0,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _FeedComposeInfoChip(
                icon: Icons.auto_awesome_rounded,
                label: item.category,
              ),
              _FeedComposeInfoChip(
                icon: Icons.stars_rounded,
                label: item.mood,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeedComposeInfoChip extends StatelessWidget {
  const _FeedComposeInfoChip({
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
        color: CloudColors.surfaceWarm.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: CloudColors.accent),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: CloudColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                ),
          ),
        ],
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
            _softPageRoute(const SkyMapScreen()),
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

class SkyMapScreen extends StatefulWidget {
  const SkyMapScreen({super.key});

  @override
  State<SkyMapScreen> createState() => _SkyMapScreenState();
}

class _SkyMapScreenState extends State<SkyMapScreen> {
  List<app_data.RemoteFeedPost> _remoteMapPosts = const [];
  bool _remoteMapAvailable = false;

  @override
  void initState() {
    super.initState();
    _loadRemoteMapPosts();
  }

  Future<void> _loadRemoteMapPosts() async {
    final repository = _remoteFeedRepository();
    if (repository == null) {
      if (!mounted) {
        return;
      }
      setState(() {
        _remoteMapPosts = const [];
        _remoteMapAvailable = false;
      });
      return;
    }

    try {
      final posts = await repository.fetchPublicFeed(
        feedDate: _todayFeedDate(),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _remoteMapPosts = posts;
        _remoteMapAvailable = true;
      });
    } catch (error, stackTrace) {
      debugPrint('Supabase sky map fetch failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) {
        return;
      }
      setState(() {
        _remoteMapPosts = const [];
        _remoteMapAvailable = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<_AuthSessionSnapshot>(
      valueListenable: _authSession,
      builder: (context, auth, _) {
        return ValueListenableBuilder<app_data.AppState>(
          valueListenable: _appState,
          builder: (context, appState, _) {
            final visibleState =
                auth.isSignedIn ? appState : app_data.AppState.empty();
            final regions = _remoteMapAvailable
                ? _skyRegionRanksForRemotePosts(_remoteMapPosts)
                : _skyRegionRanksForState(visibleState);
            final hasHiddenLocationCaptures = _remoteMapAvailable
                ? _hasHiddenLocationRemotePosts(_remoteMapPosts)
                : _hasHiddenLocationCaptures(visibleState);
            final totalCount =
                regions.fold<int>(0, (sum, item) => sum + item.count);
            final summary = totalCount == 0
                ? '아직 지도에 담긴 하늘이 없어요'
                : '${regions.length}개 지역에 하늘 기록이 있어요';

            return Scaffold(
              backgroundColor: CloudColors.background,
              body: RefreshIndicator(
                color: CloudColors.accent,
                onRefresh: _loadRemoteMapPosts,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverToBoxAdapter(
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(
                            CloudLayout.screenPadding,
                            CloudLayout.headerTopPadding,
                            CloudLayout.screenPadding,
                            CloudLayout.headerTopPadding),
                        decoration: const BoxDecoration(
                            gradient: CloudGradients.skyHeader),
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
                                        summary,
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
                          constraints: const BoxConstraints(
                              maxWidth: CloudLayout.maxContentWidth),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                                CloudLayout.screenPadding,
                                CloudLayout.screenPadding,
                                CloudLayout.screenPadding,
                                28),
                            child: regions.isEmpty
                                ? _SkyMapEmptyState(
                                    showLocationNotice:
                                        hasHiddenLocationCaptures,
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _SkyRegionBubbleMap(regions: regions),
                                      const SizedBox(height: 24),
                                      _RegionRankingCard(regions: regions),
                                      if (hasHiddenLocationCaptures) ...[
                                        const SizedBox(height: 12),
                                        const _SkyMapLocationNotice(),
                                      ],
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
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

List<_SkyRegionRank> _demoSkyRegionRanks() {
  return [
    for (final region in app_data.demoSkyRegionRanks)
      _SkyRegionRank(
        region.name,
        region.count,
        Offset(region.dx, region.dy),
        region.scale,
      ),
  ];
}

List<_SkyRegionRank> _skyRegionRanksForState(app_data.AppState state) {
  if (_demoModeEnabled) {
    return _demoSkyRegionRanks();
  }

  final userIdsByRegion = <String, Set<String>>{};
  for (final capture in _visibleDomainCaptures(state)) {
    final region = _regionNameForLocation(capture.locationLabel);
    if (!_isVisibleSkyMapRegion(region)) {
      continue;
    }
    final userId = _ownerIdForCapture(capture);
    userIdsByRegion.putIfAbsent(region, () => <String>{}).add(userId);
  }

  return _skyRegionRanksFromUserIds(userIdsByRegion);
}

List<_SkyRegionRank> _skyRegionRanksForRemotePosts(
  List<app_data.RemoteFeedPost> posts,
) {
  final userIdsByRegion = <String, Set<String>>{};
  for (final post in posts) {
    final locationLabel = post.locationLabel?.trim();
    if (locationLabel == null || locationLabel.isEmpty) {
      continue;
    }
    final region = _regionNameForLocation(locationLabel);
    if (!_isVisibleSkyMapRegion(region)) {
      continue;
    }
    final userId = post.userId.isEmpty ? post.id : post.userId;
    userIdsByRegion.putIfAbsent(region, () => <String>{}).add(userId);
  }

  return _skyRegionRanksFromUserIds(userIdsByRegion);
}

List<_SkyRegionRank> _skyRegionRanksFromUserIds(
  Map<String, Set<String>> userIdsByRegion,
) {
  final entries = userIdsByRegion.entries
      .map((entry) => MapEntry(entry.key, entry.value.length))
      .toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  if (entries.isEmpty) {
    return const [];
  }

  final maxCount = entries.first.value;
  return [
    for (final entry in entries.take(10))
      _SkyRegionRank(
        entry.key,
        entry.value,
        _regionPosition(entry.key),
        0.42 + 0.58 * (entry.value / maxCount),
      ),
  ];
}

String _ownerIdForCapture(app_data.SkyCapture capture) {
  return _currentUserId ?? 'signed-out-user';
}

bool _hasHiddenLocationCaptures(app_data.AppState state) {
  return _visibleDomainCaptures(state).any((capture) {
    final region = _regionNameForLocation(capture.locationLabel);
    return !_isVisibleSkyMapRegion(region);
  });
}

bool _hasHiddenLocationRemotePosts(List<app_data.RemoteFeedPost> posts) {
  return posts.any((post) {
    final locationLabel = post.locationLabel?.trim();
    if (locationLabel == null || locationLabel.isEmpty) {
      return true;
    }
    final region = _regionNameForLocation(locationLabel);
    return !_isVisibleSkyMapRegion(region);
  });
}

bool _isVisibleSkyMapRegion(String region) {
  return switch (region) {
    '서울' ||
    '경기' ||
    '부산' ||
    '대전' ||
    '대구' ||
    '인천' ||
    '강원' ||
    '광주' ||
    '제주' ||
    '울산' ||
    '세종' ||
    '충북' ||
    '충남' ||
    '전북' ||
    '전남' ||
    '경북' ||
    '경남' =>
      true,
    _ => false,
  };
}

String _regionNameForLocation(String locationLabel) {
  final parts = locationLabel.trim().split(RegExp(r'\s+'));
  final first = parts.isEmpty ? '' : parts.first;
  if (first.isEmpty) {
    return '내 위치';
  }
  if (locationLabel.trim() == unknownLocationLabel) {
    return unknownLocationLabel;
  }
  return switch (first) {
    '서울특별시' => '서울',
    '부산광역시' => '부산',
    '대구광역시' => '대구',
    '인천광역시' => '인천',
    '광주광역시' => '광주',
    '대전광역시' => '대전',
    '울산광역시' => '울산',
    '경기도' => '경기',
    '강원도' || '강원특별자치도' => '강원',
    '제주도' || '제주특별자치도' => '제주',
    '충청북도' => '충북',
    '충청남도' => '충남',
    '전라북도' || '전북특별자치도' => '전북',
    '전라남도' => '전남',
    '경상북도' => '경북',
    '경상남도' => '경남',
    _ => first,
  };
}

Offset _regionPosition(String region) {
  return switch (region) {
    '서울' => const Offset(0.48, 0.24),
    '경기' => const Offset(0.48, 0.42),
    '부산' => const Offset(0.72, 0.71),
    '대전' => const Offset(0.50, 0.59),
    '대구' => const Offset(0.70, 0.49),
    '인천' => const Offset(0.27, 0.35),
    '강원' => const Offset(0.72, 0.21),
    '광주' => const Offset(0.32, 0.68),
    '제주' => const Offset(0.42, 0.86),
    '울산' => const Offset(0.84, 0.60),
    '세종' => const Offset(0.47, 0.55),
    '충북' => const Offset(0.58, 0.50),
    '충남' => const Offset(0.38, 0.52),
    '전북' => const Offset(0.42, 0.64),
    '전남' => const Offset(0.38, 0.76),
    '경북' => const Offset(0.68, 0.42),
    '경남' => const Offset(0.65, 0.66),
    _ => const Offset(0.50, 0.50),
  };
}

class _SkyMapEmptyState extends StatelessWidget {
  const _SkyMapEmptyState({required this.showLocationNotice});

  final bool showLocationNotice;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.74),
        borderRadius: BorderRadius.circular(CloudRadius.card),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        boxShadow: CloudShadow.card,
      ),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: CloudColors.accent.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Image.asset(
              'assets/icons/skymap_active.png',
              width: 26,
              height: 26,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '아직 지도에 표시할 하늘이 없어요',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: CloudColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            '하늘을 담으면 촬영한 위치가 나만의 지도에 차곡차곡 남아요.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: CloudColors.textSecondary,
                  fontSize: 13,
                  height: 1.45,
                  letterSpacing: 0,
                ),
          ),
          if (showLocationNotice) ...[
            const SizedBox(height: 14),
            const _SkyMapLocationNotice(),
          ],
        ],
      ),
    );
  }
}

class _SkyMapLocationNotice extends StatelessWidget {
  const _SkyMapLocationNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: CloudColors.lockSurface.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        '위치 권한이 없는 기록은 지도에 표시되지 않아요.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: CloudColors.textMuted,
              fontSize: 11,
              height: 1.35,
              letterSpacing: 0,
            ),
      ),
    );
  }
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

class _FeedCommentsSheet extends StatefulWidget {
  const _FeedCommentsSheet({
    required this.repository,
    required this.item,
    required this.scrollController,
    required this.currentUserId,
    required this.authorName,
    required this.onChanged,
  });

  final app_data.FeedRepository repository;
  final _FeedItemData item;
  final ScrollController scrollController;
  final String? currentUserId;
  final String authorName;
  final Future<void> Function() onChanged;

  @override
  State<_FeedCommentsSheet> createState() => _FeedCommentsSheetState();
}

class _FeedCommentsSheetState extends State<_FeedCommentsSheet> {
  final TextEditingController _bodyController = TextEditingController();
  List<app_data.RemoteFeedComment> _comments = const [];
  bool _loading = true;
  bool _failed = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadComments();
  }

  @override
  void dispose() {
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _loadComments() async {
    setState(() {
      _loading = true;
      _failed = false;
    });

    try {
      final comments = await widget.repository.fetchFeedComments(
        postId: widget.item.id,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _comments = comments;
        _loading = false;
      });
    } catch (error, stackTrace) {
      debugPrint('Supabase feed comments fetch failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) {
        return;
      }
      setState(() {
        _comments = const [];
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _submitComment() async {
    final userId = widget.currentUserId;
    if (userId == null) {
      Navigator.of(context).pop();
      _openAuthScreen(context);
      return;
    }

    final body = _bodyController.text.trim();
    if (body.isEmpty || _submitting) {
      return;
    }

    setState(() {
      _submitting = true;
    });

    try {
      final comment = await widget.repository.createFeedComment(
        postId: widget.item.id,
        userId: userId,
        authorName: widget.authorName,
        body: body,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _comments = [..._comments, comment];
        _bodyController.clear();
        _submitting = false;
        _failed = false;
      });
      await widget.onChanged();
    } catch (error, stackTrace) {
      debugPrint('Supabase feed comment create failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) {
        return;
      }
      setState(() {
        _submitting = false;
      });
      _showFeedCommentFailedNotice(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(maxWidth: CloudLayout.maxContentWidth),
        child: Container(
          decoration: const BoxDecoration(
            color: CloudColors.background,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(CloudRadius.headerSheet),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    controller: widget.scrollController,
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
                    children: [
                      Center(
                        child: Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            color: CloudColors.textSecondary.withValues(
                              alpha: 0.22,
                            ),
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '댓글',
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineMedium
                                  ?.copyWith(
                                    color: CloudColors.textPrimary,
                                    fontSize: 26,
                                    height: 1.1,
                                    letterSpacing: 0,
                                  ),
                            ),
                          ),
                          Text(
                            '${_comments.length}',
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: CloudColors.textSecondary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0,
                                    ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.item.cloudName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: CloudColors.textSecondary,
                              fontSize: 13,
                              letterSpacing: 0,
                            ),
                      ),
                      const SizedBox(height: 18),
                      if (_loading)
                        const _FeedCommentsLoadingState()
                      else if (_failed)
                        _FeedCommentsRetryState(onRetry: _loadComments)
                      else if (_comments.isEmpty)
                        const _FeedCommentsEmptyState()
                      else
                        for (final comment in _comments) ...[
                          _FeedCommentTile(comment: comment),
                          if (comment.id != _comments.last.id)
                            const SizedBox(height: 10),
                        ],
                    ],
                  ),
                ),
                _FeedCommentInputBar(
                  controller: _bodyController,
                  signedIn: widget.currentUserId != null,
                  submitting: _submitting,
                  onSubmit: _submitComment,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FeedCommentTile extends StatelessWidget {
  const _FeedCommentTile({required this.comment});

  final app_data.RemoteFeedComment comment;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.88)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${comment.authorName} · ${_relativeFeedTime(comment.createdAt)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: CloudColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            comment.body,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: CloudColors.textPrimary,
                  fontSize: 13.5,
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0,
                ),
          ),
        ],
      ),
    );
  }
}

class _FeedCommentsLoadingState extends StatelessWidget {
  const _FeedCommentsLoadingState();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 28),
      child: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2.4),
        ),
      ),
    );
  }
}

class _FeedCommentsRetryState extends StatelessWidget {
  const _FeedCommentsRetryState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        children: [
          const SizedBox(height: 18),
          Text(
            '댓글을 불러오지 못했어요.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: CloudColors.textSecondary,
                  fontSize: 13,
                  letterSpacing: 0,
                ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: onRetry,
            child: const Text('다시 불러오기'),
          ),
        ],
      ),
    );
  }
}

class _FeedCommentsEmptyState extends StatelessWidget {
  const _FeedCommentsEmptyState();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Text(
        '아직 댓글이 없어요.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: CloudColors.textSecondary,
              fontSize: 13,
              letterSpacing: 0,
            ),
      ),
    );
  }
}

class _FeedCommentInputBar extends StatelessWidget {
  const _FeedCommentInputBar({
    required this.controller,
    required this.signedIn,
    required this.submitting,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final bool signedIn;
  final bool submitting;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.82),
        border: Border(
          top: BorderSide(
            color: CloudColors.textSecondary.withValues(alpha: 0.12),
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                enabled: signedIn && !submitting,
                minLines: 1,
                maxLines: 3,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSubmit(),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: CloudColors.textPrimary,
                      fontSize: 14,
                      height: 1.35,
                      letterSpacing: 0,
                    ),
                decoration: InputDecoration(
                  hintText: signedIn ? '댓글 달기' : '로그인 후 댓글 달기',
                  hintStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: CloudColors.textSecondary.withValues(
                          alpha: 0.72,
                        ),
                        fontSize: 13,
                        letterSpacing: 0,
                      ),
                  filled: true,
                  fillColor: CloudColors.background.withValues(alpha: 0.92),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: submitting ? null : onSubmit,
              style: IconButton.styleFrom(
                backgroundColor: CloudColors.accent,
                foregroundColor: Colors.white,
                disabledBackgroundColor:
                    CloudColors.accent.withValues(alpha: 0.34),
              ),
              icon: submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send_rounded, size: 18),
            ),
          ],
        ),
      ),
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
    required this.onComment,
    this.onEdit,
  });

  final _FeedItemData item;
  final bool liked;
  final int likeCount;
  final bool pulsing;
  final VoidCallback onLike;
  final VoidCallback onComment;
  final VoidCallback? onEdit;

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
              aspectRatio: _feedImageAspectRatio,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _SkyPhotoImage(
                    source: item.photoDataUrl,
                    fit: BoxFit.cover,
                    alignment: _feedCropAlignment(item.cropX, item.cropY),
                    fallback: CustomPaint(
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
                    left: 12,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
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
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        '${item.authorName} · ${item.authorRegion} · ${item.createdAt}',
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
                    if (onEdit != null) ...[
                      _FeedEditButton(onTap: onEdit!),
                      const SizedBox(width: 6),
                    ],
                    _FeedCommentButton(
                      commentCount: item.commentCount,
                      onTap: onComment,
                    ),
                    const SizedBox(width: 6),
                    _FeedLikeButton(
                      liked: liked,
                      likeCount: likeCount,
                      pulsing: pulsing,
                      onTap: onLike,
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Text(
                  item.caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: CloudColors.textPrimary,
                        fontSize: 13.5,
                        height: 1.45,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0,
                      ),
                ),
                const SizedBox(height: 10),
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

class _FeedEditButton extends StatelessWidget {
  const _FeedEditButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: CloudColors.accent.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.edit_rounded,
                size: 13,
                color: CloudColors.accent,
              ),
              const SizedBox(width: 3),
              Text(
                '수정',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: CloudColors.accent,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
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

class _FeedCommentButton extends StatelessWidget {
  const _FeedCommentButton({
    required this.commentCount,
    required this.onTap,
  });

  final int commentCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: CloudColors.accent.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.mode_comment_rounded,
                size: 14,
                color: CloudColors.accent,
              ),
              const SizedBox(width: 4),
              Text(
                '$commentCount',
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
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
    this.assetName,
  });

  final IconData icon;
  final String title;
  final Color color;
  final bool earned;
  final String? assetName;

  @override
  Widget build(BuildContext context) {
    final assetPath = _badgeAssetFor(icon, earned, assetName);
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
