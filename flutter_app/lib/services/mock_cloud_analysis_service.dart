import '../data/models/ai_analysis_result.dart';
import '../data/models/cloud_dex_entry.dart';
import 'cloud_analysis_service.dart';

class MockCloudAnalysisService implements CloudAnalysisService {
  const MockCloudAnalysisService();

  @override
  Future<AiAnalysisResult> analyze({
    required String? photoDataUrl,
    required DateTime capturedAt,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 450));

    final hour = capturedAt.hour;
    if (hour >= 17 || hour <= 5) {
      return const AiAnalysisResult(
        cloudType: CloudType.sunset,
        cloudName: '노을하늘',
        confidence: 0.88,
        description: '해가 낮게 기울며 구름 아래로 따뜻한 색이 번진 하늘이에요.',
        scoreTotal: 91,
        scoreComposition: 88,
        scoreColor: 96,
        scoreSharpness: 89,
      );
    }

    return const AiAnalysisResult(
      cloudType: CloudType.cat,
      cloudName: '고양이구름',
      confidence: 0.86,
      description: '둥근 구름 덩어리의 윤곽이 고양이처럼 보여 특별한 모양 구름으로 기록했어요.',
      similarShape: '고양이',
      scoreTotal: 92,
      scoreComposition: 88,
      scoreColor: 95,
      scoreSharpness: 91,
    );
  }
}
