import 'cloud_dex_entry.dart';
import 'sky_score.dart';

class SkyCapture {
  const SkyCapture({
    required this.id,
    required this.capturedAt,
    required this.cloudType,
    required this.locationLabel,
    required this.score,
    this.photoDataUrl,
  });

  factory SkyCapture.fromJson(Map<String, Object?> json) {
    final scoreJson = json['score'];
    return SkyCapture(
      id: json['id'] as String? ?? '',
      capturedAt: DateTime.tryParse(json['capturedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      cloudType: CloudType.values.byName(
        json['cloudType'] as String? ?? CloudType.cumulus.name,
      ),
      locationLabel: json['locationLabel'] as String? ?? '',
      score: scoreJson is Map<String, Object?>
          ? SkyScore.fromJson(scoreJson)
          : const SkyScore(
              total: 0,
              composition: 0,
              color: 0,
              sharpness: 0,
            ),
      photoDataUrl: json['photoDataUrl'] as String?,
    );
  }

  final String id;
  final DateTime capturedAt;
  final CloudType cloudType;
  final String locationLabel;
  final SkyScore score;
  final String? photoDataUrl;

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'capturedAt': capturedAt.toIso8601String(),
      'cloudType': cloudType.name,
      'locationLabel': locationLabel,
      'score': score.toJson(),
      'photoDataUrl': photoDataUrl,
    };
  }
}
