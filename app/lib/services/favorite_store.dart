import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 즐겨찾기 stationId 목록 — 로컬 저장 (F5)
/// ValueNotifier라 하트 토글이 지도·패널 어디서든 즉시 반영된다.
class FavoriteStore extends ValueNotifier<Set<String>> {
  static final FavoriteStore instance = FavoriteStore._();
  FavoriteStore._() : super({});

  static const _key = 'favorite_station_ids';
  SharedPreferences? _prefs;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    value = (_prefs!.getStringList(_key) ?? []).toSet();
  }

  bool contains(String stationId) => value.contains(stationId);

  Future<void> toggle(String stationId) async {
    final next = Set<String>.from(value);
    next.contains(stationId) ? next.remove(stationId) : next.add(stationId);
    value = next;
    await _prefs?.setStringList(_key, next.toList());
  }
}
