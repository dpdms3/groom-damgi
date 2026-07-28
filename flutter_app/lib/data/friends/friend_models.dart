class UserProfile {
  const UserProfile({
    required this.userId,
    required this.displayName,
    required this.friendCode,
  });

  factory UserProfile.fromJson(Map<String, Object?> json) {
    return UserProfile(
      userId: json['user_id'] as String? ?? '',
      displayName: json['display_name'] as String? ?? '하늘',
      friendCode: json['friend_code'] as String? ?? '',
    );
  }

  final String userId;
  final String displayName;
  final String friendCode;
}

class Friendship {
  const Friendship({
    required this.id,
    required this.requesterId,
    required this.addresseeId,
    required this.status,
    required this.createdAt,
    this.acceptedAt,
  });

  factory Friendship.fromJson(Map<String, Object?> json) {
    return Friendship(
      id: json['id'] as String? ?? '',
      requesterId: json['requester_id'] as String? ?? '',
      addresseeId: json['addressee_id'] as String? ?? '',
      status: json['status'] as String? ?? 'pending',
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      acceptedAt: DateTime.tryParse(json['accepted_at'] as String? ?? ''),
    );
  }

  final String id;
  final String requesterId;
  final String addresseeId;
  final String status;
  final DateTime createdAt;
  final DateTime? acceptedAt;

  bool get isPending => status == 'pending';
  bool get isAccepted => status == 'accepted';

  String otherUserId(String currentUserId) {
    return requesterId == currentUserId ? addresseeId : requesterId;
  }
}

class FriendListItem {
  const FriendListItem({
    required this.friendship,
    required this.profile,
  });

  final Friendship friendship;
  final UserProfile profile;
}

class FriendDashboard {
  const FriendDashboard({
    required this.myProfile,
    required this.friends,
    required this.receivedRequests,
    required this.sentRequests,
  });

  final UserProfile myProfile;
  final List<FriendListItem> friends;
  final List<FriendListItem> receivedRequests;
  final List<FriendListItem> sentRequests;
}
