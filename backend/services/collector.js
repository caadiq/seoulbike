// 수집기 4종 — 마스터(1시간) / 실시간(30초, 폴백) / 시간별 스냅샷(1시간) / 이용통계(1일 1회)
const cron = require('node-cron');
const seoulApi = require('./seoulApi');
const bikeseoul = require('./bikeseoul');
const store = require('./store');

let realtimeFails = 0; // 비공식 연속 실패 횟수 (모니터링용)
let realtimeRunning = false;

const log = (...args) => console.log(new Date().toISOString(), '[collector]', ...args);
const errMsg = (e) => e.cause?.code ? `${e.message} (${e.cause.code})` : e.message;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// bikeseoul.com은 간헐적으로 연결을 즉시 거부함(실측 ECONNRESET, 연속 발생도 있음)
// — 폴백 전에 2회 재시도 (총 3시도)
async function fetchUnofficialWithRetry() {
  const delays = [500, 1500];
  for (const delay of delays) {
    try {
      return await bikeseoul.fetchRealtime();
    } catch {
      await sleep(delay);
    }
  }
  return bikeseoul.fetchRealtime();
}

// KST 기준 n일 전 날짜 (yyyyMMdd / yyyy-MM-dd)
function kstDate(daysAgo = 0) {
  const d = new Date(Date.now() + 9 * 3600e3 - daysAgo * 86400e3);
  const iso = d.toISOString().slice(0, 10);
  return { compact: iso.replaceAll('-', ''), label: iso };
}

// KST 기준 n시간 전 'yyyyMMddHH'
function kstHour(hoursAgo = 0) {
  const d = new Date(Date.now() + 9 * 3600e3 - hoursAgo * 3600e3);
  return d.toISOString().slice(0, 13).replaceAll('-', '').replace('T', '');
}

async function runMaster() {
  try {
    const rows = await seoulApi.fetchStationMaster();
    const size = store.applyMaster(rows);
    log(`마스터 ${rows.length}건 수집 → 대여소 ${size}개`);
  } catch (e) {
    log(`마스터 수집 실패: ${errMsg(e)}`);
  }
}

async function runRealtime() {
  if (realtimeRunning) return; // 이전 호출이 안 끝났으면 건너뜀
  realtimeRunning = true;
  try {
    try {
      const list = await fetchUnofficialWithRetry();
      const n = store.applyRealtime(list);
      if (realtimeFails > 0) log(`비공식 실시간 복구 (연속 실패 ${realtimeFails}회 후)`);
      realtimeFails = 0;
      if (!store.state.loggedFirstRealtime) {
        store.state.loggedFirstRealtime = true;
        log(`실시간(비공식) ${n}건 병합`);
      }
    } catch (e) {
      realtimeFails++;
      log(`비공식 실시간 실패(${realtimeFails}회 연속, 재시도 포함): ${errMsg(e)} → 공식 bikeList 폴백`);
      const rows = await seoulApi.fetchOfficialRealtime();
      const n = store.applyOfficialRealtime(rows);
      log(`실시간(공식 폴백) ${n}건 병합 — 일반/새싹 구분 없음`);
    }
  } catch (e) {
    log(`실시간 수집 전체 실패: ${errMsg(e)}`);
  } finally {
    realtimeRunning = false;
  }
}

// 통계는 1~2일 지연되므로 어제 → 그제 순으로 시도
async function runUsage() {
  for (const daysAgo of [1, 2]) {
    const { compact, label } = kstDate(daysAgo);
    try {
      const rows = await seoulApi.fetchDailyUsage(compact);
      if (rows.length === 0) continue;
      const { total, matched } = store.applyUsage(rows, label);
      log(`이용통계(${label}) ${total}건 중 ${matched}건 이름 매칭 (${((matched / total) * 100).toFixed(1)}%) → 인기 랭킹 갱신`);
      return;
    } catch (e) {
      log(`이용통계(${label}) 수집 실패: ${errMsg(e)}`);
    }
  }
  log('이용통계: 어제/그제 모두 데이터 없음');
}

// 시간별 스냅샷 1개 수집 (최신 시각이 아직 없으면 한 시간 전으로 폴백)
async function runHistory() {
  for (const hoursAgo of [1, 2]) {
    const t = kstHour(hoursAgo);
    if (store.state.historyHours.has(t)) return;
    try {
      const rows = await seoulApi.fetchHourlySnapshot(t);
      if (rows.length === 0) continue;
      store.applyHistory(t, rows);
      log(`시간별 스냅샷(${t}) ${rows.length}건`);
      return;
    } catch (e) {
      log(`시간별 스냅샷(${t}) 실패: ${errMsg(e)}`);
    }
  }
}

// 기동 시 최근 48시간 백필 (그래프가 재시작 직후에도 그려지도록) — 백그라운드 순차 실행
async function backfillHistory() {
  let ok = 0;
  for (let h = 48; h >= 1; h--) {
    const t = kstHour(h);
    if (store.state.historyHours.has(t)) continue;
    try {
      const rows = await seoulApi.fetchHourlySnapshot(t);
      if (rows.length > 0) {
        store.applyHistory(t, rows);
        ok++;
      }
    } catch {
      // 개별 시각 실패는 건너뜀 (그래프에 구멍이 날 뿐)
    }
    await sleep(300); // API 부하 완화
  }
  log(`시간별 백필 완료: ${ok}개 시각`);
}

async function start() {
  // 기동 직후 1회 — 마스터 먼저(이름 매칭 인덱스), 그다음 실시간·통계
  await runMaster();
  await runRealtime();
  await runUsage();
  backfillHistory(); // 오래 걸리므로 대기하지 않음 (ready와 무관)

  cron.schedule('0 5 * * * *', runMaster); // 매시 5분
  cron.schedule('*/30 * * * * *', runRealtime); // 30초
  cron.schedule('0 12 * * * *', runHistory); // 매시 12분 (직전 시각 스냅샷)
  cron.schedule('0 20 6 * * *', runUsage, { timezone: 'Asia/Seoul' }); // 매일 06:20 KST
  log('스케줄 등록 완료 (마스터 1시간 / 실시간 30초 / 시간별 1시간 / 이용통계 1일)');
}

module.exports = { start, runMaster, runRealtime, runUsage };
