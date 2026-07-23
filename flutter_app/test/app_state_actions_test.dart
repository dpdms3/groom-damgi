import 'package:flutter_test/flutter_test.dart';
import 'package:groom_damgi/data/app_data.dart';
import 'package:groom_damgi/storage/in_memory_app_storage.dart';

void main() {
  group('recordSkyCapture', () {
    test('adds captures while keeping collected cloud types unique', () {
      final first = _capture(
        id: 'capture-1',
        cloudType: CloudType.cat,
        cloudName: '고양이구름',
      );
      final second = _capture(
        id: 'capture-2',
        cloudType: CloudType.cat,
        cloudName: '고양이구름',
        capturedAt: DateTime(2026, 7, 15, 13, 20),
      );

      final withFirst = recordSkyCapture(
        currentState: AppState.empty(),
        capture: first,
      );
      final withSecond = recordSkyCapture(
        currentState: withFirst,
        capture: second,
      );

      expect(withSecond.capturedSkyCount, 2);
      expect(withSecond.collectedCloudCount, 1);
      expect(withSecond.badgeProgress['first_sky']?.earned, isTrue);
      expect(withSecond.badgeProgress['first_collect']?.earned, isTrue);
      expect(withSecond.badgeProgress['lookalike_cloud']?.earned, isTrue);
    });

    test('keeps analysis fields through json and storage round trip', () async {
      final capture = _capture(
        id: 'capture-analysis',
        cloudType: CloudType.sunset,
        cloudName: '노을하늘',
        confidence: 0.88,
        description: '해가 낮게 기울며 구름 아래로 따뜻한 색이 번진 하늘이에요.',
      );
      final state = recordSkyCapture(
        currentState: AppState.empty(),
        capture: capture,
      );
      final decoded = AppState.fromJson(state.toJson());
      final storage = InMemoryAppStorage();

      await storage.save(decoded);
      final restored = await storage.load();
      final restoredCapture = restored!.captures.single;

      expect(restored.capturedSkyCount, 1);
      expect(restored.collectedCloudCount, 1);
      expect(restoredCapture.cloudType, CloudType.sunset);
      expect(restoredCapture.cloudName, '노을하늘');
      expect(restoredCapture.confidence, 0.88);
      expect(restoredCapture.description, capture.description);
      expect(restoredCapture.score.total, 92);
      expect(restored.badgeProgress['first_sky']?.earned, isTrue);
    });
  });

  group('shareCaptureToFeed', () {
    test('recording a capture does not create a feed post', () {
      final state = recordSkyCapture(
        currentState: AppState.empty(),
        capture: _capture(
          id: 'capture-feed-source',
          cloudType: CloudType.cumulus,
          cloudName: '뭉게구름',
        ),
      );

      expect(state.captures, hasLength(1));
      expect(state.sharedFeedPosts, isEmpty);
    });

    test('creates or updates one feed post per user', () {
      final firstCapture = _capture(
        id: 'capture-feed-first',
        cloudType: CloudType.cumulus,
        cloudName: '뭉게구름',
      );
      final secondCapture = _capture(
        id: 'capture-feed-second',
        cloudType: CloudType.sunset,
        cloudName: '노을하늘',
      );

      final firstShare = shareCaptureToFeed(
        currentState: AppState.empty(),
        capture: firstCapture,
        sharedAt: DateTime(2026, 7, 15, 18),
        ownerId: 'user-1',
        caption: '첫 번째 하늘',
      );
      final secondShare = shareCaptureToFeed(
        currentState: firstShare,
        capture: secondCapture,
        sharedAt: DateTime(2026, 7, 15, 19),
        ownerId: 'user-1',
        caption: '두 번째 하늘',
      );

      expect(secondShare.sharedFeedPosts, hasLength(1));
      expect(
          secondShare.sharedFeedPosts.single.sourceCaptureId, secondCapture.id);
      expect(secondShare.sharedFeedPosts.single.caption, '두 번째 하늘');
      expect(secondShare.sharedFeedPosts.single.id,
          firstShare.sharedFeedPosts.single.id);
    });
  });

  group('RemoteFeedPost', () {
    test('infers source capture id from uploaded image path', () {
      final post = RemoteFeedPost.fromJson({
        'id': 'remote-1',
        'user_id': 'user-1',
        'caption': '원격 피드',
        'image_path': 'user-1/feed_capture-123.jpg',
        'created_at': '2026-07-15T18:00:00Z',
        'updated_at': '2026-07-15T18:00:00Z',
      });

      expect(post.sourceCaptureId, 'capture-123');
    });
  });
}

SkyCapture _capture({
  required String id,
  required CloudType cloudType,
  required String cloudName,
  DateTime? capturedAt,
  double confidence = 0.9,
  String description = 'Mock AI 분석 설명',
}) {
  return SkyCapture(
    id: id,
    capturedAt: capturedAt ?? DateTime(2026, 7, 15, 12),
    cloudType: cloudType,
    cloudName: cloudName,
    confidence: confidence,
    description: description,
    locationLabel: '서울 성동구',
    score: const SkyScore(
      total: 92,
      composition: 88,
      color: 95,
      sharpness: 91,
    ),
  );
}
