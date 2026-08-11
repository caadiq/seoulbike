import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/station.dart';
import '../services/api_service.dart';
import '../services/favorite_store.dart';
import '../theme/app_colors.dart';
import '../utils/format.dart';
import 'floating_card.dart';
import 'sparkline.dart';

/// 대여소 상세 카드 (F3) — 마커/목록 탭 시 표시
void showStationSheet(BuildContext context, Station station) {
  showFloatingCard(context, child: StationSheet(station: station));
}

class StationSheet extends StatefulWidget {
  final Station station;
  const StationSheet({super.key, required this.station});

  @override
  State<StationSheet> createState() => _StationSheetState();
}

class _StationSheetState extends State<StationSheet> {
  List<({DateTime at, int cnt})>? _history; // 최근 24시간 재고 (부족하면 숨김)

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      final hours = await ApiService().history(widget.station.stationId);
      if (!mounted) return;
      final recent = hours.length > 24
          ? hours.sublist(hours.length - 24)
          : hours;
      if (recent.length >= 6) setState(() => _history = recent);
    } catch (_) {
      // 그래프는 부가 정보 — 실패해도 시트는 동작
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = widget.station;
    final live = s.updatedAt != null;

    // 플로팅 카드가 소프트키 위로 띄워지므로 SafeArea 불필요
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Grabber(),
          const SizedBox(height: 14),
          // 제목 + 즐겨찾기 하트
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${stationNo(s.stationNo).isNotEmpty ? '${stationNo(s.stationNo)}. ' : ''}${s.stationNm}',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        if (s.addr1 != null) s.addr1!,
                        if (s.distance != null) distanceText(s.distance),
                      ].join(' · '),
                      style: theme.textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _HeartButton(stationId: s.stationId),
            ],
          ),
          const SizedBox(height: 10),
          // 갱신 시각 (라이브 도트)
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: live
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outlineVariant,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                live ? '실시간 · ${timeAgo(s.updatedAt)}' : '실시간 정보 없음 (운영 중단 가능)',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: live ? theme.colorScheme.primary : null,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // 빅넘버 3분할
          Row(
            children: [
              _BigNum(label: '일반', value: s.generalBikeCnt, highlight: true),
              const SizedBox(width: 10),
              _BigNum(label: '새싹', value: s.saessakBikeCnt, highlight: true),
              const SizedBox(width: 10),
              _BigNum(label: '빈 자리', value: s.emptyRackCnt),
            ],
          ),
          const SizedBox(height: 12),
          // 거치율 바
          if (s.occupancyRate != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '거치율',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${s.totalBikeCnt} / ${s.rackCnt} · ${s.occupancyRate}%',
                        style: theme.textTheme.labelSmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: ((s.occupancyRate ?? 0) / 100).clamp(0.0, 1.0),
                      minHeight: 8,
                      backgroundColor: theme.colorScheme.outlineVariant
                          .withValues(alpha: 0.5),
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          // 시간대별 재고 그래프 — 높이 고정(카드 열림 애니메이션 중 리플로우 방지),
          // 데이터 도착 시 페이드인
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '시간대별 재고',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _history != null ? '최근 ${_history!.length}시간' : '',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: _history == null
                      ? const SizedBox(key: ValueKey('empty'), height: 62)
                      : _GraphBody(
                          key: const ValueKey('graph'),
                          history: _history!,
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // 길찾기 + 공유 (1:1)
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(17),
                      ),
                    ),
                    onPressed: () => _openDirections(s),
                    icon: const Icon(Icons.directions_walk_rounded, size: 20),
                    label: const Text(
                      '길찾기',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.scaffoldBackgroundColor,
                      foregroundColor: theme.colorScheme.onSurface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(17),
                      ),
                    ),
                    onPressed: () => _share(s),
                    child: const Text(
                      '공유',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 네이버지도 앱 도보 경로 (미설치 시 스토어)
  Future<void> _openDirections(Station s) async {
    final nmap = Uri.parse(
      'nmap://route/walk?dlat=${s.lat}&dlng=${s.lon}'
      '&dname=${Uri.encodeComponent('${stationNo(s.stationNo)}. ${s.stationNm}')}'
      '&appname=com.caadiq.seoulbike',
    );
    if (await canLaunchUrl(nmap)) {
      await launchUrl(nmap, mode: LaunchMode.externalApplication);
    } else {
      await launchUrl(
        Uri.parse('market://details?id=com.nhn.android.nmap'),
        mode: LaunchMode.externalApplication,
      );
    }
  }

  /// 대여소 현황 텍스트 공유
  Future<void> _share(Station s) async {
    final name = '${stationNo(s.stationNo)}. ${s.stationNm}';
    final status = s.totalBikeCnt != null
        ? '일반 ${s.generalBikeCnt ?? '-'} · 새싹 ${s.saessakBikeCnt ?? '-'} · 빈 자리 ${s.emptyRackCnt ?? '-'}'
        : '실시간 정보 없음';
    // 네이버 지도 (핀 표시) — 앱 설치 시 앱으로 연결됨
    final mapUrl =
        'https://m.map.naver.com/map.naver?lat=${s.lat}&lng=${s.lon}'
        '&dlevel=13&pinType=site&pinTitle=${Uri.encodeComponent(name)}';
    await SharePlus.instance.share(
      ShareParams(text: '🚲 $name\n$status\n지도: $mapUrl'),
    );
  }
}

/// 그래프 본문 — y축 최대/최소 + 스파크라인 + x축 시간 (총 높이 62 고정)
class _GraphBody extends StatelessWidget {
  final List<({DateTime at, int cnt})> history;
  const _GraphBody({super.key, required this.history});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final counts = history.map((e) => e.cnt).toList();
    final min = counts.reduce((a, b) => a < b ? a : b);
    final max = counts.reduce((a, b) => a > b ? a : b);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(fontSize: 10);
    return Column(
      children: [
        Row(
          children: [
            SizedBox(
              height: 44,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('$max대', style: labelStyle),
                  Text('$min대', style: labelStyle),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Sparkline(
                values: counts,
                color: theme.colorScheme.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.only(left: 28),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final i in [
                0,
                history.length ~/ 3,
                history.length * 2 ~/ 3,
                history.length - 1,
              ])
                Text('${history[i].at.hour}시', style: labelStyle),
            ],
          ),
        ),
      ],
    );
  }
}

class _BigNum extends StatelessWidget {
  final String label;
  final int? value;
  final bool highlight;
  const _BigNum({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            Text(
              value?.toString() ?? '-',
              style: theme.textTheme.displaySmall?.copyWith(
                color: highlight && (value ?? 0) > 0
                    ? theme.colorScheme.primary
                    : null,
              ),
            ),
            const SizedBox(height: 2),
            Text(label, style: theme.textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}

/// 즐겨찾기 하트 토글 — FavoriteStore와 연동
class _HeartButton extends StatelessWidget {
  final String stationId;
  const _HeartButton({required this.stationId});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<Set<String>>(
      valueListenable: FavoriteStore.instance,
      builder: (context, favorites, _) {
        final isFav = favorites.contains(stationId);
        return Material(
          color: isFav ? AppColors.heartBg : theme.scaffoldBackgroundColor,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => FavoriteStore.instance.toggle(stationId),
            child: SizedBox(
              width: 44,
              height: 44,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, anim) =>
                    ScaleTransition(scale: anim, child: child),
                child: Icon(
                  isFav
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  key: ValueKey(isFav),
                  size: 22,
                  color: isFav ? AppColors.heart : theme.colorScheme.outline,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
