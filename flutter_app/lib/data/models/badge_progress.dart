class BadgeProgress {
  const BadgeProgress({
    required this.badgeId,
    required this.earned,
    this.earnedAt,
  });

  factory BadgeProgress.fromJson(Map<String, Object?> json) {
    return BadgeProgress(
      badgeId: json['badgeId'] as String? ?? '',
      earned: json['earned'] as bool? ?? false,
      earnedAt: DateTime.tryParse(json['earnedAt'] as String? ?? ''),
    );
  }

  final String badgeId;
  final bool earned;
  final DateTime? earnedAt;

  Map<String, Object?> toJson() {
    return {
      'badgeId': badgeId,
      'earned': earned,
      'earnedAt': earnedAt?.toIso8601String(),
    };
  }
}
