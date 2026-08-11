// 앱에 하드코딩된 X-App-Key 검사 (lotte 패턴) — /api/health 제외 전 라우트에 적용
module.exports = function appKey(req, res, next) {
  if (req.get('X-App-Key') !== process.env.APP_KEY) {
    return res.status(401).json({ error: '인증 실패' });
  }
  next();
};
