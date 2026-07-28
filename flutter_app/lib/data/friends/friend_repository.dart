import 'friend_models.dart';

abstract class FriendRepository {
  Future<UserProfile> ensureMyProfile({
    required String userId,
    required String displayName,
  });

  Future<FriendDashboard> fetchDashboard({
    required String userId,
    required String displayName,
  });

  Future<void> sendFriendRequest({
    required String requesterId,
    required String friendCode,
  });

  Future<void> acceptFriendRequest({
    required String friendshipId,
    required String userId,
  });
}
