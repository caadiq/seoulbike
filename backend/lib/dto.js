// 대여소 → API 응답 DTO 변환
const { haversine } = require('./haversine');

// Date → "2026-07-07T13:00:30+09:00" (KST)
function kstIso(date) {
  if (!date) return null;
  return new Date(date.getTime() + 9 * 3600e3).toISOString().replace(/\.\d{3}Z$/, '+09:00');
}

function toDto(s, my = {}) {
  const hasRealtime = s.updatedAt != null;
  const rackCnt = s.rackCnt ?? 0;
  const total = hasRealtime ? s.totalBikeCnt : null;
  const distance =
    Number.isFinite(my.lat) && Number.isFinite(my.lon) && Number.isFinite(s.lat) && Number.isFinite(s.lon)
      ? Math.round(haversine(my.lat, my.lon, s.lat, s.lon))
      : (s.distance ?? null);

  return {
    stationId: s.stationId,
    stationNo: s.stationNo,
    stationNm: s.stationNm,
    district: s.district,
    addr1: s.addr1,
    addr2: s.addr2,
    lat: s.lat,
    lon: s.lon,
    rackCnt,
    generalBikeCnt: hasRealtime ? s.generalBikeCnt : null, // 공식 폴백 중엔 null (총수만 제공)
    saessakBikeCnt: hasRealtime ? s.saessakBikeCnt : null,
    totalBikeCnt: total,
    emptyRackCnt: total != null ? Math.max(0, rackCnt - total) : null,
    occupancyRate: total != null && rackCnt > 0 ? Math.round((total / rackCnt) * 100) : null,
    yesterdayRentCnt: s.yesterdayRentCnt ?? null,
    distance,
    updatedAt: kstIso(s.updatedAt),
  };
}

module.exports = { toDto, kstIso };
