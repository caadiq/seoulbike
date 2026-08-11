import 'package:flutter/material.dart';

/// 지도 위에 '떠 있는' 라운드 카드 모달 (디자인 §4.2) — 상세/목록 카드 공용
Future<T?> showFloatingCard<T>(BuildContext context, {required Widget child}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    elevation: 0,
    // 내용이 기본 최대 높이를 넘어도 잘리지 않게
    isScrollControlled: true,
    builder: (context) => Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        0,
        10,
        10 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(26),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    ),
  );
}

/// 카드 상단 그랩바
class Grabber extends StatelessWidget {
  const Grabber({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 36,
        height: 4,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.outlineVariant,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}
