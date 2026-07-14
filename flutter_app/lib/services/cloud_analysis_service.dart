import '../data/models/ai_analysis_result.dart';

abstract class CloudAnalysisService {
  Future<AiAnalysisResult> analyze({
    required String? photoDataUrl,
    required DateTime capturedAt,
  });
}
