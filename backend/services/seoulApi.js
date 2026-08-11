// 서울 열린데이터광장 API 클라이언트
// 공통 형식: http://openapi.seoul.go.kr:8088/{KEY}/json/{SERVICE}/{START}/{END}/[{EXTRA}/]
const BASE = 'http://openapi.seoul.go.kr:8088';
const PAGE_SIZE = 1000; // 한 번에 최대 1,000건
const MAX_PAGES = 10; // 폭주 방지

async function call(service, start, end, extra) {
  const key = process.env.SEOUL_API_KEY;
  const url = `${BASE}/${key}/json/${service}/${start}/${end}/` + (extra ? `${extra}/` : '');
  const res = await fetch(url, { signal: AbortSignal.timeout(20000) });
  if (!res.ok) throw new Error(`${service} HTTP ${res.status}`);

  const data = await res.json();
  // 정상: { "<서비스별 루트>": { list_total_count, RESULT: { CODE: "INFO-000" }, row: [...] } }
  // 오류: { RESULT: { CODE: "ERROR-xxx", MESSAGE } } (루트 없이 바로)
  const rootKey = Object.keys(data).find((k) => k !== 'RESULT');
  const root = rootKey ? data[rootKey] : null;
  const result = root?.RESULT ?? data.RESULT;
  if (result?.CODE !== 'INFO-000') {
    throw new Error(`${service} API 오류: ${result?.CODE ?? '알 수 없음'} ${result?.MESSAGE ?? ''}`.trim());
  }
  return root.row ?? [];
}

// 마지막 페이지(row < PAGE_SIZE)가 나올 때까지 분할 호출
async function fetchAll(service, extra) {
  const all = [];
  for (let page = 0; page < MAX_PAGES; page++) {
    const start = page * PAGE_SIZE + 1;
    const rows = await call(service, start, start + PAGE_SIZE - 1, extra);
    all.push(...rows);
    if (rows.length < PAGE_SIZE) break;
  }
  return all;
}

// 대여소 마스터 (주소·자치구·좌표·거치대수)
const fetchStationMaster = () => fetchAll('tbCycleStationInfo');

// 일별 대여/반납 건수 (stationId 없음 — RENT_NM으로 이름 매칭 필요, 1~2일 지연)
const fetchDailyUsage = (yyyymmdd) => fetchAll('tbCycleUseStatus', yyyymmdd);

// 공식 실시간 (총수만, 일반/새싹 구분 없음) — 비공식 실패 시 폴백 전용
const fetchOfficialRealtime = () => fetchAll('bikeList');

// 시간별 재고 스냅샷 (최근 7일 제공) — 시간대별 그래프용
const fetchHourlySnapshot = (yyyymmddhh) => fetchAll('bikeListHist', yyyymmddhh);

module.exports = {
  fetchStationMaster,
  fetchDailyUsage,
  fetchOfficialRealtime,
  fetchHourlySnapshot,
};
