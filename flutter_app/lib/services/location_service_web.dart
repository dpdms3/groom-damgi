// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;

const unknownLocationLabel = '위치 미확인';

Future<String> resolveCurrentLocationLabel() async {
  try {
    final position = await html.window.navigator.geolocation.getCurrentPosition(
      timeout: const Duration(seconds: 6),
    );
    final coords = position.coords;
    return _nearestKoreanRegionLabel(
      coords?.latitude?.toDouble(),
      coords?.longitude?.toDouble(),
    );
  } catch (_) {
    return unknownLocationLabel;
  }
}

String _nearestKoreanRegionLabel(double? latitude, double? longitude) {
  if (latitude == null || longitude == null) {
    return unknownLocationLabel;
  }

  var nearest = _regionCenters.first;
  var nearestDistance = double.infinity;
  for (final region in _regionCenters) {
    final latitudeDelta = latitude - region.latitude;
    final longitudeDelta = longitude - region.longitude;
    final distance =
        latitudeDelta * latitudeDelta + longitudeDelta * longitudeDelta * 0.72;
    if (distance < nearestDistance) {
      nearest = region;
      nearestDistance = distance;
    }
  }

  return nearest.label;
}

class _RegionCenter {
  const _RegionCenter(this.label, this.latitude, this.longitude);

  final String label;
  final double latitude;
  final double longitude;
}

const _regionCenters = [
  _RegionCenter('서울', 37.5665, 126.9780),
  _RegionCenter('경기', 37.4138, 127.5183),
  _RegionCenter('인천', 37.4563, 126.7052),
  _RegionCenter('강원', 37.8228, 128.1555),
  _RegionCenter('대전', 36.3504, 127.3845),
  _RegionCenter('세종', 36.4800, 127.2890),
  _RegionCenter('충북', 36.8000, 127.7000),
  _RegionCenter('충남', 36.5184, 126.8000),
  _RegionCenter('광주', 35.1595, 126.8526),
  _RegionCenter('전북', 35.7175, 127.1530),
  _RegionCenter('전남', 34.8679, 126.9910),
  _RegionCenter('대구', 35.8714, 128.6014),
  _RegionCenter('경북', 36.4919, 128.8889),
  _RegionCenter('부산', 35.1796, 129.0756),
  _RegionCenter('울산', 35.5384, 129.3114),
  _RegionCenter('경남', 35.4606, 128.2132),
  _RegionCenter('제주', 33.4996, 126.5312),
];
