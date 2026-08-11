import 'package:flutter/material.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';

import '../update/update_dialog.dart';
import '../update/update_info.dart';
import '../update/update_service.dart';
import 'map_screen.dart';

/// 첫 진입 게이트: **네이티브 스플래시를 유지한 채** Otto 업데이트를 확인한다.
/// 새 버전이 있으면 스플래시 제거 후 다이얼로그(강제면 진입 차단), 없으면 지도 홈으로.
class SplashGate extends StatefulWidget {
  const SplashGate({super.key});

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _boot());
  }

  Future<void> _boot() async {
    UpdateInfo? info;
    try {
      info = await UpdateService().checkForUpdate();
    } catch (_) {
      // 네트워크 등 실패는 무시하고 진입
    }
    if (!mounted) return;

    FlutterNativeSplash.remove();

    if (info != null) {
      await showUpdateDialog(context, info);
    }
    if (!mounted) return;
    Navigator.of(
      context,
    ).pushReplacement(MaterialPageRoute(builder: (_) => const MapScreen()));
  }

  @override
  Widget build(BuildContext context) {
    // 네이티브 스플래시가 이 위를 덮고 있으므로 배경색만 맞춰둔다
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: const SizedBox.shrink(),
    );
  }
}
