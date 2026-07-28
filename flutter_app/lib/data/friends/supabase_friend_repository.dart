import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'friend_models.dart';
import 'friend_repository.dart';

class FriendFeatureException implements Exception {
  const FriendFeatureException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SupabaseFriendRepository implements FriendRepository {
  const SupabaseFriendRepository({
    required SupabaseClient client,
    this.profileTable = 'profiles',
    this.friendshipTable = 'friendships',
  }) : _client = client;

  final SupabaseClient _client;
  final String profileTable;
  final String friendshipTable;

  @override
  Future<UserProfile> ensureMyProfile({
    required String userId,
    required String displayName,
  }) async {
    final normalizedName = _normalizeDisplayName(displayName);
    final existing = await _fetchProfile(userId);
    if (existing != null) {
      if (existing.displayName != normalizedName) {
        await _client.from(profileTable).update({
          'display_name': normalizedName,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('user_id', userId);
        return UserProfile(
          userId: existing.userId,
          displayName: normalizedName,
          friendCode: existing.friendCode,
        );
      }
      return existing;
    }

    for (var attempt = 0; attempt < 5; attempt += 1) {
      final friendCode = _generateFriendCode();
      try {
        final row = await _client
            .from(profileTable)
            .insert({
              'user_id': userId,
              'display_name': normalizedName,
              'friend_code': friendCode,
            })
            .select()
            .single();
        return UserProfile.fromJson(row);
      } catch (error) {
        if (!_looksLikeUniqueViolation(error)) {
          rethrow;
        }
      }
    }

    throw const FriendFeatureException('친구 코드를 만들지 못했어요. 잠시 후 다시 시도해 주세요.');
  }

  @override
  Future<FriendDashboard> fetchDashboard({
    required String userId,
    required String displayName,
  }) async {
    final myProfile = await ensureMyProfile(
      userId: userId,
      displayName: displayName,
    );
    final friendships = await _fetchRelatedFriendships(userId);
    final otherUserIds = {
      for (final friendship in friendships) friendship.otherUserId(userId),
    }..removeWhere((id) => id.isEmpty);
    final profiles = await _fetchProfiles(otherUserIds);

    FriendListItem? itemFor(Friendship friendship) {
      final profile = profiles[friendship.otherUserId(userId)];
      if (profile == null) {
        return null;
      }
      return FriendListItem(friendship: friendship, profile: profile);
    }

    final friends = <FriendListItem>[];
    final receivedRequests = <FriendListItem>[];
    final sentRequests = <FriendListItem>[];
    for (final friendship in friendships) {
      final item = itemFor(friendship);
      if (item == null) {
        continue;
      }
      if (friendship.isAccepted) {
        friends.add(item);
      } else if (friendship.isPending && friendship.addresseeId == userId) {
        receivedRequests.add(item);
      } else if (friendship.isPending && friendship.requesterId == userId) {
        sentRequests.add(item);
      }
    }

    friends.sort((a, b) {
      final aDate = a.friendship.acceptedAt ?? a.friendship.createdAt;
      final bDate = b.friendship.acceptedAt ?? b.friendship.createdAt;
      return bDate.compareTo(aDate);
    });
    receivedRequests.sort(
      (a, b) => b.friendship.createdAt.compareTo(a.friendship.createdAt),
    );
    sentRequests.sort(
      (a, b) => b.friendship.createdAt.compareTo(a.friendship.createdAt),
    );

    return FriendDashboard(
      myProfile: myProfile,
      friends: friends,
      receivedRequests: receivedRequests,
      sentRequests: sentRequests,
    );
  }

  @override
  Future<void> sendFriendRequest({
    required String requesterId,
    required String friendCode,
  }) async {
    final normalizedCode = _normalizeFriendCode(friendCode);
    if (normalizedCode.isEmpty) {
      throw const FriendFeatureException('친구 코드를 입력해 주세요.');
    }

    final target = await _fetchProfileByFriendCode(normalizedCode);
    if (target == null) {
      throw const FriendFeatureException('친구 코드를 찾을 수 없어요.');
    }
    if (target.userId == requesterId) {
      throw const FriendFeatureException('내 친구 코드는 입력할 수 없어요.');
    }

    final existing = await _findFriendshipBetween(requesterId, target.userId);
    if (existing != null) {
      if (existing.isAccepted) {
        throw const FriendFeatureException('이미 친구로 연결되어 있어요.');
      }
      throw const FriendFeatureException('이미 친구 요청을 보냈거나 받은 상태예요.');
    }

    await _client.from(friendshipTable).insert({
      'requester_id': requesterId,
      'addressee_id': target.userId,
      'status': 'pending',
    });
  }

  @override
  Future<void> acceptFriendRequest({
    required String friendshipId,
    required String userId,
  }) async {
    await _client
        .from(friendshipTable)
        .update({
          'status': 'accepted',
          'accepted_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', friendshipId)
        .eq('addressee_id', userId);
  }

  Future<UserProfile?> _fetchProfile(String userId) async {
    final row = await _client
        .from(profileTable)
        .select()
        .eq('user_id', userId)
        .maybeSingle();
    return row == null ? null : UserProfile.fromJson(row);
  }

  Future<UserProfile?> _fetchProfileByFriendCode(String friendCode) async {
    final row = await _client
        .from(profileTable)
        .select()
        .eq('friend_code', friendCode)
        .maybeSingle();
    return row == null ? null : UserProfile.fromJson(row);
  }

  Future<Map<String, UserProfile>> _fetchProfiles(
      Iterable<String> userIds) async {
    final ids = userIds.toSet().toList(growable: false);
    if (ids.isEmpty) {
      return const {};
    }

    final rows =
        await _client.from(profileTable).select().inFilter('user_id', ids);
    return {
      for (final row in rows.whereType<Map<String, Object?>>())
        UserProfile.fromJson(row).userId: UserProfile.fromJson(row),
    };
  }

  Future<List<Friendship>> _fetchRelatedFriendships(String userId) async {
    final requesterRows =
        await _client.from(friendshipTable).select().eq('requester_id', userId);
    final addresseeRows =
        await _client.from(friendshipTable).select().eq('addressee_id', userId);
    final byId = <String, Friendship>{};
    for (final row in [
      ...requesterRows.whereType<Map<String, Object?>>(),
      ...addresseeRows.whereType<Map<String, Object?>>(),
    ]) {
      final friendship = Friendship.fromJson(row);
      if (friendship.id.isNotEmpty) {
        byId[friendship.id] = friendship;
      }
    }
    return byId.values.toList(growable: false);
  }

  Future<Friendship?> _findFriendshipBetween(
    String firstUserId,
    String secondUserId,
  ) async {
    final rows = await _fetchRelatedFriendships(firstUserId);
    for (final friendship in rows) {
      final otherId = friendship.otherUserId(firstUserId);
      if (otherId == secondUserId) {
        return friendship;
      }
    }
    return null;
  }
}

const _friendCodeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

String _generateFriendCode() {
  final random = Random.secure();
  return List.generate(
    7,
    (_) => _friendCodeAlphabet[random.nextInt(_friendCodeAlphabet.length)],
  ).join();
}

String _normalizeDisplayName(String value) {
  final trimmed = value.trim();
  return trimmed.isEmpty ? '하늘' : trimmed;
}

String _normalizeFriendCode(String value) {
  return value.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
}

bool _looksLikeUniqueViolation(Object error) {
  final text = error.toString().toLowerCase();
  return text.contains('duplicate') ||
      text.contains('unique') ||
      text.contains('23505');
}
