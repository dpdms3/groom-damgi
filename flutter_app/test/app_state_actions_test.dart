import 'package:flutter_test/flutter_test.dart';
import 'package:groom_damgi/data/app_data.dart';
import 'package:groom_damgi/storage/in_memory_app_storage.dart';

final _testFeedDate = DateTime(2026, 7, 15);
const _testPhotoOne = 'data:image/jpeg;base64,AAAA';
const _testPhotoTwo = 'data:image/jpeg;base64,BBBB';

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

    test('tracks newly earned badges as unseen until they are cleared', () {
      final state = recordSkyCapture(
        currentState: AppState.empty(),
        capture: _capture(
          id: 'capture-new-badges',
          cloudType: CloudType.cumulus,
          cloudName: '뭉게구름',
        ),
      );

      expect(state.unseenBadgeIds, containsAll(['first_sky', 'first_collect']));

      final cleared = clearUnseenBadges(
        currentState: state,
        badgeIds: ['first_sky'],
      );
      expect(cleared.unseenBadgeIds, isNot(contains('first_sky')));
      expect(cleared.unseenBadgeIds, contains('first_collect'));

      final fullyCleared = clearUnseenBadges(currentState: cleared);
      expect(fullyCleared.unseenBadgeIds, isEmpty);
    });

    test('tracks newly captured cloud cards as unseen until they are cleared',
        () {
      final withFirst = recordSkyCapture(
        currentState: AppState.empty(),
        capture: _capture(
          id: 'capture-new-cloud-card',
          cloudType: CloudType.cumulus,
          cloudName: '뭉게구름',
        ),
      );
      final withSecond = recordSkyCapture(
        currentState: withFirst,
        capture: _capture(
          id: 'capture-new-cloud-card-repeat',
          cloudType: CloudType.cumulus,
          cloudName: '뭉게구름',
        ),
      );
      final withThird = recordSkyCapture(
        currentState: withSecond,
        capture: _capture(
          id: 'capture-new-cloud-card-sunset',
          cloudType: CloudType.sunset,
          cloudName: '노을하늘',
        ),
      );

      expect(withSecond.unseenCloudTypeNames, ['cumulus']);
      expect(
          withThird.unseenCloudTypeNames, containsAll(['cumulus', 'sunset']));

      final cleared = clearUnseenCloudTypes(
        currentState: withThird,
        cloudTypeNames: ['cumulus'],
      );
      expect(cleared.unseenCloudTypeNames, isNot(contains('cumulus')));
      expect(cleared.unseenCloudTypeNames, contains('sunset'));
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
      expect(restored.unseenBadgeIds, contains('first_sky'));
      expect(restored.unseenCloudTypeNames, contains('sunset'));
    });

    test('awards streak and cumulative day badges from distinct capture days',
        () {
      var state = AppState.empty();
      final startDay = DateTime(2026, 1, 1, 12);

      for (var dayIndex = 0; dayIndex < 100; dayIndex += 1) {
        state = recordSkyCapture(
          currentState: state,
          capture: _capture(
            id: 'capture-day-$dayIndex',
            cloudType: CloudType.cumulus,
            cloudName: '뭉게구름',
            capturedAt: startDay.add(Duration(days: dayIndex)),
          ),
        );
      }

      expect(state.badgeProgress['week_streak']?.earned, isTrue);
      expect(state.badgeProgress['month_streak']?.earned, isTrue);
      expect(state.badgeProgress['hundred_days']?.earned, isTrue);
      expect(
        state.unseenBadgeIds,
        containsAll(['week_streak', 'month_streak', 'hundred_days']),
      );
    });

    test('awards dex completion badges by collected category', () {
      var state = AppState.empty();

      for (final (index, entry) in cloudDexCatalog.indexed) {
        state = recordSkyCapture(
          currentState: state,
          capture: _capture(
            id: 'capture-dex-${entry.type.name}',
            cloudType: entry.type,
            cloudName: entry.koreanName,
            capturedAt: DateTime(2026, 3, 1 + index, 12),
          ),
        );
      }

      expect(state.badgeProgress['basic_dex_complete']?.earned, isTrue);
      expect(state.badgeProgress['rare_dex_complete']?.earned, isTrue);
      expect(state.badgeProgress['special_dex_complete']?.earned, isTrue);
      expect(state.badgeProgress['phenomena_dex_complete']?.earned, isTrue);
      expect(state.badgeProgress['dex_master']?.earned, isTrue);
    });

    test('awards sky moment badges from capture type and time of day', () {
      var state = AppState.empty();
      final capturedDay = DateTime(2026, 7, 15);

      state = recordSkyCapture(
        currentState: state,
        capture: _capture(
          id: 'capture-dawn',
          cloudType: CloudType.sunrise,
          cloudName: '일출하늘',
          capturedAt: DateTime(
            capturedDay.year,
            capturedDay.month,
            capturedDay.day,
            5,
          ),
        ),
      );
      state = recordSkyCapture(
        currentState: state,
        capture: _capture(
          id: 'capture-daytime',
          cloudType: CloudType.cumulus,
          cloudName: '뭉게구름',
          capturedAt: DateTime(
            capturedDay.year,
            capturedDay.month,
            capturedDay.day,
            12,
          ),
        ),
      );
      state = recordSkyCapture(
        currentState: state,
        capture: _capture(
          id: 'capture-dusk',
          cloudType: CloudType.sunset,
          cloudName: '노을하늘',
          capturedAt: DateTime(
            capturedDay.year,
            capturedDay.month,
            capturedDay.day,
            18,
          ),
        ),
      );
      state = recordSkyCapture(
        currentState: state,
        capture: _capture(
          id: 'capture-night',
          cloudType: CloudType.moonCloud,
          cloudName: '달구름',
          capturedAt: DateTime(
            capturedDay.year,
            capturedDay.month,
            capturedDay.day,
            22,
          ),
        ),
      );

      expect(state.badgeProgress['dawn_captured']?.earned, isTrue);
      expect(state.badgeProgress['dusk_captured']?.earned, isTrue);
      expect(state.badgeProgress['night_captured']?.earned, isTrue);
      expect(state.badgeProgress['moon_cloud']?.earned, isTrue);
      expect(state.badgeProgress['full_day_cycle']?.earned, isTrue);
    });

    test('does not award social feed badges from capture records only', () {
      final state = recordSkyCapture(
        currentState: AppState.empty(),
        capture: _capture(
          id: 'capture-social-badges',
          cloudType: CloudType.cumulus,
          cloudName: '뭉게구름',
        ),
      );

      expect(state.badgeProgress['first_like']?.earned, isNot(isTrue));
      expect(state.badgeProgress['loved_sky']?.earned, isNot(isTrue));
      expect(state.badgeProgress['sky_of_the_day']?.earned, isNot(isTrue));
      expect(state.badgeProgress['sky_friend']?.earned, isNot(isTrue));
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

    test('creates or updates one feed post per user per day', () {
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
        feedDate: DateTime(2026, 7, 15),
        caption: '첫 번째 하늘',
        cropX: -0.25,
        cropY: 0.4,
      );
      final secondShare = shareCaptureToFeed(
        currentState: firstShare,
        capture: secondCapture,
        sharedAt: DateTime(2026, 7, 15, 19),
        ownerId: 'user-1',
        feedDate: DateTime(2026, 7, 15),
        caption: '두 번째 하늘',
        cropX: 0.55,
        cropY: -0.35,
      );

      expect(secondShare.sharedFeedPosts, hasLength(1));
      expect(
          secondShare.sharedFeedPosts.single.sourceCaptureId, secondCapture.id);
      expect(secondShare.sharedFeedPosts.single.caption, '두 번째 하늘');
      expect(
          secondShare.sharedFeedPosts.single.feedDate, DateTime(2026, 7, 15));
      expect(secondShare.sharedFeedPosts.single.cropX, 0.55);
      expect(secondShare.sharedFeedPosts.single.cropY, -0.35);
      expect(secondShare.sharedFeedPosts.single.id,
          firstShare.sharedFeedPosts.single.id);
      expect(secondShare.badgeProgress['sky_of_the_day']?.earned, isTrue);
      expect(secondShare.unseenBadgeIds, contains('sky_of_the_day'));

      final nextDayShare = shareCaptureToFeed(
        currentState: secondShare,
        capture: firstCapture,
        sharedAt: DateTime(2026, 7, 16, 8),
        ownerId: 'user-1',
        feedDate: DateTime(2026, 7, 16),
        caption: '다음 날 하늘',
      );

      expect(nextDayShare.sharedFeedPosts, hasLength(2));
      expect(nextDayShare.sharedFeedPosts.first.caption, '다음 날 하늘');
      expect(
          nextDayShare.sharedFeedPosts.first.feedDate, DateTime(2026, 7, 16));
      expect(
        nextDayShare.unseenBadgeIds
            .where((badgeId) => badgeId == 'sky_of_the_day'),
        hasLength(1),
      );
    });

    test('updates feed post text without changing the source capture', () {
      final capture = _capture(
        id: 'capture-feed-text',
        cloudType: CloudType.cumulus,
        cloudName: '뭉게구름',
      );
      final shared = shareCaptureToFeed(
        currentState: AppState.empty(),
        capture: capture,
        sharedAt: DateTime(2026, 7, 15, 18),
        ownerId: 'user-1',
        feedDate: DateTime(2026, 7, 15),
        authorName: '예은',
        caption: '처음 쓴 말',
        cropX: 0.2,
        cropY: -0.45,
      );

      final updated = updateSharedFeedPostText(
        currentState: shared,
        ownerId: 'user-1',
        feedDate: DateTime(2026, 7, 15),
        caption: '수정한 말',
        authorName: '구름담기',
      );

      expect(updated.sharedFeedPosts, hasLength(1));
      expect(updated.sharedFeedPosts.single.sourceCaptureId, capture.id);
      expect(updated.sharedFeedPosts.single.caption, '수정한 말');
      expect(updated.sharedFeedPosts.single.authorName, '구름담기');
      expect(updated.sharedFeedPosts.single.cropX, 0.2);
      expect(updated.sharedFeedPosts.single.cropY, -0.45);
    });
  });

  group('feed achievement badges', () {
    test('awards first like when the user likes another feed post', () {
      final state = awardFirstFeedLikeBadge(
        currentState: AppState.empty(),
        earnedAt: DateTime(2026, 7, 15, 12),
      );

      expect(state.badgeProgress['first_like']?.earned, isTrue);
      expect(state.unseenBadgeIds, contains('first_like'));
      expect(state.badgeProgress['sky_friend']?.earned, isNot(isTrue));
    });

    test(
        'awards loved sky for top liked user feed with ties and at least one like',
        () {
      final zeroLikeState = evaluateFeedStandingBadges(
        currentState: AppState.empty(),
        currentUserId: 'user-1',
        feedDate: DateTime(2026, 7, 15),
        earnedAt: DateTime(2026, 7, 15, 18),
        posts: [
          FeedAchievementPost(
            ownerId: 'user-1',
            feedDate: _testFeedDate,
            likeCount: 0,
            scoreTotal: 91,
          ),
          FeedAchievementPost(
            ownerId: 'user-2',
            feedDate: _testFeedDate,
            likeCount: 0,
            scoreTotal: 88,
          ),
        ],
      );
      expect(zeroLikeState.badgeProgress['loved_sky']?.earned, isNot(isTrue));

      final tiedTopState = evaluateFeedStandingBadges(
        currentState: zeroLikeState,
        currentUserId: 'user-1',
        feedDate: DateTime(2026, 7, 15),
        earnedAt: DateTime(2026, 7, 15, 18, 5),
        posts: [
          FeedAchievementPost(
            ownerId: 'user-1',
            feedDate: _testFeedDate,
            likeCount: 4,
            scoreTotal: 91,
          ),
          FeedAchievementPost(
            ownerId: 'user-2',
            feedDate: _testFeedDate,
            likeCount: 4,
            scoreTotal: 88,
          ),
        ],
      );

      expect(tiedTopState.badgeProgress['loved_sky']?.earned, isTrue);
      expect(tiedTopState.unseenBadgeIds, contains('loved_sky'));
    });

    test('does not award sky of the day from top scored feed standings', () {
      final state = evaluateFeedStandingBadges(
        currentState: AppState.empty(),
        currentUserId: 'user-1',
        feedDate: DateTime(2026, 7, 15),
        earnedAt: DateTime(2026, 7, 15, 18),
        posts: [
          FeedAchievementPost(
            ownerId: 'user-1',
            feedDate: _testFeedDate,
            likeCount: 1,
            scoreTotal: 94,
          ),
          FeedAchievementPost(
            ownerId: 'user-2',
            feedDate: _testFeedDate,
            likeCount: 7,
            scoreTotal: 94,
          ),
          FeedAchievementPost(
            ownerId: 'user-3',
            feedDate: _testFeedDate,
            likeCount: 2,
            scoreTotal: 89,
          ),
        ],
      );

      expect(state.badgeProgress['sky_of_the_day']?.earned, isNot(isTrue));
      expect(state.unseenBadgeIds, isNot(contains('sky_of_the_day')));
    });

    test('awards sky friend when the user has at least one friend', () {
      final emptyFriendState = evaluateFriendBadges(
        currentState: AppState.empty(),
        friendCount: 0,
        earnedAt: DateTime(2026, 7, 15, 18),
      );
      expect(
          emptyFriendState.badgeProgress['sky_friend']?.earned, isNot(isTrue));

      final state = evaluateFriendBadges(
        currentState: emptyFriendState,
        friendCount: 1,
        earnedAt: DateTime(2026, 7, 15, 18, 5),
      );

      expect(state.badgeProgress['sky_friend']?.earned, isTrue);
      expect(state.unseenBadgeIds, contains('sky_friend'));
    });
  });

  group('timelapse records', () {
    test('creates saved weekly timelapse records from completed week photos',
        () {
      var state = AppState.empty();
      state = recordSkyCapture(
        currentState: state,
        capture: _capture(
          id: 'last-week-1',
          cloudType: CloudType.cumulus,
          cloudName: '뭉게구름',
          capturedAt: DateTime(2026, 7, 20, 10),
          photoDataUrl: _testPhotoOne,
        ),
      );
      state = recordSkyCapture(
        currentState: state,
        capture: _capture(
          id: 'last-week-2',
          cloudType: CloudType.sunset,
          cloudName: '노을하늘',
          capturedAt: DateTime(2026, 7, 22, 18),
          photoDataUrl: _testPhotoTwo,
        ),
      );

      final withTimelapse = ensureTimelapseRecords(
        currentState: state,
        today: DateTime(2026, 7, 28),
        createdAt: DateTime(2026, 7, 28, 9),
      );

      final weeklyRecords = withTimelapse.timelapseRecords
          .where((record) => record.type == TimelapseType.weekly)
          .toList();
      expect(weeklyRecords, hasLength(1));
      expect(weeklyRecords.single.captureIds, ['last-week-1', 'last-week-2']);
      expect(weeklyRecords.single.framePhotoDataUrls,
          [_testPhotoOne, _testPhotoTwo]);
      expect(weeklyRecords.single.thumbnailPhotoDataUrl, _testPhotoTwo);
      expect(weeklyRecords.single.coverCloudType, CloudType.sunset.name);

      final duplicateCheck = ensureTimelapseRecords(
        currentState: withTimelapse,
        today: DateTime(2026, 7, 28),
        createdAt: DateTime(2026, 7, 28, 10),
      );
      expect(duplicateCheck.timelapseRecords, hasLength(1));
    });

    test('does not create timelapse records for the current unfinished week',
        () {
      final state = recordSkyCapture(
        currentState: AppState.empty(),
        capture: _capture(
          id: 'current-week',
          cloudType: CloudType.cumulus,
          cloudName: '뭉게구름',
          capturedAt: DateTime(2026, 7, 28, 10),
          photoDataUrl: _testPhotoOne,
        ),
      );

      final withTimelapse = ensureTimelapseRecords(
        currentState: state,
        today: DateTime(2026, 7, 28),
        createdAt: DateTime(2026, 7, 28, 11),
      );

      expect(withTimelapse.timelapseRecords, isEmpty);
    });

    test('keeps timelapse records through json round trip', () {
      final record = TimelapseRecord(
        id: 'timelapse-weekly-2026-07-20-2026-07-26',
        type: TimelapseType.weekly,
        title: '7월 20일 주간 하늘',
        rangeLabel: '2026.07.20 - 07.26',
        periodStart: DateTime(2026, 7, 20),
        periodEnd: DateTime(2026, 7, 26),
        captureIds: const ['capture-1'],
        framePhotoDataUrls: const [_testPhotoOne],
        thumbnailPhotoDataUrl: _testPhotoOne,
        coverCloudType: CloudType.cumulus.name,
        createdAt: DateTime(2026, 7, 28, 9),
      );
      final state = AppState.empty().copyWith(
        timelapseRecords: [record],
      );

      final restored = AppState.fromJson(state.toJson());

      expect(restored.timelapseRecords, hasLength(1));
      expect(restored.timelapseRecords.single.id, record.id);
      expect(
          restored.timelapseRecords.single.framePhotoDataUrls, [_testPhotoOne]);
    });
  });

  group('RemoteFeedPost', () {
    test('infers source capture id from uploaded image path', () {
      final post = RemoteFeedPost.fromJson({
        'id': 'remote-1',
        'user_id': 'user-1',
        'caption': '원격 피드',
        'image_path': 'user-1/feed_capture-123.jpg',
        'feed_date': '2026-07-15',
        'crop_x': -0.5,
        'crop_y': 0.75,
        'created_at': '2026-07-15T18:00:00Z',
        'updated_at': '2026-07-15T18:00:00Z',
      });

      expect(post.sourceCaptureId, 'capture-123');
      expect(post.feedDate, DateTime(2026, 7, 15));
      expect(post.cropX, -0.5);
      expect(post.cropY, 0.75);
      expect(post.toUpsertJson()['crop_x'], -0.5);
      expect(post.toUpsertJson()['crop_y'], 0.75);
      expect(post.toUpsertJson()['feed_date'], '2026-07-15');
    });
  });

  group('RemoteFeedComment', () {
    test('parses json and creates insert payload', () {
      final comment = RemoteFeedComment.fromJson({
        'id': 'comment-1',
        'post_id': 'post-1',
        'user_id': 'user-1',
        'author_name': '예은',
        'body': '하늘이 예뻐요',
        'is_hidden': false,
        'created_at': '2026-07-15T18:10:00Z',
        'updated_at': '2026-07-15T18:10:00Z',
      });

      expect(comment.id, 'comment-1');
      expect(comment.postId, 'post-1');
      expect(comment.userId, 'user-1');
      expect(comment.authorName, '예은');
      expect(comment.body, '하늘이 예뻐요');
      expect(comment.isHidden, isFalse);
      expect(comment.toInsertJson()['post_id'], 'post-1');
      expect(comment.toInsertJson()['user_id'], 'user-1');
      expect(comment.toInsertJson()['body'], '하늘이 예뻐요');
      expect(comment.toInsertJson()['is_hidden'], isFalse);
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
  String? photoDataUrl,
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
    photoDataUrl: photoDataUrl,
  );
}
