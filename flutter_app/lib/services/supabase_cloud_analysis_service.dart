import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/models/ai_analysis_result.dart';
import 'cloud_analysis_service.dart';

class SupabaseCloudAnalysisService implements CloudAnalysisService {
  const SupabaseCloudAnalysisService({
    required this.client,
    this.functionName = 'analyze-sky',
  });

  final SupabaseClient client;
  final String functionName;

  @override
  Future<AiAnalysisResult> analyze({
    required String? photoDataUrl,
    required DateTime capturedAt,
  }) async {
    final response = await client.functions.invoke(
      functionName,
      body: {
        'photoDataUrl': photoDataUrl,
        'capturedAt': capturedAt.toIso8601String(),
      },
    );

    final data = response.data;
    if (data is! Map) {
      throw const CloudAnalysisException(
        'Sky analysis function returned an invalid response.',
      );
    }

    try {
      return AiAnalysisResult.fromJson(data.cast<String, Object?>());
    } catch (error, stackTrace) {
      debugPrint('Sky analysis response parsing failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      throw const CloudAnalysisException(
        'Sky analysis function returned an unsupported result.',
      );
    }
  }
}

class CloudAnalysisException implements Exception {
  const CloudAnalysisException(this.message);

  final String message;

  @override
  String toString() => message;
}
