# SeoulBike (따릉이) 재작성 설계 문서

> 작성: 2026-07-07 · 상태: **구성 확정, 구현 대기**
>
> 기존 `caadiq/seoulbike-android-app`(Kotlin) + `caadiq/seoulbike-server`(Spring Boot, 2025-02 중단)를 전면 재작성.
> 기존 코드는 **기능 명세 참고용으로만** 사용하고 코드는 일절 재사용하지 않는다.
>
> 기존 저장소의 `develop` 브랜치에 2.0 작업분이 있음(2025-01~02): 계정 시스템(이메일 가입·카카오/네이버
> 소셜 로그인·JWT·서버 즐겨찾기), 반납 가능 자리 수, 길찾기, 실이용량 기반 인기 대여소, 월별 대여 횟수.
> 이 중 **계정 시스템은 제외 확정**(개인용 앱 — 즐겨찾기는 로컬로 충분, JWT·소셜 SDK·메일 인프라 회피),
> 나머지 기능 아이디어는 아래 명세에 흡수함.

## 1. 개요

거치소(대여소)별 따릉이 자전거 현황을 확인하는 개인용 앱.

| 항목 | 결정 |
|---|---|
| 저장소 | `/docker/seoulbike` 모노레포 (`app/` + `backend/` + `docs/`), GitHub `caadiq/seoulbike` (private, SSH) |
| 앱 패키지명 | `com.caadiq.seoulbike` — NCP Maps에 등록한 패키지명과 반드시 일치 |
| 앱 | Flutter (안드로이드), Otto OTA 배포, 공용 키스토어 서명 |
| 서버 | Express 5, 컨테이너 `seoulbike-backend`, 네트워크 `[app]` |
| 도메인 | `seoulbike.caadiq.co.kr/api` (Caddy, 와일드카드 DNS라 Caddyfile만 추가) |
| DB | **없음 — 서버 완전 무상태.** 대여소(~1.5MB 실측)·인기 랭킹·통계 전부 메모리 상주 + API 캐시 |
| 인증 | `X-App-Key` (앱 하드코딩, lotte 패턴). `/api/health`만 공개 |

구서버(PostgreSQL + PostGIS + JPA) 대비 변경 이유: 대여소 3,234건은 메모리 하버사인 전체 스캔이
1.8ms(실측)라 공간 DB가 불필요. 구서버의 평면근사 거리계산보다 하버사인이 오히려 정확함.
인기 대여소도 클릭 집계(구 1.0) 대신 공공 API의 실이용량 랭킹을 쓰므로 저장할 상태가 전혀 없음
→ DB 제거. 추후 장기 이력 적재가 필요해지는 시점에만 공유 MariaDB에 전용 DB를 추가한다.

## 2. 데이터 소스 (2026-07-07 전부 실호출 검증 완료 ✅)

### 2.1 서울 열린데이터광장 (`openapi.seoul.go.kr:8088`)

**API 키: 기존 키 재사용 확인됨** — `backend/.env`의 `SEOUL_API_KEY`로 관리 (문서·코드에 하드코딩 금지).
공통 형식: `http://openapi.seoul.go.kr:8088/{KEY}/json/{SERVICE}/{START}/{END}/...`
한 번에 최대 1,000건 → 3,234건 전체는 4회 분할 호출.

| 서비스 | 용도 | 주기 | 주요 필드 |
|---|---|---|---|
| `tbCycleStationInfo` | 대여소 마스터 | 1시간 | RENT_ID(=stationId), RENT_NO, RENT_NM, STA_LOC(자치구), STA_ADD1/2, STA_LAT/LONG, HOLD_NUM(거치대수) |
| `bikeList` | 실시간 (공식, **fallback 전용**) | 비공식 실패 시에만 | stationId, parkingBikeTotCnt(총수), shared(거치율%), rackTotCnt |
| `bikeListHist` | **최근 7일 시간별 스냅샷** | 온디맨드+캐시 | 위와 동일 + stationDt(yyyyMMddHH). 경로: `/bikeListHist/{s}/{e}/{yyyyMMddHH}/` |
| `tbCycleUseStatus` | **일별 대여/반납 건수** (대여소별) | 1일 1회 | RENT_NM("108. 서교동 사거리"), RENT_CNT, RTN_CNT, STAT_DATA. 경로: `/.../{yyyyMMdd}`. 인기 대여소 랭킹 소스 |
| `tbCycleStationUseMonthInfo` | 월별 대여 건수 (대여소별) | 1일 1회 | stationName, rentCnt, statMn. 경로: `/.../{yyyyMM}` |
| `RealtimeCityAir` | 구별 실시간 대기질 (25건) | 1시간 캐시 | MSRSTN_NM(구), PM(미세), FPM(초미세), CAI_GRD(등급), CAI_IDX |

⚠️ 이용 통계 2종(`tbCycleUseStatus`, `tbCycleStationUseMonthInfo`)은 **stationId가 없고 이름만 제공**
→ 마스터의 `RENT_ID_NM`("108. 서교동 사거리" 형식)과 문자열 매칭 필요. 데이터는 1~2일 지연됨.

호출량 설계: 마스터 96회/일 + hist·대기질 캐시 → 일 수백 회 수준으로 억제 (공식 bikeList를
30초 주기로 돌리면 1만+회/일이라 fallback 전용으로만 사용).

### 2.2 bikeseoul.com 내부 엔드포인트 (비공식, 실시간 주 소스)

```
POST https://www.bikeseoul.com/app/station/getStationRealtimeStatus.do
Content-Type: application/x-www-form-urlencoded
Body: stationGrpSeq=ALL
```

- 응답 `realtimeList[]` (~2,738건): stationId, stationName, stationLatitude/Longitude,
  rackTotCnt, parkingQRBikeCnt(일반), parkingELECBikeCnt(**새싹**)
- ⚠️ `parkingELECBikeCnt`는 필드명과 달리 **새싹 따릉이**(청소년·소형) 수. 전기따릉이는
  2021년 서울시가 도입 취소 확정(시범 차량은 공무용 전환) — 필드명만 그 시절 잔재
- **유일하게 일반/새싹 구분을 제공** → 30초 주기 주 소스
- 비공식이므로 언제든 깨질 수 있음 → 실패 시 공식 `bikeList`로 자동 전환(전기 구분만 상실),
  연속 실패 카운터 + 로그
- 거치율은 `(qr+elec)/rack`으로 자체 계산 (공식 shared 필드 불필요)

## 3. 기능 명세

### v1.0

| # | 기능 | 세부 |
|---|---|---|
| F1 | 지도 홈 | 네이버 지도 풀스크린, 현위치 추적, 카메라 idle 시 화면 중심 기준 재조회, 줌별 반경 차등(약 13.5줌=1500m ~ 18줌=100m), 서울 영역 카메라 제한, 네이버 자전거 레이어 ON |
| F2 | 대여소 마커 | 자전거 수 뱃지 + 색상 규칙(0대=빨강 / 1~2대=주황 / 3대+=그린). 줌아웃 시 클러스터링 |
| F3 | 마커 바텀시트 | 대여소명, 일반/새싹 수, 거치대수, **빈 거치대(반납 가능 자리)**, 거치율, 거리, 갱신시각, 즐겨찾기·길찾기 버튼 |
| F4 | 주변 목록 | 현위치 500m 내 대여소 거리순 + 현위치 주소(geocoding), 당겨서 새로고침 |
| F5 | 즐겨찾기 | 로컬 저장(shared_preferences), 서버에 ID 목록 POST로 현황 일괄 조회, 하트 애니메이션 |
| F6 | 검색 | 대여소명/번호/주소 검색, 무한 스크롤, 최근 검색어 5개(로컬), 인기 대여소 |
| F7 | 인기 대여소 | **실이용량 기반** — 전일 대여 건수(`tbCycleUseStatus`) 상위 N 랭킹, 1일 1회 수집·메모리 캐시 (클릭 집계 없음 → DB 불필요. develop 2.0과 동일 방식) |
| F8 | 대여소 상세 | 미니 지도 + 주소/현황 전체(빈 거치대 포함) + 즐겨찾기 + 길찾기 |
| F9 | 자동 새로고침 | 지도/목록 화면 표시 중 30초 주기 갱신 + "N초 전" 표시 (구앱은 수동 버튼) |
| F10 | 따릉이 종류 필터 | 지도에서 전체/일반/새싹 선택 (클라이언트 필터, develop 2.0 기능) |
| F11 | ~~홈 화면 위젯~~ | **보류** (2026-07-07 사용자 결정 — 불필요 판단) |
| F12 | 다크모드 | 시스템 연동, 네이버 지도 다크 스타일 포함 |
| F13 | OTA 자가 업데이트 | Otto (`lib/update/` 템플릿 + SplashGate) |
| F17 | 길찾기 | 바텀시트/상세에서 네이버지도 앱 딥링크로 대여소까지 도보 경로 (미설치 시 스토어/웹 폴백) — develop 2.0 기능 흡수 |

### v1.1

| # | 기능 | 세부 |
|---|---|---|
| F14 | 시간대별 재고 | ✅ 구현(v1.0에 편입): 서버가 `bikeListHist`를 기동 시 48시간 백필 + 매시 수집해 메모리 보관, `/stations/:id/history` 제공. 상세 카드에 최근 24시간 스파크라인 |
| F15 | 라이딩 적합도 | 현위치 구의 미세먼지 등급 배지 (`RealtimeCityAir`) |
| F16 | 자치구별 브라우징 | STA_LOC 기반 "○○구 대여소" 필터 |
| F18 | 이용 통계 표시 | 대여소 상세에 "지난달 N회 대여 / 어제 N회" (`tbCycleStationUseMonthInfo` + `tbCycleUseStatus`, F7 수집분 재사용) |

### 보류 / 제외

- **계정 시스템 (제외 확정, 2026-07-07)**: develop 2.0에 이메일 가입·카카오/네이버 소셜 로그인·JWT·서버
  즐겨찾기까지 구현돼 있었으나 채택하지 않음. 개인용 앱이라 즐겨찾기는 로컬 저장으로 충분하고, 계정을
  넣으면 JWT·소셜 SDK·Redis·SMTP가 통째로 따라옴. 추후 다중 기기 동기화가 필요해지면 계정 없는
  기기 ID 방식(그때 MariaDB 추가)으로 절충.
- **입고 푸시 알림**: FCM 셋업 비용 대비 위젯(F11)으로 대체 가능 → 위젯 써보고 결정
- **자전거도로 표시**: 네이버 지도 자전거 레이어가 이미 제공 → 자체 구현 불필요

## 4. UI 디자인

**기존 앱 디자인은 완전히 배제하고 새로 설계** (2026-07-07 확정). 구앱을 접은 원인이 디자인 변경
난항이었으므로, 구현 전에 디자인 시스템을 먼저 확정하고 시작한다.
시각 시안: https://claude.ai/code/artifact/7e4ae770-2d03-4358-975c-f231b70873cd (화면 목업 4종 + 토큰)

### 4.1 디자인 컨셉 — "숫자가 주인공인 지도"

앱의 존재 이유는 "지금 몇 대 있나" 하나. 자전거 수를 타이포그래피의 히어로로 놓고
(카운트 히어로 30pt/800), 나머지 UI는 지도 위에 떠 있는 조용한 레이어로 물러난다.

- **레이어드 지도 홈**: 탭바 없음. 풀스크린 지도 위에 소프트 글래스(블러) 플로팅 요소 —
  상단 검색 필(pill) + LIVE 인디케이터, 필터 칩, 우하단 FAB. 시트는 불투명 서피스로 구분
- **라이브 펄스**: 30초 실시간 갱신을 화면 깜빡임 없이 LIVE 도트 펄스 하나로만 표현,
  숫자는 카운트업(굴러가듯)으로 변경
- **형태 언어**: 스퀴클(연속 라운드 24~30) + 필. 마커는 스퀴클 뱃지 + 꼬리,
  선택 시 1.28배 확대 + 그린 링, 즐겨찾기는 ♥ 도트
- **컬러**:
  | 토큰 | 라이트 | 다크 | 용도 |
  |---|---|---|---|
  | Bike Green | `#00C46A` | `#2EE58A` | 유일한 브랜드색: 액션, "충분" 상태, LIVE |
  | Ground | `#F7F9F5` | `#0E1411` | 그린 편향 뉴트럴 (순수 회색 금지) |
  | Surface | `#FFFFFF` | `#17201A` | 시트·카드 |
  | Ink | `#141D17` | `#E9F0EA` | 텍스트 |
  | Low / Empty | `#FFB020` / `#FF4D4D` | 동일 | 마커 1~2대 / 0대 |
  - "그린 = 탈 수 있음"으로 브랜드색과 상태색 역할 통일 (구앱의 3대+=파랑 폐기)
- **타이포**: Pretendard (lotte 에셋 복사). 스케일: Count Hero 30/800 · Title 19/800 ·
  Body 14/600 · Caption 11/700. 숫자는 tabular figures
- **모션**: 시트만 과감한 스프링, 나머지 전환은 200ms 이하로 조용하게. 하트 버스트는 Lottie

### 4.2 화면 구조

```
SplashGate (Otto 업데이트 확인)
└─ MapScreen (홈 = 풀스크린 지도, 탭바 없음)
   ├─ 상단: 글래스 검색 필(탭→SearchScreen) + LIVE 인디케이터 + 대기질 배지(v1.1)
   ├─ 필터 칩(글래스): [따릉이 종류: 전체·일반·새싹] [♥ 즐겨찾기]
   ├─ 우하단 글래스 FAB: 현위치, 새로고침
   ├─ 마커 탭 → 하단 피크 카드(이름·거리·"N초 전"·카운트 히어로)
   │   └─ 끌어올리면 풀 시트: 주소, 일반/새싹/빈자리 빅넘버 3분할, 거치율 바,
   │       시간대별 스파크라인(v1.1), [길찾기(primary)] [공유] 버튼
   └─ 하단 패널(드래그 업): 주변 500m 목록 + 즐겨찾기 섹션
SearchScreen
   ├─ 검색 전: 최근 검색어(필 칩) + "지금 많이 타는 곳" 랭킹(어제 대여 건수 표기)
   └─ 결과: 무한 스크롤 리스트 → 항목 탭 = 대여소 시트
SettingsScreen (간단): 테마, 위젯 안내, 앱 버전/업데이트 확인
```

구앱의 "지도 탭 + 대여소 탭" 2탭 구조를 버리고 **지도 단일 홈 + 끌어올리는 시트**로 통합
(대여소 탭의 콘텐츠가 사실상 목록뿐이라 탭 분리 가치가 낮음). 대여소 상세도 별도 화면이 아니라
시트의 풀확장 상태 — 화면 전환 없이 지도 문맥을 유지한다.

### 4.3 마커

- 스퀴클 뱃지(라운드 13) + 꼬리, 상태색 배경 + 흰 숫자 800 웨이트
- 선택: 1.28배 확대 + 그린 링 / 즐겨찾기: 우상단 ♥ 도트
- 종류 필터 선택 시: 🌱 새싹(또는 일반) 수만 표시
- 클러스터: 흰 원형 + 그린 아웃라인 + 합계, 탭하면 줌인

### 4.4 홈 위젯

라운드 24 카드, 즐겨찾기 대여소 이름 + 카운트(그린 800) 리스트, 우상단 "N분 전" 갱신 라벨.
탭하면 앱 열기 + 즉시 갱신.

## 5. 서버 설계

### 5.1 REST API (`/api`, X-App-Key 필수)

| 메서드/경로 | 파라미터 | 응답 | 비고 |
|---|---|---|---|
| `GET /health` | — | 상태 + 수집기 상태 | 공개. 첫 수집 완료 전 `503 not-ready` |
| `GET /stations/nearby` | `lat, lon, radius`(m, 최대 3000) | 대여소 배열(거리 포함, 거리순) | 지도·주변목록 공용 |
| `GET /stations/search` | `q, page, limit`(≤50) | `{ total, page, stations[] }` | 명/번호/주소 부분일치 |
| `POST /stations/by-ids` | body `{ ids: [], lat?, lon? }` | 대여소 배열 | 즐겨찾기·위젯 일괄 조회 |
| `GET /stations/:id` | `lat?, lon?` | 대여소 단건 | |
| `GET /stations/popular` | `limit` | 전일 대여 건수 상위 N | 메모리 랭킹 (F7) |
| `GET /stations/:id/history` | — | 시간별 스냅샷 7일 | v1.1, bikeListHist 프록시+캐시(시간당 1회) |
| `GET /air` | `district` | 해당 구 대기질 | v1.1, 1시간 캐시 |

응답 대여소 공통 형태:
```json
{
  "stationId": "ST-4", "stationNo": "00102", "stationNm": "망원역 1번출구 앞",
  "district": "마포구", "addr1": "...", "addr2": "...",
  "lat": 37.5556, "lon": 126.9106,
  "rackCnt": 15, "generalBikeCnt": 6, "saessakBikeCnt": 2, "totalBikeCnt": 8,
  "emptyRackCnt": 9, "occupancyRate": 40,
  "distance": 123.4, "updatedAt": "2026-07-07T13:00:30+09:00"
}
```

### 5.2 수집기 (node-cron)

| 잡 | 주기 | 소스 | 동작 |
|---|---|---|---|
| 마스터 | 1시간 (+기동 직후 1회) | `tbCycleStationInfo` ×4 분할 | 주소·구·거치대수 → Map 병합 |
| 실시간 | 30초 (+기동 직후 1회) | bikeseoul.com (비공식) | 일반/새싹 수 → Map 병합. 실패 시 공식 `bikeList`로 폴백(그때만 종류 구분 상실, 총수만), 연속 실패 로그 |
| 이용 통계 | 1일 1회 (+기동 직후 1회) | `tbCycleUseStatus`(전일) ×3 분할 | 대여 건수 → 이름 매칭(RENT_ID_NM) → 인기 랭킹 캐시. v1.1에서 월별(`tbCycleStationUseMonthInfo`)도 동일 잡에 추가 |

- 저장: `Map<stationId, Station>` 단일 인스턴스, 갱신 시 새 객체로 교체(이중 버퍼)
- 검색: 소문자 정규화 문자열 사전 생성, 근처: 하버사인 전체 스캔
- 기동 후 첫 실시간 수집 완료 전에는 health가 not-ready → compose healthcheck와 연동
- **DB 없음** — 전부 메모리. 재시작 시 기동 직후 수집으로 즉시 복원됨 (인기 랭킹도 전일 데이터라 재수집 가능)

### 5.3 환경변수 (`backend/.env`, git 미추적)

```
PORT, APP_KEY(=앱 X-App-Key), SEOUL_API_KEY(기존 키 검증 완료)
```

## 6. 앱 설계 (Flutter)

### 6.1 패키지

| 용도 | 패키지 |
|---|---|
| 지도 | `flutter_naver_map` (NCP **신규 인증** — Dynamic Map 등록 필요) |
| 위치/주소 | `geolocator`, `geocoding`, `permission_handler` |
| HTTP | `http` (lotte 패턴) |
| 상태 | 소규모라 `ChangeNotifier`+`provider` 또는 lotte 패턴 그대로 (개발 시 확정) |
| 로컬 저장 | `shared_preferences` (즐겨찾기 ID 목록, 최근 검색어, 테마) |
| 위젯 | `home_widget` |
| 애니메이션 | `lottie`(하트), 자체 스프링 위젯(fromis_9 SpringFadeIn 이식) |
| OTA | `ota_update`, `package_info_plus` (lotte `lib/update/` 복사) |

### 6.2 디렉터리

```
app/lib/
├── main.dart
├── screens/        # splash(SplashGate), map, search, station_detail, settings
├── widgets/        # marker_factory, station_bottom_sheet, nearby_panel, chips, ...
├── services/       # api_service, location_service, favorite_store, widget_service
├── models/         # station, air_quality, ...
├── update/         # Otto OTA (lotte에서 복사, appId만 변경)
└── theme/          # colors, text styles (라이트/다크)
```

### 6.3 안드로이드 설정

- 공용 키스토어 서명: `android/key.properties` ← `/docker/keystore/keystore.properties` (CLAUDE.md의 otto 절차)
- `AndroidManifest.xml`: 위치 권한, `REQUEST_INSTALL_PACKAGES`(OTA), 네이버 지도 클라이언트 ID meta-data
- desugaring 활성화 (OTA 템플릿 요구사항)
- 위젯: `AppWidgetProvider` + WorkManager

## 7. 프로젝트 구조 (모노레포)

```
/docker/seoulbike/
├── docs/DESIGN.md          # 이 문서
├── docker-compose.yml      # seoulbike-backend (networks: app / watchtower 제외 라벨)
├── backend/
│   ├── Dockerfile
│   ├── server.js
│   ├── routes/             # stations.js, air.js, health.js
│   ├── services/           # collector.js(수집 3종), store.js(메모리+검색+랭킹), seoulApi.js, bikeseoul.js
│   ├── middleware/         # appKey.js
│   ├── lib/                # haversine.js
│   └── .env                # git 미추적
└── app/                    # Flutter (섹션 6)
```

Caddyfile 추가: `seoulbike.caadiq.co.kr` → `/api/*`는 `seoulbike-backend`로 (수정 후 `docker restart caddy`).

## 8. 구현 로드맵

| 단계 | 내용 | 검증 |
|---|---|---|
| 1 | backend 뼈대 + 수집기 3종 + 메모리 스토어 | 로그로 3,234건 마스터 + 2,7xx건 실시간 병합 + 이용통계 이름 매칭률 확인, 폴백 강제 테스트 |
| 2 | REST API (인기 랭킹 포함) | curl로 nearby/search/by-ids/popular 실좌표 검증 |
| 3 | compose + Caddy + 도메인 | `curl https://seoulbike.caadiq.co.kr/api/health` |
| 4 | Flutter 뼈대: 테마/OTA/키스토어 + 지도(F1·F2) | `otto-publish` 후 폰에서 지도·마커 확인 |
| 5 | 바텀시트·주변목록·즐겨찾기 (F3~F5) | 폰 확인 |
| 6 | 검색·인기·상세 (F6~F8, F17 길찾기) | 폰 확인 |
| 7 | 자동갱신·필터·다크모드 (F9·F10·F12) | 폰 확인 |
| 8 | 홈 위젯 (F11) | 위젯 배치 + 15분 갱신 확인 |
| 9 | v1.1 (F14~F16, F18) | 그래프·대기질 배지·이용 통계 확인 |

단계마다 커밋 잘게 (작은 단위 커밋 원칙).

## 9. 구현 노트 — v1.0.0 확정 사항 (2026-07-09)

구현 과정에서 시안 대비 확정된 변경들:

- **홈 구조**: 상시 드래그 패널(§4.2 초안) 대신 **[주변 대여소]·[즐겨찾기] 필 버튼 → 플로팅 카드**.
  지도 풀스크린(edge-to-edge) 유지, 시스템 바는 투명 오버레이
- **선택 UX**: 대여소 탭 → 카드 즉시 + 카메라 500ms 독립 이동.
  부드러움의 조건 = ①포커스 이동이 유발한 onCameraIdle 재조회 생략
  ②카드 내 그래프 영역 62dp 고정 높이 + 데이터 도착 시 페이드인 (열림 중 리플로우 금지)
- **마커**: 차등 갱신(재생성 금지 — 깜빡임 방지), 그림자 여백 9dp, 이모지·하트 도트 없음
- **제거/보류**: LIVE 인디케이터 제거, 마커 ♥ 제거, F11 홈 위젯 보류, 실시간 인기 추정 안 함
- **시간대별 그래프(F14)**: v1.0에 편입 — 서버가 48시간 스냅샷 축적(기동 시 백필), 최근 24시간 표시
- **인기 대여소**: 문구 "인기 대여소" + 기준일 표기 (전일 데이터임을 명시)
- **공유**: 네이버 지도 핀 링크(m.map.naver.com), 길찾기: nmap:// 도보 딥링크
- **목록 카드**: 데이터 사전 로딩 후 열기 (열린 뒤 높이 변화 금지)

## 10. 시작 전 준비 체크리스트

- [x] **NCP Maps Dynamic Map 등록 완료** (2026-07-07) — Application `seoulbike`, Client ID는 `/docker/seoulbike/.env` (git 미추적). 앱에는 `--dart-define`으로 주입
- [x] 서울 열린데이터 API 키 — 기존 키 정상 작동 확인 (2026-07-07)
- [x] 데이터 소스 3종 실호출 검증 (2026-07-07)
- [x] 기존 develop(2.0) 브랜치 조사 — 계정 시스템 제외 확정, 나머지 기능 흡수 (2026-07-07)
- [x] GitHub private 저장소 `caadiq/seoulbike` 생성 + 로컬 연결 (2026-07-07)
- [x] Caddyfile에 서브도메인 추가 + 컨테이너 배포 (2026-07-07, 로드맵 1~3단계 완료)
