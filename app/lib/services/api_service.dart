import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/station.dart';
import 'api_config.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;
  ApiException(this.statusCode, this.message);
  @override
  String toString() => 'ApiException($statusCode): $message';
}

/// 검색 결과 한 페이지
class SearchPage {
  final int total;
  final bool hasMore;
  final List<Station> stations;
  const SearchPage({
    required this.total,
    required this.hasMore,
    required this.stations,
  });
}

/// 백엔드 API 클라이언트
class ApiService {
  static final ApiService _instance = ApiService._();
  factory ApiService() => _instance;
  ApiService._();

  Future<dynamic> _get(String path, [Map<String, String>? query]) async {
    final uri = Uri.parse(
      '${ApiConfig.baseUrl}$path',
    ).replace(queryParameters: query);
    final res = await http
        .get(uri, headers: {'X-App-Key': ApiConfig.appKey})
        .timeout(const Duration(seconds: 10));
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    if (res.statusCode != 200) {
      throw ApiException(
        res.statusCode,
        (body is Map ? body['error'] : null) ?? '요청 실패',
      );
    }
    return body;
  }

  Future<dynamic> _post(String path, Map<String, dynamic> body) async {
    final res = await http
        .post(
          Uri.parse('${ApiConfig.baseUrl}$path'),
          headers: {
            'X-App-Key': ApiConfig.appKey,
            'Content-Type': 'application/json',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 10));
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    if (res.statusCode != 200) {
      throw ApiException(
        res.statusCode,
        (data is Map ? data['error'] : null) ?? '요청 실패',
      );
    }
    return data;
  }

  /// 반경 내 대여소 (거리순)
  Future<List<Station>> nearby({
    required double lat,
    required double lon,
    required int radius,
  }) async {
    final body = await _get('/stations/nearby', {
      'lat': '$lat',
      'lon': '$lon',
      'radius': '$radius',
    });
    return (body['stations'] as List).map((e) => Station.fromJson(e)).toList();
  }

  /// 이름·번호·주소 검색 (페이징)
  Future<SearchPage> search({
    required String q,
    int page = 0,
    int limit = 20,
    double? lat,
    double? lon,
  }) async {
    final body = await _get('/stations/search', {
      'q': q,
      'page': '$page',
      'limit': '$limit',
      if (lat != null) 'lat': '$lat',
      if (lon != null) 'lon': '$lon',
    });
    return SearchPage(
      total: (body['total'] as num).toInt(),
      hasMore: body['hasMore'] as bool,
      stations: (body['stations'] as List)
          .map((e) => Station.fromJson(e))
          .toList(),
    );
  }

  /// 전일 실이용량 랭킹
  Future<({String? baseDate, List<Station> stations})> popular({
    int limit = 10,
    double? lat,
    double? lon,
  }) async {
    final body = await _get('/stations/popular', {
      'limit': '$limit',
      if (lat != null) 'lat': '$lat',
      if (lon != null) 'lon': '$lon',
    });
    return (
      baseDate: body['baseDate'] as String?,
      stations: (body['stations'] as List)
          .map((e) => Station.fromJson(e))
          .toList(),
    );
  }

  /// 시간별 재고 스냅샷 (최근 48시간) — 시간대별 그래프용
  Future<List<({DateTime at, int cnt})>> history(String stationId) async {
    final body = await _get('/stations/$stationId/history');
    return (body['hours'] as List)
        .map(
          (e) => (
            at: DateTime.parse(e['at'] as String),
            cnt: (e['cnt'] as num).toInt(),
          ),
        )
        .toList();
  }

  /// 즐겨찾기·위젯용 일괄 조회
  Future<List<Station>> byIds(
    List<String> ids, {
    double? lat,
    double? lon,
  }) async {
    if (ids.isEmpty) return [];
    final body = await _post('/stations/by-ids', {
      'ids': ids,
      'lat': ?lat,
      'lon': ?lon,
    });
    return (body['stations'] as List).map((e) => Station.fromJson(e)).toList();
  }
}
