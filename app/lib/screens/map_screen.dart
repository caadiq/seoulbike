import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';

import '../models/station.dart';
import '../services/api_service.dart';
import '../services/favorite_store.dart';
import '../services/location_service.dart';
import '../theme/app_colors.dart';
import '../widgets/station_list_sheet.dart';
import '../widgets/station_marker.dart';
import '../widgets/station_sheet.dart';
import 'search_screen.dart';
import 'settings_screen.dart';

/// 따릉이 종류 필터 (F10) — 마커 숫자의 기준
enum BikeTypeFilter {
  total('전체'),
  general('일반'),
  saessak('새싹');

  final String label;
  const BikeTypeFilter(this.label);
}

/// 지도 홈 (F1·F2) — 탭바 없는 풀스크린 지도 + 자전거 수 마커
/// 하단: [주변 대여소] [즐겨찾기] 필 버튼 → 플로팅 카드, 우측 현위치 FAB
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with WidgetsBindingObserver {
  NaverMapController? _controller;
  bool _loading = false;
  String? _error;
  double? _myLat;
  double? _myLon;
  DateTime? _lastBackPressed;
  BikeTypeFilter _typeFilter = BikeTypeFilter.total;
  Timer? _autoRefresh; // F9: 30초 자동 갱신
  bool _skipNextIdleRefresh = false; // 포커스 이동으로 인한 idle은 재조회 생략

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _autoRefresh = Timer.periodic(const Duration(seconds: 30), (_) {
      // 백그라운드에선 갱신하지 않음
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _refreshMarkers();
      }
    });
  }

  @override
  void dispose() {
    _autoRefresh?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 복귀 시 즉시 최신화
    if (state == AppLifecycleState.resumed) _refreshMarkers();
  }

  // 서울 영역 카메라 제한
  static final _seoulBounds = NLatLngBounds(
    southWest: const NLatLng(37.413, 126.734),
    northEast: const NLatLng(37.715, 127.269),
  );
  static const _cityHall = NLatLng(37.5665, 126.9780); // 위치 실패 시 기본: 서울시청

  // 마커 이미지 캐시: 같은 (색, 숫자) 조합은 한 번만 캡처
  final Map<String, NOverlayImage> _iconCache = {};
  // 지도에 올라간 마커 (차등 갱신용 — 재생성하면 깜빡임)
  final Map<String, NMarker> _markers = {};
  final Map<String, String> _markerIconKey = {};
  // 목록 카드 사전 로딩 상태 (버튼 스피너)
  bool _loadingNearby = false;
  bool _loadingFavorites = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    // 풀스크린 지도(edge-to-edge) — 시스템 바는 투명 오버레이
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
        systemNavigationBarIconBrightness: isDark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) => _onBackPressed(),
        child: Scaffold(
          body: Stack(
            children: [
              NaverMap(
                options: NaverMapViewOptions(
                  initialCameraPosition: const NCameraPosition(
                    target: _cityHall,
                    zoom: 15.5,
                  ),
                  extent: _seoulBounds,
                  minZoom: 12,
                  mapType: NMapType.basic,
                  nightModeEnable: isDark,
                  activeLayerGroups: const [
                    NLayerGroup.building,
                    NLayerGroup.transit,
                    NLayerGroup.bicycle,
                  ],
                  locationButtonEnable: false,
                  scaleBarEnable: false,
                  // 좌하단 (하단 필 버튼 위) — 상단은 검색창·필터와 겹침
                  logoAlign: NLogoAlign.leftBottom,
                  logoMargin: EdgeInsets.only(
                    left: 14,
                    bottom: bottomInset + 76,
                  ),
                ),
                onMapReady: _onMapReady,
                onCameraIdle: () {
                  // 대여소 선택으로 인한 이동은 재조회 불필요 — 카드 애니메이션과
                  // 겹치면 버벅이므로 건너뜀 (30초 자동 갱신이 곧 따라잡음)
                  if (_skipNextIdleRefresh) {
                    _skipNextIdleRefresh = false;
                    return;
                  }
                  _refreshMarkers();
                },
              ),
              // 상단: 검색 필 (탭 → 검색 화면) + 로딩/오류 인디케이터
              SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                      child: Material(
                        color: theme.colorScheme.surface.withValues(
                          alpha: 0.94,
                        ),
                        borderRadius: BorderRadius.circular(27),
                        elevation: 3,
                        shadowColor: const Color(0x2E141D17),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(27),
                          onTap: _openSearch,
                          child: SizedBox(
                            height: 54,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.search_rounded,
                                    size: 21,
                                    color: theme.colorScheme.outline,
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    '대여소 이름, 번호, 주소 검색',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontSize: 15.5,
                                      color: theme.colorScheme.outline,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // 종류 필터 세그먼트 + 설정
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                      child: Row(
                        children: [
                          Material(
                            color: theme.colorScheme.surface.withValues(
                              alpha: 0.94,
                            ),
                            borderRadius: BorderRadius.circular(21),
                            elevation: 2,
                            shadowColor: const Color(0x24141D17),
                            child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (final f in BikeTypeFilter.values)
                                    _SegmentChip(
                                      label: f == BikeTypeFilter.saessak
                                          ? '🌱 ${f.label}'
                                          : f.label,
                                      selected: _typeFilter == f,
                                      onTap: () => _setTypeFilter(f),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const Spacer(),
                          Material(
                            color: theme.colorScheme.surface.withValues(
                              alpha: 0.94,
                            ),
                            shape: const CircleBorder(),
                            elevation: 2,
                            shadowColor: const Color(0x24141D17),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const SettingsScreen(),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Icon(
                                  Icons.settings_rounded,
                                  size: 20,
                                  color: theme.colorScheme.outline,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AnimatedOpacity(
                      opacity: _loading || _error != null ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Container(
                        margin: const EdgeInsets.only(top: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface.withValues(
                            alpha: 0.92,
                          ),
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x24141D17),
                              blurRadius: 10,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Text(
                          _error ?? '대여소 불러오는 중…',
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // 하단 컨트롤: [주변 대여소] [즐겨찾기] + 현위치 FAB
              Positioned(
                left: 14,
                right: 14,
                bottom: bottomInset + 14,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _PillButton(
                      icon: Icons.near_me_rounded,
                      iconColor: theme.colorScheme.primary,
                      label: '주변 대여소',
                      busy: _loadingNearby,
                      onTap: _showNearbySheet,
                    ),
                    const SizedBox(width: 8),
                    _PillButton(
                      icon: Icons.favorite_rounded,
                      iconColor: AppColors.heart,
                      label: '즐겨찾기',
                      busy: _loadingFavorites,
                      onTap: _showFavoritesSheet,
                    ),
                    const Spacer(),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 새로고침 (시안 FAB 컬럼) — 현위치 버튼과 동일 크기
                        FloatingActionButton(
                          heroTag: 'refresh',
                          backgroundColor: theme.colorScheme.surface,
                          foregroundColor: theme.colorScheme.primary,
                          elevation: 3,
                          shape: const CircleBorder(),
                          onPressed: _refreshMarkers,
                          child: _loading
                              ? const SizedBox(
                                  width: 19,
                                  height: 19,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                  ),
                                )
                              : const Icon(Icons.refresh_rounded, size: 23),
                        ),
                        const SizedBox(height: 10),
                        FloatingActionButton(
                          heroTag: 'my-location',
                          backgroundColor: theme.colorScheme.surface,
                          foregroundColor: theme.colorScheme.primary,
                          elevation: 3,
                          shape: const CircleBorder(),
                          onPressed: _moveToMyLocation,
                          child: const Icon(
                            Icons.my_location_rounded,
                            size: 23,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 뒤로가기 두 번 → 종료 (lotte 패턴)
  void _onBackPressed() {
    final now = DateTime.now();
    if (_lastBackPressed == null ||
        now.difference(_lastBackPressed!) > const Duration(seconds: 2)) {
      _lastBackPressed = now;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('한 번 더 누르면 앱이 종료됩니다'),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    SystemNavigator.pop();
  }

  // ── 목록 카드 ──────────────────────────────────────────────

  /// 데이터를 먼저 받고 카드를 연다 — 처음부터 내용에 맞는 높이로 뜨도록
  Future<void> _showNearbySheet() async {
    if (_loadingNearby) return;
    setState(() => _loadingNearby = true);
    try {
      // 마지막 알려진 위치로 즉시 조회, 500m, 실시간 없는 대여소 제외
      final pos = await LocationService.lastKnownOrCurrent();
      if (pos != null) {
        _myLat = pos.latitude;
        _myLon = pos.longitude;
      }
      final lat = _myLat, lon = _myLon;
      if (lat == null || lon == null) {
        _toast('위치를 확인할 수 없습니다. 위치 권한을 확인해 주세요.');
        return;
      }
      final stations = await ApiService().nearby(
        lat: lat,
        lon: lon,
        radius: 500,
      );
      if (!mounted) return;
      showStationListSheet(
        context,
        title: '주변 대여소',
        icon: Icons.near_me_rounded,
        iconColor: Theme.of(context).colorScheme.primary,
        emptyMessage: '500m 내 대여소가 없습니다.',
        stations: stations.where((s) => s.updatedAt != null).toList(),
        onSelect: _focusStation,
      );
    } catch (_) {
      _toast('주변 대여소를 불러오지 못했습니다.');
    } finally {
      if (mounted) setState(() => _loadingNearby = false);
    }
  }

  Future<void> _showFavoritesSheet() async {
    if (_loadingFavorites) return;
    setState(() => _loadingFavorites = true);
    try {
      final ids = FavoriteStore.instance.value.toList();
      final stations = await ApiService().byIds(ids, lat: _myLat, lon: _myLon);
      stations.sort(
        (a, b) => (a.distance ?? 1 << 30).compareTo(b.distance ?? 1 << 30),
      );
      if (!mounted) return;
      showStationListSheet(
        context,
        title: '즐겨찾기',
        icon: Icons.favorite_rounded,
        iconColor: AppColors.heart,
        emptyMessage: '대여소 상세에서 하트를 눌러 즐겨찾기를 추가하세요.',
        stations: stations,
        onSelect: _focusStation,
      );
    } catch (_) {
      _toast('즐겨찾기를 불러오지 못했습니다.');
    } finally {
      if (mounted) setState(() => _loadingFavorites = false);
    }
  }

  /// 검색 화면 → 선택된 대여소로 이동 (F6)
  Future<void> _openSearch() async {
    final station = await Navigator.of(context).push<Station>(
      MaterialPageRoute(
        builder: (_) => SearchScreen(myLat: _myLat, myLon: _myLon),
      ),
    );
    if (station != null && mounted) _focusStation(station, zoom: 15.5);
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// 마커/목록 탭 → 카드는 즉시, 지도는 그와 독립적으로 부드럽게 이동
  /// (카드 높이가 고정이라 두 애니메이션이 경합하지 않음)
  void _focusStation(Station s, {double? zoom}) {
    _skipNextIdleRefresh = true;
    unawaited(
      _controller?.updateCamera(
        NCameraUpdate.withParams(target: NLatLng(s.lat, s.lon), zoom: zoom)
          ..setAnimation(duration: const Duration(milliseconds: 500)),
      ),
    );
    showStationSheet(context, s);
  }

  // ── 지도 ──────────────────────────────────────────────────

  Future<void> _onMapReady(NaverMapController controller) async {
    _controller = controller;
    await _moveToMyLocation(initial: true);
  }

  Future<void> _moveToMyLocation({bool initial = false}) async {
    final controller = _controller;
    if (controller == null) return;
    final pos = await LocationService.current();
    if (pos != null) {
      setState(() {
        _myLat = pos.latitude;
        _myLon = pos.longitude;
      });
      final target = NLatLng(pos.latitude, pos.longitude);
      await controller.updateCamera(
        NCameraUpdate.withParams(target: target, zoom: 15.5)
          ..setAnimation(duration: const Duration(milliseconds: 600)),
      );
      controller.setLocationTrackingMode(NLocationTrackingMode.noFollow);
    } else if (initial) {
      // 위치 실패 시 기본 위치에서라도 마커 표시
      _refreshMarkers();
    }
  }

  /// 줌 → 조회 반경 (docs/DESIGN.md F1: 13.5줌=1500m ~ 18줌=100m)
  int _radiusForZoom(double zoom) {
    if (zoom >= 17.5) return 150;
    if (zoom >= 16.5) return 250;
    if (zoom >= 15.5) return 450;
    if (zoom >= 14.5) return 800;
    if (zoom >= 13.5) return 1200;
    return 1500;
  }

  Future<void> _refreshMarkers() async {
    final controller = _controller;
    if (controller == null || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cam = await controller.getCameraPosition();
      final stations = await ApiService().nearby(
        lat: cam.target.latitude,
        lon: cam.target.longitude,
        radius: _radiusForZoom(cam.zoom),
      );
      if (!mounted) return;

      // 차등 갱신: 유지되는 마커는 건드리지 않아야 깜빡이지 않는다
      final visible = <String>{};
      final toAdd = <NMarker>{};
      // 실시간 없는 대여소(운영 중단 추정)는 지도에서 숨김
      for (final s in stations.where((s) => s.updatedAt != null)) {
        visible.add(s.stationId);
        final count = _countFor(s);
        final iconKey = '${_typeFilter.name}:${count ?? 'none'}';
        final existing = _markers[s.stationId];
        if (existing != null) {
          // 표시 숫자가 바뀐 경우만 아이콘 교체, 탭 리스너는 최신 데이터로 갱신
          if (_markerIconKey[s.stationId] != iconKey) {
            existing.setIcon(await _iconFor(count));
            _markerIconKey[s.stationId] = iconKey;
          }
          existing.setOnTapListener((_) => _focusStation(s));
        } else {
          final marker = NMarker(
            id: s.stationId,
            position: NLatLng(s.lat, s.lon),
            icon: await _iconFor(count),
            anchor: const NPoint(0.5, 1.0),
          );
          marker.setOnTapListener((_) => _focusStation(s));
          _markers[s.stationId] = marker;
          _markerIconKey[s.stationId] = iconKey;
          toAdd.add(marker);
        }
      }
      // 조회 범위를 벗어난 마커 제거
      for (final id
          in _markers.keys.where((id) => !visible.contains(id)).toList()) {
        await controller.deleteOverlay(
          NOverlayInfo(type: NOverlayType.marker, id: id),
        );
        _markers.remove(id);
        _markerIconKey.remove(id);
      }
      if (toAdd.isNotEmpty) await controller.addOverlayAll(toAdd);
    } catch (e) {
      if (mounted) setState(() => _error = '불러오기 실패 — 지도를 움직여 재시도');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// 필터에 따른 마커 표시 숫자 (F10)
  int? _countFor(Station s) {
    return switch (_typeFilter) {
      BikeTypeFilter.total => s.totalBikeCnt,
      BikeTypeFilter.general => s.generalBikeCnt,
      BikeTypeFilter.saessak => s.saessakBikeCnt,
    };
  }

  void _setTypeFilter(BikeTypeFilter f) {
    if (_typeFilter == f) return;
    setState(() => _typeFilter = f);
    _refreshMarkers(); // 아이콘 키가 달라져 전 마커 숫자 교체
  }

  Future<NOverlayImage> _iconFor(int? count) async {
    final key = '${count ?? 'none'}';
    return _iconCache[key] ??= await NOverlayImage.fromWidget(
      widget: StationMarkerBadge(count: count),
      size: const Size(StationMarkerBadge.width, StationMarkerBadge.height),
      context: context,
    );
  }
}

/// 종류 필터 세그먼트 칩
class _SegmentChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _SegmentChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected ? theme.colorScheme.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : theme.colorScheme.outline,
            ),
          ),
        ),
      ),
    );
  }
}

/// 하단 필 버튼 — 플로팅 카드를 여는 진입점
class _PillButton extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final bool busy;
  final VoidCallback onTap;
  const _PillButton({
    required this.icon,
    required this.iconColor,
    required this.label,
    this.busy = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(25),
      elevation: 3,
      shadowColor: const Color(0x33141D17),
      child: InkWell(
        borderRadius: BorderRadius.circular(25),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: iconColor,
                  ),
                )
              else
                Icon(icon, size: 18, color: iconColor),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
