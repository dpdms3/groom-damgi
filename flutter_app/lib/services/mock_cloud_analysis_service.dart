import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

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

    final isSkyPhoto = await _looksLikeSkyPhoto(photoDataUrl);
    if (!isSkyPhoto) {
      return const AiAnalysisResult(
        isSkyPhoto: false,
        cloudType: null,
        cloudName: '',
        confidence: 0,
        description: '하늘이나 구름이 충분히 보이지 않는 사진이에요.',
        scoreTotal: 0,
        scoreComposition: 0,
        scoreColor: 0,
        scoreSharpness: 0,
      );
    }

    final hour = capturedAt.hour;
    if (hour >= 17 || hour <= 5) {
      return const AiAnalysisResult(
        isSkyPhoto: true,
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
      isSkyPhoto: true,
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

Future<bool> _looksLikeSkyPhoto(String? photoDataUrl) async {
  final bytes = _decodeDataUrl(photoDataUrl);
  if (bytes == null || bytes.isEmpty) {
    return false;
  }

  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (byteData == null) {
      return false;
    }

    final width = image.width;
    final height = image.height;
    final data = byteData.buffer.asUint8List();
    final xStep = (width / 32).ceil().clamp(1, 64);
    final yStep = (height / 32).ceil().clamp(1, 64);
    var samples = 0;
    var upperSamples = 0;
    var skyColorSamples = 0;
    var upperSkyColorSamples = 0;
    var cloudSupportSamples = 0;

    for (var y = 0; y < height; y += yStep) {
      for (var x = 0; x < width; x += xStep) {
        final offset = (y * width + x) * 4;
        final r = data[offset];
        final g = data[offset + 1];
        final b = data[offset + 2];
        final isUpperHalf = y < height * 0.62;
        final isSkyColor =
            _isBlueSkyPixel(r, g, b) || _isSunsetSkyPixel(r, g, b);
        final isCloudSupport = _isCloudLikePixel(r, g, b);

        samples += 1;
        if (isUpperHalf) {
          upperSamples += 1;
        }
        if (isSkyColor) {
          skyColorSamples += 1;
          if (isUpperHalf) {
            upperSkyColorSamples += 1;
          }
        }
        if (isCloudSupport) {
          cloudSupportSamples += 1;
        }
      }
    }

    image.dispose();
    if (samples == 0 || upperSamples == 0) {
      return false;
    }

    final skyColorRatio = skyColorSamples / samples;
    final upperSkyColorRatio = upperSkyColorSamples / upperSamples;
    final cloudSupportRatio = cloudSupportSamples / samples;

    final hasClearSkySignal =
        skyColorRatio >= 0.12 || upperSkyColorRatio >= 0.16;
    final hasSkyWithCloudSignal =
        skyColorRatio >= 0.06 && cloudSupportRatio >= 0.12;

    return hasClearSkySignal || hasSkyWithCloudSignal;
  } catch (_) {
    return false;
  }
}

Uint8List? _decodeDataUrl(String? photoDataUrl) {
  if (photoDataUrl == null || photoDataUrl.isEmpty) {
    return null;
  }

  final commaIndex = photoDataUrl.indexOf(',');
  final base64Part =
      commaIndex == -1 ? photoDataUrl : photoDataUrl.substring(commaIndex + 1);
  try {
    return base64Decode(base64Part);
  } catch (_) {
    return null;
  }
}

bool _isBlueSkyPixel(int r, int g, int b) {
  return b > 125 && g > 95 && b >= r + 18 && b >= g + 4;
}

bool _isSunsetSkyPixel(int r, int g, int b) {
  return r > 155 && g > 85 && b > 45 && r >= b + 28;
}

bool _isCloudLikePixel(int r, int g, int b) {
  final maxChannel = _max3(r, g, b);
  final minChannel = _min3(r, g, b);
  final brightness = (r + g + b) / 3;
  return brightness > 196 && maxChannel - minChannel < 48;
}

int _max3(int a, int b, int c) {
  final ab = a > b ? a : b;
  return ab > c ? ab : c;
}

int _min3(int a, int b, int c) {
  final ab = a < b ? a : b;
  return ab < c ? ab : c;
}
