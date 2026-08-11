# 🚲 SeoulBike

따릉이 대여소 실시간 현황 앱입니다. 대여소별 일반·새싹 따릉이 수를 30초 단위로 확인하는 Flutter 앱과, DB 없이 메모리로만 동작하는 무상태 Express API 서버로 구성된 풀스택 서비스입니다.

![Flutter](https://img.shields.io/badge/Flutter-3.38-02569B?logo=flutter)
![NAVER Maps](https://img.shields.io/badge/NAVER_Maps-Dynamic_Map-03C75A?logo=naver)
![Express](https://img.shields.io/badge/Express-5-000000?logo=express)
![Node.js](https://img.shields.io/badge/Node.js-22-339933?logo=nodedotjs)
![node-cron](https://img.shields.io/badge/node--cron-수집기_4종-76D04B)
![Docker](https://img.shields.io/badge/Docker-2496ED?logo=docker)

---

## ✨ 주요 기능

- 🗺️ **지도 홈** - 탭바 없는 풀스크린 네이버 지도, 자전거 수 상태색 마커(0대/1~2대/3대+), 카메라 이동 시 자동 재조회, 마커 클러스터링
- 🔢 **실시간 현황** - 30초 갱신, 일반/새싹 구분, 빈 거치대(반납 자리), 거치율, LIVE 인디케이터
- 📋 **대여소 시트** - 마커 탭 → 피크 카드 → 끌어올려 상세(빅넘버·거치율 바·길찾기)
- 🔎 **검색** - 이름·번호·주소 검색, 무한 스크롤, 최근 검색어
- 🔥 **인기 대여소** - 전일 **실제 대여 건수** 기반 랭킹 (클릭 집계 아님)
- ❤️ **즐겨찾기** - 로컬 저장, 하단 버튼으로 현황 일괄 확인
- 📈 **시간대별 재고** - 최근 24시간 스파크라인 (서버가 48시간 스냅샷 축적)
- 🌙 **다크모드** - 시스템 연동, 네이버 지도 다크 스타일 포함
- 📲 **OTA 자가 업데이트** - [Otto](https://github.com/caadiq/Otto) 연동 인앱 업데이트

---

## 🏗 시스템 구조

![시스템 구조도](docs/images/architecture.png)

| 구성 | 역할 |
| --- | --- |
| **Flutter 앱** | 유일한 클라이언트(웹 없음). 지도·목록·즐겨찾기 · 네이버 지도 SDK는 앱에서 직접 호출 |
| **Caddy** | 리버스 프록시 · 자동 HTTPS |
| **Backend (Express)** | REST API + `X-App-Key` 검사 + 수집 스케줄러(node-cron)를 한 프로세스에서 운영 |
| **메모리 스토어** | **DB 없음** — 대여소 전체를 Map으로 상주, 갱신은 새 Map으로 통째 교체(이중 버퍼) |
| **서울 열린데이터광장** | 대여소 마스터 · 실시간 거치 대수 · 전일 이용통계 (인증키는 서버에만) |
| **따릉이 웹(bikeseoul)** | 실시간 보조 경로 — 일반/새싹 구분이 필요할 때 우선 사용, 실패 시 공식 API로 폴백 |

### 수집 스케줄

항목마다 바뀌는 속도가 달라 주기를 따로 둡니다.

| 주기 | 대상 | 이유 |
| --- | --- | --- |
| **30초** | 실시간 거치 대수 | 가장 빨리 변하는 값 |
| **매시 5분** | 대여소 마스터 | 신설/폐지 반영 |
| **매시 12분** | 시간별 스냅샷 | 48시간 추이 그래프용 |
| **매일 06:20** | 전일 이용통계 | 인기 대여소 순위 산정 |

---

## 📁 프로젝트 구조

```
seoulbike/
├── app/                      # Flutter 앱 (com.caadiq.seoulbike)
│   └── lib/
│       ├── screens/          # splash(SplashGate) · map · search · settings
│       ├── widgets/          # 마커 · 대여소 시트 · 주변 패널 · 칩
│       ├── services/         # api · location · favorite · widget
│       ├── models/           # station 등 데이터 모델
│       ├── update/           # Otto OTA 자가 업데이트
│       └── theme/            # 컬러 토큰 · 타입 스케일 (라이트/다크)
│
├── backend/                  # Express 5 무상태 API 서버 (DB 없음)
│   ├── services/             # collector(수집기 3종) · store(메모리) · seoulApi · bikeseoul
│   ├── routes/               # health · stations
│   ├── middleware/           # X-App-Key 인증
│   ├── lib/                  # haversine · DTO 변환
│   └── server.js             # 진입점
│
└── docs/                     # DESIGN.md (기능 명세 · UI 디자인 · 로드맵)
```

---

## 🛠️ 기술 스택

### App (Flutter)

| 기술                    | 설명                              |
| ----------------------- | --------------------------------- |
| **Flutter 3.38**        | 크로스플랫폼 UI (안드로이드)      |
| **flutter_naver_map**   | 네이버 지도 (NCP Dynamic Map)     |
| **geolocator / geocoding** | 위치 추적 · 주소 변환          |
| **shared_preferences**  | 즐겨찾기 · 최근 검색어 로컬 저장  |
| **share_plus**          | 대여소 현황 공유                  |
| **lottie**              | 즐겨찾기 하트 애니메이션          |
| **ota_update**          | Otto OTA 자가 업데이트            |
| **Pretendard**          | 폰트                              |

### Backend

| 기술              | 설명                                        |
| ----------------- | ------------------------------------------- |
| **Node.js 22**    | 런타임 환경                                 |
| **Express 5**     | 웹 프레임워크                               |
| **node-cron**     | 수집 스케줄러 (30초 · 매시 · 매일)          |
| **메모리 스토어** | DB 없음 — 대여소 ~3,200건(1.5MB) Map 상주, 하버사인 근처 검색(~2ms) |

### 데이터 소스

| 소스                                   | 용도                        | 주기   |
| -------------------------------------- | --------------------------- | ------ |
| 서울 열린데이터광장 `tbCycleStationInfo` | 대여소 마스터 (주소·자치구) | 1시간  |
| bikeseoul.com 내부 엔드포인트 (비공식) | 실시간 일반/새싹 수         | 30초   |
| 서울 열린데이터광장 `bikeList` (공식)  | 실시간 폴백 (총수만)        | 실패 시 |
| 서울 열린데이터광장 `bikeListHist`     | 시간별 재고 스냅샷 → 그래프 | 1시간 (기동 시 48h 백필) |
| 서울 열린데이터광장 `tbCycleUseStatus` | 일별 대여 건수 → 인기 랭킹  | 1일    |

> ⚠️ API 필드 `parkingELECBikeCnt`는 이름과 달리 **새싹 따릉이** 수입니다 (전기따릉이는 도입 취소). 비공식 엔드포인트가 깨지면 공식 API로 자동 폴백되며, 이때 일반/새싹 구분 없이 총수만 표시됩니다.

---

## 📡 API

베이스: `/api` · 인증: `X-App-Key` 헤더 (`/health` 제외)

| 엔드포인트                            | 설명                                  |
| ------------------------------------- | ------------------------------------- |
| `GET /health`                          | 상태 + 수집 통계 (수집 완료 전 503)   |
| `GET /stations/nearby?lat&lon&radius`  | 반경 내 대여소, 거리순                |
| `GET /stations/search?q&page&limit`    | 이름·번호·주소 검색 (페이징)          |
| `GET /stations/popular?limit`          | 전일 대여 건수 상위 랭킹              |
| `POST /stations/by-ids`                | 즐겨찾기용 일괄 조회                  |
| `GET /stations/:id/history`            | 시간별 재고 스냅샷 (최근 48시간)      |
| `GET /stations/:id`                    | 단건 (전일 대여 건수 포함)            |

---

## 🚀 개발 & 실행

### Backend

```bash
cd backend
cp .env.example .env           # SEOUL_API_KEY, APP_KEY 채우기
npm install && npm start
curl localhost:3000/api/health
```

### Docker

```bash
docker compose up -d --build   # seoulbike-backend
docker compose logs -f
```

### App

```bash
cd app
flutter build apk --release --split-per-abi --target-platform android-arm64
otto-publish "변경사항"        # Otto OTA 배포
```

### 환경 변수

`backend/.env` 파일에 설정합니다:

```env
PORT=3000
APP_KEY=...          # 앱 X-App-Key
SEOUL_API_KEY=...    # 서울 열린데이터광장 인증키
```

앱은 비밀값을 `app/lib/core/secrets.dart`에서 읽습니다. **이 파일은 git에 포함되지 않으므로**
템플릿을 복사해 채운 뒤 빌드하세요.

```bash
cp app/lib/core/secrets.example.dart app/lib/core/secrets.dart
```

| 값 | 설명 |
| --- | --- |
| `appKey` | 백엔드 `.env`의 `APP_KEY`와 **같은 값** (모든 `/api` 요청에 `X-App-Key`로 전송) |
| `naverMapClientId` | 네이버 클라우드 플랫폼 지도 Client ID (패키지명 제한 필수) |
| `ottoAppKey` | Otto OTA 배포 서버 키 (인앱 자가 업데이트용) |

자세한 설계는 [`docs/DESIGN.md`](docs/DESIGN.md)를 참고하세요.

---

## 🌐 접속

- **API**: https://seoulbike.caadiq.co.kr/api

---

## 📄 라이선스

MIT License
