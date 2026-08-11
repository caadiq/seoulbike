import 'package:flutter/material.dart';

/// 디자인 토큰 (docs/DESIGN.md §4.1)
/// "그린 = 탈 수 있음" — 브랜드색과 상태색 역할 통일
abstract class AppColors {
  // Bike Green
  static const green = Color(0xFF00C46A);
  static const greenDark = Color(0xFF2EE58A);

  // 마커 상태색
  static const empty = Color(0xFFFF4D4D); // 0대
  static const low = Color(0xFFFFB020); // 1~2대
  static const noData = Color(0xFF9AA6A0); // 실시간 없음

  // 즐겨찾기 하트
  static const heart = Color(0xFFFF5D8F);
  static const heartBg = Color(0x1FFF5D8F);

  // 라이트
  static const ground = Color(0xFFF7F9F5);
  static const surface = Color(0xFFFFFFFF);
  static const ink = Color(0xFF141D17);
  static const ink2 = Color(0xFF5A6960);
  static const line = Color(0xFFE3EAE4);

  // 다크
  static const groundDark = Color(0xFF0E1411);
  static const surfaceDark = Color(0xFF17201A);
  static const inkDark = Color(0xFFE9F0EA);
  static const ink2Dark = Color(0xFFA7B4AB);
  static const lineDark = Color(0xFF26312A);

  /// 자전거 수 → 마커 상태색
  static Color byCount(int? count) {
    if (count == null || count <= 0) return empty;
    if (count <= 2) return low;
    return green;
  }
}
