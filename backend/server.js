require('dotenv').config();
const express = require('express');
const collector = require('./services/collector');
const appKey = require('./middleware/appKey');
const healthRouter = require('./routes/health');
const stationsRouter = require('./routes/stations');

for (const name of ['SEOUL_API_KEY', 'APP_KEY']) {
  if (!process.env[name]) {
    console.error(`${name}가 없습니다 (.env 확인)`);
    process.exit(1);
  }
}

const app = express();
app.use(express.json());

app.use('/api', healthRouter); // 공개
app.use('/api', appKey, stationsRouter); // X-App-Key 필수

const port = process.env.PORT || 3000;
app.listen(port, () => {
  console.log(new Date().toISOString(), `[server] seoulbike-backend 시작 (port ${port})`);
  collector.start(); // 수집은 리슨과 병행 — 완료 전까지 health가 503
});
