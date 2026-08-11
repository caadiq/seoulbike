import 'package:geolocator/geolocator.dart';

/// 위치 권한 + 현재 위치. 실패 시 null을 반환하고 호출부가 기본 위치로 처리한다.
class LocationService {
  /// 권한 요청 포함. 거부/비활성 시 false
  static Future<bool> ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always;
  }

  static Future<Position?> current() async {
    try {
      if (!await ensurePermission()) return null;
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      ).timeout(const Duration(seconds: 8));
    } catch (_) {
      return null;
    }
  }

  /// 마지막 알려진 위치를 즉시 반환 (없을 때만 GPS 대기) — 목록 카드용 빠른 경로
  static Future<Position?> lastKnownOrCurrent() async {
    try {
      if (!await ensurePermission()) return null;
      return await Geolocator.getLastKnownPosition() ?? await current();
    } catch (_) {
      return null;
    }
  }
}
