import 'ai_analysis_result.dart';
import 'cloud_dex_entry.dart';
import 'sky_score.dart';

class SkyCapture {
  const SkyCapture({
    required this.id,
    required this.capturedAt,
    required this.cloudType,
    required this.cloudName,
    required this.confidence,
    required this.description,
    required this.locationLabel,
    required this.score,
    this.similarShape,
    this.photoDataUrl,
  });

  factory SkyCapture.fromAnalysis({
    required String id,
    required DateTime capturedAt,
    required String locationLabel,
    required AiAnalysisResult analysis,
    String? photoDataUrl,
  }) {
    final cloudType = analysis.cloudType;
    if (!analysis.isSkyPhoto || cloudType == null) {
      throw ArgumentError(
        'SkyCapture can only be created from a valid sky photo analysis.',
      );
    }

    return SkyCapture(
      id: id,
      capturedAt: capturedAt,
      cloudType: cloudType,
      cloudName: analysis.cloudName,
      confidence: analysis.confidence,
      description: analysis.description,
      similarShape: analysis.similarShape,
      locationLabel: locationLabel,
      score: SkyScore(
        total: analysis.scoreTotal,
        composition: analysis.scoreComposition,
        color: analysis.scoreColor,
        sharpness: analysis.scoreSharpness,
      ),
      photoDataUrl: photoDataUrl,
    );
  }

  factory SkyCapture.fromJson(Map<String, Object?> json) {
    final scoreJson = json['score'];
    final cloudType = CloudType.values.byName(
      json['cloudType'] as String? ?? CloudType.cumulus.name,
    );
    return SkyCapture(
      id: json['id'] as String? ?? '',
      capturedAt: DateTime.tryParse(json['capturedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      cloudType: cloudType,
      cloudName: json['cloudName'] as String? ?? cloudType.name,
      confidence: _readDouble(json['confidence']),
      description: json['description'] as String? ?? '',
      similarShape: json['similarShape'] as String?,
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
  final String cloudName;
  final double confidence;
  final String description;
  final String? similarShape;
  final String locationLabel;
  final SkyScore score;
  final String? photoDataUrl;

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'capturedAt': capturedAt.toIso8601String(),
      'cloudType': cloudType.name,
      'cloudName': cloudName,
      'confidence': confidence,
      'description': description,
      'similarShape': similarShape,
      'locationLabel': locationLabel,
      'score': score.toJson(),
      'photoDataUrl': photoDataUrl,
    };
  }
}

double _readDouble(Object? value) {
  if (value is double) {
    return value;
  }
  if (value is int) {
    return value.toDouble();
  }
  if (value is num) {
    return value.toDouble();
  }
  return 0;
}
