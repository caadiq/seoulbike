import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 테마 모드 (시스템/라이트/다크) — 설정 화면에서 변경, 로컬 저장
class ThemeStore extends ValueNotifier<ThemeMode> {
  static final ThemeStore instance = ThemeStore._();
  ThemeStore._() : super(ThemeMode.system);

  static const _key = 'theme_mode';
  SharedPreferences? _prefs;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final saved = _prefs!.getString(_key);
    value = ThemeMode.values.firstWhere(
      (m) => m.name == saved,
      orElse: () => ThemeMode.system,
    );
  }

  Future<void> set(ThemeMode mode) async {
    value = mode;
    await _prefs?.setString(_key, mode.name);
  }
}
