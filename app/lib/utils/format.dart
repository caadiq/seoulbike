/// 갱신 시각 → "방금 전 / N초 전 / N분 전"
String timeAgo(DateTime? time) {
  if (time == null) return '실시간 정보 없음';
  final diff = DateTime.now().difference(time);
  if (diff.inSeconds < 10) return '방금 전';
  if (diff.inSeconds < 60) return '${diff.inSeconds}초 전';
  if (diff.inMinutes < 60) return '${diff.inMinutes}분 전';
  return '${diff.inHours}시간 전';
}

/// "00108" → "108" (대여소 번호 표기)
String stationNo(String? no) {
  if (no == null || no.isEmpty) return '';
  return (int.tryParse(no) ?? no).toString();
}

/// 거리 → "123m / 1.2km"
String distanceText(int? m) {
  if (m == null) return '';
  if (m < 1000) return '${m}m';
  return '${(m / 1000).toStringAsFixed(1)}km';
}
