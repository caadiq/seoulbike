import 'package:flutter/material.dart';

import '../models/station.dart';
import '../theme/app_colors.dart';
import '../utils/format.dart';
import 'floating_card.dart';

/// 대여소 목록 카드 (주변/즐겨찾기 공용) — 대여소 상세와 같은 플로팅 카드 언어
/// 데이터를 미리 받아서 열므로 처음부터 내용에 맞는 높이로 뜬다.
/// 항목 탭 시 카드를 닫고 onSelect 호출 (MapScreen이 지도 이동 + 상세 시트 표시)
void showStationListSheet(
  BuildContext context, {
  required String title,
  required IconData icon,
  required Color iconColor,
  required List<Station> stations,
  required void Function(Station station) onSelect,
  required String emptyMessage,
}) {
  showFloatingCard(
    context,
    child: _StationListSheet(
      title: title,
      icon: icon,
      iconColor: iconColor,
      stations: stations,
      onSelect: onSelect,
      emptyMessage: emptyMessage,
    ),
  );
}

class _StationListSheet extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color iconColor;
  final List<Station> stations;
  final void Function(Station station) onSelect;
  final String emptyMessage;
  const _StationListSheet({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.stations,
    required this.onSelect,
    required this.emptyMessage,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.6;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Grabber(),
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(icon, size: 16, color: iconColor),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(fontSize: 16),
                ),
                const SizedBox(width: 6),
                Text(
                  '${stations.length}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (stations.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Text(emptyMessage, style: theme.textTheme.labelSmall),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 8),
                  itemCount: stations.length,
                  itemBuilder: (context, i) => StationRow(
                    station: stations[i],
                    onTap: (s) {
                      Navigator.of(context).pop();
                      onSelect(s);
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 목록 한 줄 — 상태색 뱃지 + 이름 + 거리·종류
class StationRow extends StatelessWidget {
  final Station station;
  final void Function(Station station) onTap;
  const StationRow({super.key, required this.station, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = station;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => onTap(s),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: s.updatedAt == null
                    ? AppColors.noData
                    : AppColors.byCount(s.totalBikeCnt),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Text(
                s.totalBikeCnt?.toString() ?? '-',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${stationNo(s.stationNo).isNotEmpty ? '${stationNo(s.stationNo)}. ' : ''}${s.stationNm}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (s.distance != null) distanceText(s.distance),
                      if (s.generalBikeCnt != null) '일반 ${s.generalBikeCnt}',
                      if (s.saessakBikeCnt != null) '새싹 ${s.saessakBikeCnt}',
                    ].join(' · '),
                    style: theme.textTheme.labelSmall?.copyWith(fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: theme.colorScheme.outlineVariant,
            ),
          ],
        ),
      ),
    );
  }
}
