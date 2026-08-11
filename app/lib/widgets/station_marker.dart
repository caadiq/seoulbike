import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// 지도 마커로 캡처되는 스퀴클 뱃지 (docs/DESIGN.md §4.3)
/// 상태색 배경 + 자전거 수.
/// 그림자가 잘리지 않게 캡처 캔버스에 투명 여백(_pad)을 둔다 — 꼬리 끝이
/// 바닥에 닿아 있으므로 마커 anchor(0.5, 1.0)는 그대로 유효하다.
class StationMarkerBadge extends StatelessWidget {
  final int? count; // null = 실시간 없음(회색)
  const StationMarkerBadge({super.key, required this.count});

  static const double _pad = 9; // 그림자 여백 (좌·우·상)
  static const double width = 40 + _pad * 2;
  static const double height = 47 + _pad; // 정사각 뱃지 40 + 꼬리 7 (시안 §4.3)

  @override
  Widget build(BuildContext context) {
    final color = count == null ? AppColors.noData : AppColors.byCount(count);
    return SizedBox(
      width: width,
      height: height,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: _pad),
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(13),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x47141D17),
                  blurRadius: 6,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: Text(
              count?.toString() ?? '-',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                fontFamily: 'Pretendard',
                height: 1,
              ),
            ),
          ),
          // 꼬리
          CustomPaint(size: const Size(12, 7), painter: _TailPainter(color)),
        ],
      ),
    );
  }
}

class _TailPainter extends CustomPainter {
  final Color color;
  _TailPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _TailPainter old) => old.color != color;
}
