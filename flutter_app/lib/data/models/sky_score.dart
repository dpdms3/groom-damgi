class SkyScore {
  const SkyScore({
    required this.total,
    required this.composition,
    required this.color,
    required this.sharpness,
  });

  factory SkyScore.fromJson(Map<String, Object?> json) {
    return SkyScore(
      total: _readInt(json['total']),
      composition: _readInt(json['composition']),
      color: _readInt(json['color']),
      sharpness: _readInt(json['sharpness']),
    );
  }

  final int total;
  final int composition;
  final int color;
  final int sharpness;

  Map<String, Object?> toJson() {
    return {
      'total': total,
      'composition': composition,
      'color': color,
      'sharpness': sharpness,
    };
  }
}

int _readInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.round();
  }
  return 0;
}
