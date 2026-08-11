// 백엔드 API 설정.
// 비밀값(appKey · 네이버 지도 Client ID)은 git에 올리지 않는 core/secrets.dart에 둔다.
import '../core/secrets.dart';

abstract class ApiConfig {
  static const String baseUrl = 'https://seoulbike.caadiq.co.kr/api';
  static const String appKey = Secrets.appKey;
  static const String naverMapClientId = Secrets.naverMapClientId;
}
