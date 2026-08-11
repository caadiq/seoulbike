const express = require('express');
const store = require('../services/store');
const { toDto } = require('../lib/dto');

const router = express.Router();

// 수집 완료 전에는 데이터 라우트 전체를 503으로
router.use((req, res, next) => {
  if (!store.ready()) return res.status(503).json({ error: '데이터 수집 중입니다. 잠시 후 다시 시도하세요.' });
  next();
});

const num = (v) => (v === undefined || v === '' ? null : Number(v));
const clamp = (v, min, max) => Math.min(Math.max(v, min), max);

function parseCoords(req, required) {
  const lat = num(req.query.lat);
  const lon = num(req.query.lon);
  const has = Number.isFinite(lat) && Number.isFinite(lon);
  if (required && !has) return null;
  return has ? { lat, lon } : {};
}

// GET /stations/nearby?lat&lon&radius — 반경 내 대여소 (거리순)
router.get('/stations/nearby', (req, res) => {
  const my = parseCoords(req, true);
  if (!my) return res.status(400).json({ error: 'lat, lon이 필요합니다.' });
  const radius = clamp(num(req.query.radius) ?? 500, 50, 3000);
  const stations = store.nearby(my.lat, my.lon, radius).map((s) => toDto(s));
  res.json({ radius, count: stations.length, stations });
});

// GET /stations/search?q&page&limit&lat&lon — 이름/번호/주소 검색 (페이징)
router.get('/stations/search', (req, res) => {
  const q = (req.query.q ?? '').trim();
  if (!q) return res.status(400).json({ error: 'q가 필요합니다.' });
  const page = Math.max(num(req.query.page) ?? 0, 0);
  const limit = clamp(num(req.query.limit) ?? 20, 1, 50);
  const my = parseCoords(req, false);

  let results = store.search(q).map((s) => toDto(s, my));
  // 좌표가 있으면 거리순, 없으면 대여소 번호순
  results.sort(my.lat != null
    ? (a, b) => (a.distance ?? Infinity) - (b.distance ?? Infinity)
    : (a, b) => (a.stationNo ?? '').localeCompare(b.stationNo ?? ''));

  const total = results.length;
  const stations = results.slice(page * limit, page * limit + limit);
  res.json({ total, page, limit, hasMore: (page + 1) * limit < total, stations });
});

// GET /stations/popular?limit&lat&lon — 전일 실이용량 랭킹
router.get('/stations/popular', (req, res) => {
  const limit = clamp(num(req.query.limit) ?? 10, 1, 50);
  const my = parseCoords(req, false);
  const stations = store.state.popular
    .slice(0, limit)
    .map(({ stationId, rentCnt }) => {
      const s = store.get(stationId);
      return s ? { ...toDto(s, my), rentCnt } : null;
    })
    .filter(Boolean);
  res.json({ baseDate: store.state.usageDate, count: stations.length, stations });
});

// POST /stations/by-ids { ids: [], lat?, lon? } — 즐겨찾기·위젯 일괄 조회
router.post('/stations/by-ids', (req, res) => {
  const { ids, lat, lon } = req.body ?? {};
  if (!Array.isArray(ids) || ids.length === 0 || ids.length > 100 || !ids.every((v) => typeof v === 'string')) {
    return res.status(400).json({ error: 'ids는 1~100개의 문자열 배열이어야 합니다.' });
  }
  const my = Number.isFinite(lat) && Number.isFinite(lon) ? { lat, lon } : {};
  const stations = ids.map((id) => store.get(id)).filter(Boolean).map((s) => toDto(s, my));
  res.json({ count: stations.length, stations });
});

// GET /stations/:id/history — 시간별 재고 스냅샷 (최근 48시간, 시간대별 그래프용)
router.get('/stations/:id/history', (req, res) => {
  const s = store.get(req.params.id);
  if (!s) return res.status(404).json({ error: '대여소를 찾을 수 없습니다.' });
  const hours = store.historyOf(req.params.id).map(({ t, cnt }) => ({
    // 'yyyyMMddHH' → ISO (KST)
    at: `${t.slice(0, 4)}-${t.slice(4, 6)}-${t.slice(6, 8)}T${t.slice(8, 10)}:00:00+09:00`,
    cnt,
  }));
  res.json({ stationId: s.stationId, count: hours.length, hours });
});

// GET /stations/:id?lat&lon — 단건
router.get('/stations/:id', (req, res) => {
  const s = store.get(req.params.id);
  if (!s) return res.status(404).json({ error: '대여소를 찾을 수 없습니다.' });
  res.json(toDto(s, parseCoords(req, false)));
});

module.exports = router;
