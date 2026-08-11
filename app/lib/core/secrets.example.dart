/// `lib/core/secrets.dart`의 템플릿.
/// 이 파일을 secrets.dart로 복사한 뒤 실제 값을 채워 넣으면 빌드된다.
class Secrets {
  /// 백엔드 API 보호 키 (backend/.env 의 APP_KEY와 동일한 값)
  static const String appKey = 'YOUR_APP_KEY';

  /// 네이버 지도 Client ID (NCP 콘솔 — 패키지명 제한 필수)
  static const String naverMapClientId = 'YOUR_NAVER_MAP_CLIENT_ID';

  /// Otto OTA 배포 서버 read 보호 키 (Otto 백엔드 .env의 APP_API_KEY)
  static const String ottoAppKey = 'YOUR_OTTO_APP_KEY';
}
