// bikeseoul.com 내부 엔드포인트 (비공식) — 유일하게 일반/새싹 구분을 제공하는 실시간 주 소스
// 언제든 깨질 수 있으므로 호출부(collector)에서 공식 bikeList로 폴백한다.
const URL = process.env.BIKESEOUL_URL || 'https://www.bikeseoul.com/app/station/getStationRealtimeStatus.do';

async function fetchRealtime() {
  const res = await fetch(URL, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: 'stationGrpSeq=ALL',
    signal: AbortSignal.timeout(20000),
  });
  if (!res.ok) throw new Error(`bikeseoul HTTP ${res.status}`);

  const data = await res.json();
  if (!Array.isArray(data.realtimeList) || data.realtimeList.length === 0) {
    throw new Error('bikeseoul 응답에 realtimeList 없음 (구조 변경 가능성)');
  }
  return data.realtimeList;
}

module.exports = { fetchRealtime };
