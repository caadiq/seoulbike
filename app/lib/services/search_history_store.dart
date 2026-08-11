import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 최근 검색어 (최대 5개, 로컬 저장) — F6
class SearchHistoryStore extends ValueNotifier<List<String>> {
  static final SearchHistoryStore instance = SearchHistoryStore._();
  SearchHistoryStore._() : super(const []);

  static const _key = 'search_history';
  static const _max = 5;
  SharedPreferences? _prefs;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    value = _prefs!.getStringList(_key) ?? const [];
  }

  /// 중복이면 맨 앞으로 이동, 최대 _max개 유지
  Future<void> add(String term) async {
    final t = term.trim();
    if (t.isEmpty) return;
    final next = [t, ...value.where((e) => e != t)].take(_max).toList();
    value = next;
    await _prefs?.setStringList(_key, next);
  }

  Future<void> remove(String term) async {
    final next = value.where((e) => e != term).toList();
    value = next;
    await _prefs?.setStringList(_key, next);
  }

  Future<void> clear() async {
    value = const [];
    await _prefs?.remove(_key);
  }
}
