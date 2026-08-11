import 'package:flutter/material.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';

import 'screens/splash_screen.dart';
import 'services/api_config.dart';
import 'services/favorite_store.dart';
import 'services/search_history_store.dart';
import 'services/theme_store.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  // 네이티브 스플래시를 첫 화면 준비(업데이트 확인)까지 유지
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  await FavoriteStore.instance.init();
  await SearchHistoryStore.instance.init();
  await ThemeStore.instance.init();
  await FlutterNaverMap().init(
    clientId: ApiConfig.naverMapClientId,
    onAuthFailed: (ex) => debugPrint('네이버 지도 인증 실패: $ex'),
  );

  runApp(const SeoulBikeApp());
}

class SeoulBikeApp extends StatelessWidget {
  const SeoulBikeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeStore.instance,
      builder: (context, mode, _) => MaterialApp(
        title: '따릉이',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode, // F12 다크모드 — 설정에서 변경 (기본: 시스템)
        home: const SplashGate(),
      ),
    );
  }
}
