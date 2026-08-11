/// 대여소 — 백엔드 DTO(docs/DESIGN.md §5.1)와 1:1
class Station {
  final String stationId;
  final String? stationNo;
  final String stationNm;
  final String? district;
  final String? addr1;
  final String? addr2;
  final double lat;
  final double lon;
  final int rackCnt;
  final int? generalBikeCnt; // 공식 폴백 중엔 null
  final int? saessakBikeCnt;
  final int? totalBikeCnt;
  final int? emptyRackCnt;
  final int? occupancyRate;
  final int? yesterdayRentCnt;
  final int? rentCnt; // 인기 랭킹 응답의 전일 대여 건수
  final int? distance; // m
  final DateTime? updatedAt;

  const Station({
    required this.stationId,
    this.stationNo,
    required this.stationNm,
    this.district,
    this.addr1,
    this.addr2,
    required this.lat,
    required this.lon,
    required this.rackCnt,
    this.generalBikeCnt,
    this.saessakBikeCnt,
    this.totalBikeCnt,
    this.emptyRackCnt,
    this.occupancyRate,
    this.yesterdayRentCnt,
    this.rentCnt,
    this.distance,
    this.updatedAt,
  });

  factory Station.fromJson(Map<String, dynamic> json) {
    return Station(
      stationId: json['stationId'] as String,
      stationNo: json['stationNo'] as String?,
      stationNm: (json['stationNm'] ?? '') as String,
      district: json['district'] as String?,
      addr1: json['addr1'] as String?,
      addr2: json['addr2'] as String?,
      lat: (json['lat'] as num).toDouble(),
      lon: (json['lon'] as num).toDouble(),
      rackCnt: (json['rackCnt'] as num?)?.toInt() ?? 0,
      generalBikeCnt: (json['generalBikeCnt'] as num?)?.toInt(),
      saessakBikeCnt: (json['saessakBikeCnt'] as num?)?.toInt(),
      totalBikeCnt: (json['totalBikeCnt'] as num?)?.toInt(),
      emptyRackCnt: (json['emptyRackCnt'] as num?)?.toInt(),
      occupancyRate: (json['occupancyRate'] as num?)?.toInt(),
      yesterdayRentCnt: (json['yesterdayRentCnt'] as num?)?.toInt(),
      rentCnt: (json['rentCnt'] as num?)?.toInt(),
      distance: (json['distance'] as num?)?.toInt(),
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'] as String)
          : null,
    );
  }
}
