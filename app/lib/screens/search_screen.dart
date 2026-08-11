import 'dart:async';

import 'package:flutter/material.dart';

import '../models/station.dart';
import '../services/api_service.dart';
import '../services/search_history_store.dart';
import '../utils/format.dart';
import '../widgets/station_list_sheet.dart' show StationRow;

/// 검색 화면 (F6·F7) — 검색 전: 최근 검색어 + 인기 대여소 / 검색 중: 무한 스크롤 결과
/// 대여소를 고르면 Navigator.pop(station) → 지도가 이동·시트 표시
class SearchScreen extends StatefulWidget {
  final double? myLat;
  final double? myLon;
  const SearchScreen({super.key, this.myLat, this.myLon});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _debounce;

  String _query = '';
  List<Station> _results = [];
  int _page = 0;
  bool _hasMore = false;
  bool _searching = false;
  int _requestSeq = 0; // 늦게 도착한 이전 검색 응답 무시용

  // 인기 대여소 (진입 시 1회)
  List<Station> _popular = [];
  String? _popularBaseDate;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadPopular();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadPopular() async {
    try {
      final result = await ApiService().popular(
        limit: 10,
        lat: widget.myLat,
        lon: widget.myLon,
      );
      if (mounted) {
        setState(() {
          _popular = result.stations;
          _popularBaseDate = result.baseDate;
        });
      }
    } catch (_) {
      // 인기 목록은 부가 정보 — 실패해도 검색은 동작
    }
  }

  void _onTextChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _startSearch(text.trim());
    });
    setState(() {}); // clear 버튼 표시 갱신
  }

  Future<void> _startSearch(String q) async {
    _query = q;
    if (q.isEmpty) {
      setState(() {
        _results = [];
        _hasMore = false;
        _searching = false;
      });
      return;
    }
    final seq = ++_requestSeq;
    setState(() => _searching = true);
    try {
      final page = await ApiService().search(
        q: q,
        page: 0,
        lat: widget.myLat,
        lon: widget.myLon,
      );
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _results = page.stations;
        _page = 0;
        _hasMore = page.hasMore;
        _searching = false;
      });
    } catch (_) {
      if (mounted && seq == _requestSeq) setState(() => _searching = false);
    }
  }

  Future<void> _loadMore() async {
    if (_searching || !_hasMore || _query.isEmpty) return;
    final seq = ++_requestSeq;
    setState(() => _searching = true);
    try {
      final page = await ApiService().search(
        q: _query,
        page: _page + 1,
        lat: widget.myLat,
        lon: widget.myLon,
      );
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _results = [..._results, ...page.stations];
        _page += 1;
        _hasMore = page.hasMore;
        _searching = false;
      });
    } catch (_) {
      if (mounted && seq == _requestSeq) setState(() => _searching = false);
    }
  }

  void _onScroll() {
    if (_scrollController.position.pixels >
        _scrollController.position.maxScrollExtent - 300) {
      _loadMore();
    }
  }

  void _select(Station s, {bool saveQuery = false}) {
    if (saveQuery) SearchHistoryStore.instance.add(_query);
    Navigator.of(context).pop(s);
  }

  void _useTerm(String term) {
    _textController.text = term;
    _textController.selection = TextSelection.collapsed(offset: term.length);
    _startSearch(term);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // 시안: 배경은 surface(흰색), 검색바·칩은 ground 톤 — 지도 홈과 반전된 관계
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            // 검색바 (시안: 뒤로가기 버튼 없이 풀 너비 필 — 시스템 뒤로가기로 닫음)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: Container(
                height: 54,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(
                  color: theme.scaffoldBackgroundColor,
                  borderRadius: BorderRadius.circular(27),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.search_rounded,
                      size: 21,
                      color: theme.colorScheme.outline,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _textController,
                        autofocus: true,
                        onChanged: _onTextChanged,
                        onSubmitted: (text) {
                          final t = text.trim();
                          if (t.isEmpty) return;
                          SearchHistoryStore.instance.add(t);
                          _startSearch(t);
                        },
                        textInputAction: TextInputAction.search,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 15.5,
                        ),
                        decoration: const InputDecoration(
                          hintText: '대여소 이름, 번호, 주소 검색',
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                    if (_textController.text.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          _textController.clear();
                          _startSearch('');
                        },
                        child: Icon(
                          Icons.cancel_rounded,
                          size: 19,
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: _query.isEmpty ? _buildIdle(theme) : _buildResults(theme),
            ),
          ],
        ),
      ),
    );
  }

  // ── 검색 전: 최근 검색어 + 인기 대여소 ──────────────────────

  Widget _buildIdle(ThemeData theme) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        ValueListenableBuilder<List<String>>(
          valueListenable: SearchHistoryStore.instance,
          builder: (context, history, _) {
            if (history.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _sectionTitle(theme, '최근 검색'),
                    GestureDetector(
                      onTap: SearchHistoryStore.instance.clear,
                      child: Text('지우기', style: theme.textTheme.labelSmall),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final term in history)
                      _HistoryChip(
                        term: term,
                        onTap: () => _useTerm(term),
                        onDelete: () =>
                            SearchHistoryStore.instance.remove(term),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            );
          },
        ),
        if (_popular.isNotEmpty) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _sectionTitle(theme, '인기 대여소'),
              if (_popularBaseDate != null)
                Text(
                  '$_popularBaseDate 기준',
                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5),
                ),
            ],
          ),
          const SizedBox(height: 4),
          for (final (i, s) in _popular.indexed)
            _PopularRow(rank: i + 1, station: s, onTap: () => _select(s)),
        ],
      ],
    );
  }

  Widget _sectionTitle(ThemeData theme, String text) {
    return Text(
      text,
      style: theme.textTheme.labelSmall?.copyWith(
        fontWeight: FontWeight.w700,
        fontSize: 14,
      ),
    );
  }

  // ── 검색 결과: 무한 스크롤 ──────────────────────────────────

  Widget _buildResults(ThemeData theme) {
    if (_results.isEmpty) {
      return Center(
        child: _searching
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            : Text('검색 결과가 없습니다.', style: theme.textTheme.labelSmall),
      );
    }
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      itemCount: _results.length + (_hasMore ? 1 : 0),
      itemBuilder: (context, i) {
        if (i >= _results.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        return StationRow(
          station: _results[i],
          onTap: (s) => _select(s, saveQuery: true),
        );
      },
    );
  }
}

/// 최근 검색어 칩
class _HistoryChip extends StatelessWidget {
  final String term;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  const _HistoryChip({
    required this.term,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.scaffoldBackgroundColor,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                term,
                style: theme.textTheme.bodyMedium?.copyWith(fontSize: 14.5),
              ),
              const SizedBox(width: 7),
              GestureDetector(
                onTap: onDelete,
                child: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: theme.colorScheme.outlineVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 인기 대여소 랭킹 행 — 순위 + 이름 + 전일 대여 건수
class _PopularRow extends StatelessWidget {
  final int rank;
  final Station station;
  final VoidCallback onTap;
  const _PopularRow({
    required this.rank,
    required this.station,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = station;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            SizedBox(
              width: 28,
              child: Text(
                '$rank',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 17,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(width: 10),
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
                      if (s.district != null) s.district!,
                      if (s.distance != null) distanceText(s.distance),
                    ].join(' · '),
                    style: theme.textTheme.labelSmall?.copyWith(fontSize: 12),
                  ),
                ],
              ),
            ),
            if (s.rentCnt != null)
              Text(
                '${s.rentCnt}회',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
