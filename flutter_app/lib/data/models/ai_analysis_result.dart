import 'cloud_dex_entry.dart';

class AiAnalysisResult {
  const AiAnalysisResult({
    required this.isSkyPhoto,
    required this.cloudType,
    required this.cloudName,
    required this.confidence,
    required this.description,
    required this.scoreTotal,
    required this.scoreComposition,
    required this.scoreColor,
    required this.scoreSharpness,
    this.similarShape,
  });

  factory AiAnalysisResult.fromJson(Map<String, Object?> json) {
    final cloudTypeName = json['cloudType'] as String?;
    return AiAnalysisResult(
      isSkyPhoto: json['isSkyPhoto'] as bool? ?? true,
      cloudType:
          cloudTypeName == null ? null : CloudType.values.byName(cloudTypeName),
      cloudName: json['cloudName'] as String? ?? '',
      confidence: _readDouble(json['confidence']),
      description: json['description'] as String? ?? '',
      similarShape: json['similarShape'] as String?,
      scoreTotal: _readInt(json['scoreTotal']),
      scoreComposition: _readInt(json['scoreComposition']),
      scoreColor: _readInt(json['scoreColor']),
      scoreSharpness: _readInt(json['scoreSharpness']),
    );
  }

  final bool isSkyPhoto;
  final CloudType? cloudType;
  final String cloudName;
  final double confidence;
  final String description;
  final String? similarShape;
  final int scoreTotal;
  final int scoreComposition;
  final int scoreColor;
  final int scoreSharpness;

  Map<String, Object?> toJson() {
    return {
      'isSkyPhoto': isSkyPhoto,
      'cloudType': cloudType?.name,
      'cloudName': cloudName,
      'confidence': confidence,
      'description': description,
      'similarShape': similarShape,
      'scoreTotal': scoreTotal,
      'scoreComposition': scoreComposition,
      'scoreColor': scoreColor,
      'scoreSharpness': scoreSharpness,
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

int _readInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.round();
  }
  return 0;
}
