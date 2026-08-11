const express = require('express');
const store = require('../services/store');

const router = express.Router();

// 공개 엔드포인트 — 첫 수집(마스터+실시간) 완료 전에는 503 (compose healthcheck 연동)
router.get('/health', (req, res) => {
  const ready = store.ready();
  res.status(ready ? 200 : 503).json({ status: ready ? 'ok' : 'starting', ...store.stats() });
});

module.exports = router;
