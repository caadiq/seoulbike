// 메모리 스토어 — 대여소 전체(~3,200건, 실측 1.5MB)를 Map으로 상주.
// 갱신은 항상 새 Map으로 교체(이중 버퍼)해서 조회 중인 요청과 충돌하지 않게 한다.
const { haversine } = require('../lib/haversine');

const HISTORY_HOURS = 48; // 대여소당 보관할 시간별 스냅샷 수

const state = {
  stations: new Map(), // stationId → station
  byName: new Map(), // 정규화된 RENT_ID_NM → stationId (이용통계 이름 매칭용)
  popular: [], // 전일 대여 건수 상위 [{ stationId, rentCnt }]
  usageDate: null, // 인기 랭킹 기준일 (yyyy-MM-dd)
  history: new Map(), // stationId → [{ t: 'yyyyMMddHH', cnt }] (시간순)
  historyHours: new Set(), // 이미 수집한 시각 (중복 수집 방지)
  masterAt: null,
  realtimeAt: null,
  usageAt: null,
  realtimeSource: null, // 'bikeseoul' | 'official'
};

const norm = (s) => (s ?? '').replace(/\s+/g, ' ').trim();
const int = (v) => (Number.isFinite(parseInt(v)) ? parseInt(v) : 0);

// ── 수집기가 호출하는 병합 함수들 ──────────────────────────────

function applyMaster(rows) {
  const next = new Map(state.stations);
  for (const r of rows) {
    const id = r.RENT_ID;
    if (!id) continue;
    const prev = next.get(id) ?? {};
    next.set(id, {
      ...prev,
      stationId: id,
      stationNo: r.RENT_NO,
      stationNm: r.RENT_NM,
      rentIdNm: r.RENT_ID_NM, // "108. 서교동 사거리" — 이용통계 매칭 키
      district: r.STA_LOC,
      addr1: r.STA_ADD1,
      addr2: r.STA_ADD2,
      lat: parseFloat(r.STA_LAT),
      lon: parseFloat(r.STA_LONG),
      rackCnt: prev.rackCnt ?? int(r.HOLD_NUM), // 실시간 rackTotCnt가 더 신선하므로 없을 때만
    });
  }
  state.stations = next;
  state.byName = new Map(
    [...next.values()].filter((s) => s.rentIdNm).map((s) => [norm(s.rentIdNm), s.stationId])
  );
  state.masterAt = new Date();
  return next.size;
}

// 비공식(bikeseoul) 실시간 — 일반/새싹 구분 제공
function applyRealtime(list) {
  const next = new Map(state.stations);
  for (const r of list) {
    const id = r.stationId;
    if (!id) continue;
    const general = int(r.parkingQRBikeCnt);
    const saessak = int(r.parkingELECBikeCnt); // 필드명과 달리 새싹 따릉이 (전기 아님)
    const base = next.get(id) ?? seedFromRealtime(r);
    next.set(id, {
      ...base,
      rackCnt: int(r.rackTotCnt) || base.rackCnt || 0,
      generalBikeCnt: general,
      saessakBikeCnt: saessak,
      totalBikeCnt: general + saessak,
      updatedAt: new Date(),
    });
  }
  state.stations = next;
  state.realtimeAt = new Date();
  state.realtimeSource = 'bikeseoul';
  return list.length;
}

// 공식(bikeList) 폴백 — 총수만, 종류 구분 상실
function applyOfficialRealtime(rows) {
  const next = new Map(state.stations);
  for (const r of rows) {
    const id = r.stationId;
    if (!id) continue;
    const base = next.get(id) ?? seedFromRealtime(r);
    next.set(id, {
      ...base,
      rackCnt: int(r.rackTotCnt) || base.rackCnt || 0,
      generalBikeCnt: null,
      saessakBikeCnt: null,
      totalBikeCnt: int(r.parkingBikeTotCnt),
      updatedAt: new Date(),
    });
  }
  state.stations = next;
  state.realtimeAt = new Date();
  state.realtimeSource = 'official';
  return rows.length;
}

// 마스터에 아직 없는 대여소를 실시간 응답만으로 임시 구성 (다음 마스터 수집 때 보강됨)
function seedFromRealtime(r) {
  return {
    stationId: r.stationId,
    stationNo: null,
    stationNm: norm(r.stationName).replace(/^\d+\.\s*/, ''),
    rentIdNm: norm(r.stationName),
    district: null,
    addr1: null,
    addr2: null,
    lat: parseFloat(r.stationLatitude),
    lon: parseFloat(r.stationLongitude),
    rackCnt: 0,
  };
}

// 일별 이용통계 → 인기 랭킹 + 대여소별 전일 대여 건수. 매칭 통계를 반환한다.
function applyUsage(rows, dateLabel) {
  const next = new Map(state.stations);
  const ranking = [];
  let matched = 0;
  for (const r of rows) {
    const id = state.byName.get(norm(r.RENT_NM));
    if (!id || !next.has(id)) continue;
    matched++;
    const rentCnt = int(r.RENT_CNT);
    next.set(id, { ...next.get(id), yesterdayRentCnt: rentCnt });
    ranking.push({ stationId: id, rentCnt });
  }
  ranking.sort((a, b) => b.rentCnt - a.rentCnt);
  state.stations = next;
  state.popular = ranking.slice(0, 100);
  state.usageDate = dateLabel;
  state.usageAt = new Date();
  return { total: rows.length, matched };
}

// 시간별 스냅샷 병합 (그래프용). t = 'yyyyMMddHH' (KST)
function applyHistory(t, rows) {
  if (state.historyHours.has(t)) return 0;
  state.historyHours.add(t);
  for (const r of rows) {
    const id = r.stationId;
    if (!id) continue;
    const list = state.history.get(id) ?? [];
    list.push({ t, cnt: int(r.parkingBikeTotCnt) });
    list.sort((a, b) => a.t.localeCompare(b.t));
    if (list.length > HISTORY_HOURS) list.splice(0, list.length - HISTORY_HOURS);
    state.history.set(id, list);
  }
  // 오래된 시각 키 정리
  if (state.historyHours.size > HISTORY_HOURS + 8) {
    const sorted = [...state.historyHours].sort();
    for (const old of sorted.slice(0, sorted.length - HISTORY_HOURS)) {
      state.historyHours.delete(old);
    }
  }
  return rows.length;
}

const historyOf = (stationId) => state.history.get(stationId) ?? [];

// ── 조회 (2단계 REST API에서 사용) ──────────────────────────────

function nearby(lat, lon, radius) {
  const out = [];
  for (const s of state.stations.values()) {
    if (!Number.isFinite(s.lat) || !Number.isFinite(s.lon)) continue;
    const distance = haversine(lat, lon, s.lat, s.lon);
    if (distance <= radius) out.push({ ...s, distance: Math.round(distance) });
  }
  return out.sort((a, b) => a.distance - b.distance);
}

function search(q) {
  const query = norm(q).toLowerCase();
  if (!query) return [];
  const out = [];
  for (const s of state.stations.values()) {
    const hay = `${s.stationNo ?? ''} ${s.stationNm ?? ''} ${s.addr1 ?? ''} ${s.addr2 ?? ''}`.toLowerCase();
    if (hay.includes(query)) out.push(s);
  }
  return out;
}

const get = (id) => state.stations.get(id);
const ready = () => Boolean(state.masterAt && state.realtimeAt);

function stats() {
  let withRealtime = 0;
  for (const s of state.stations.values()) if (s.updatedAt) withRealtime++;
  return {
    stations: state.stations.size,
    withRealtime,
    popular: state.popular.length,
    usageDate: state.usageDate,
    historyHours: state.historyHours.size,
    realtimeSource: state.realtimeSource,
    masterAt: state.masterAt,
    realtimeAt: state.realtimeAt,
    usageAt: state.usageAt,
  };
}

module.exports = {
  applyMaster,
  applyRealtime,
  applyOfficialRealtime,
  applyUsage,
  applyHistory,
  historyOf,
  nearby,
  search,
  get,
  ready,
  stats,
  state,
};
