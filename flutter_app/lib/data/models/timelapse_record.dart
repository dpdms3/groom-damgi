enum TimelapseType {
  weekly,
  seasonal,
  yearly,
}

class TimelapseRecord {
  const TimelapseRecord({
    required this.id,
    required this.type,
    required this.title,
    required this.rangeLabel,
    required this.periodStart,
    required this.periodEnd,
    required this.captureIds,
    required this.framePhotoDataUrls,
    required this.thumbnailPhotoDataUrl,
    required this.coverCloudType,
    required this.createdAt,
  });

  factory TimelapseRecord.fromJson(Map<String, Object?> json) {
    return TimelapseRecord(
      id: json['id'] as String? ?? '',
      type: _readTimelapseType(json['type']),
      title: json['title'] as String? ?? '',
      rangeLabel: json['rangeLabel'] as String? ?? '',
      periodStart: _readDateOnly(json['periodStart']),
      periodEnd: _readDateOnly(json['periodEnd']),
      captureIds: _readStringList(json['captureIds']),
      framePhotoDataUrls: _readStringList(json['framePhotoDataUrls']),
      thumbnailPhotoDataUrl: json['thumbnailPhotoDataUrl'] as String? ?? '',
      coverCloudType: json['coverCloudType'] as String? ?? '',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  final String id;
  final TimelapseType type;
  final String title;
  final String rangeLabel;
  final DateTime periodStart;
  final DateTime periodEnd;
  final List<String> captureIds;
  final List<String> framePhotoDataUrls;
  final String thumbnailPhotoDataUrl;
  final String coverCloudType;
  final DateTime createdAt;

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'type': type.name,
      'title': title,
      'rangeLabel': rangeLabel,
      'periodStart': _formatDateOnly(periodStart),
      'periodEnd': _formatDateOnly(periodEnd),
      'captureIds': captureIds,
      'framePhotoDataUrls': framePhotoDataUrls,
      'thumbnailPhotoDataUrl': thumbnailPhotoDataUrl,
      'coverCloudType': coverCloudType,
      'createdAt': createdAt.toIso8601String(),
    };
  }
}

TimelapseType _readTimelapseType(Object? value) {
  final name = value is String ? value : '';
  for (final type in TimelapseType.values) {
    if (type.name == name) {
      return type;
    }
  }
  return TimelapseType.weekly;
}

DateTime _readDateOnly(Object? value) {
  final parsed = DateTime.tryParse(value as String? ?? '');
  if (parsed == null) {
    return DateTime.fromMillisecondsSinceEpoch(0);
  }
  return DateTime(parsed.year, parsed.month, parsed.day);
}

String _formatDateOnly(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

List<String> _readStringList(Object? value) {
  if (value is! List) {
    return const [];
  }
  return value
      .whereType<String>()
      .where((item) => item.trim().isNotEmpty)
      .toList(growable: false);
}
