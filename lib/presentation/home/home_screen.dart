import 'package:leavesync/core/theme/app_palette.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:leavesync/presentation/home/add_leave_sheet.dart';
import 'package:leavesync/presentation/home/guide_dialog.dart';
import 'package:leavesync/presentation/home/leave_detail_sheet.dart';
import 'package:leavesync/presentation/home/leave_tickets.dart';
import 'package:leavesync/presentation/home/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/providers/leave_provider.dart';
import '../../data/services/google_calendar_service.dart';
import '../../data/services/notification_service.dart';
import 'package:url_launcher/url_launcher.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> with WidgetsBindingObserver {
  bool _showGuide = false;
  bool _isAddingLeave = false;
  // 요약 칩 표시 순서 (길게 눌러 끌어서 바꿀 수 있음)
  static const List<String> _defaultChipOrder = ['month', 'upcoming', 'past'];
  static const String _chipOrderKey = 'summary_chip_order';
  List<String> _chipOrder = List.of(_defaultChipOrder);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkFirstLaunch();
    _loadChipOrder();
    // 알림 권한은 홈 화면에 들어온 뒤 한 번 요청 (Android 13+). 설정에서 알림을 껐으면 묻지 않음
    if (ref.read(leaveStateProvider)?.remindersOn ?? true) {
      NotificationService.instance.requestPermission();
    }
    // 데이터 동기화는 Provider가 알아서 build 시점에 수행합니다.
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // 구글 캘린더 앱에서 수정/삭제한 내용이 서버에 반영되기까지 시간이 걸리므로
      // 돌아온 직후 한 번, 몇 초 뒤 한 번 더 새로고침합니다.
      for (final delay in const [Duration(seconds: 1), Duration(seconds: 5)]) {
        Future.delayed(delay, () {
          if (mounted) ref.read(holidayListProvider.notifier).refresh();
        });
      }
    }
  }

  Future<void> _loadChipOrder() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_chipOrderKey);
    if (saved == null || !mounted) return;
    // 저장된 순서에 없는 칩(새로 추가된 것)은 뒤에 붙임
    final order = [
      ...saved.where(_defaultChipOrder.contains),
      ..._defaultChipOrder.where((k) => !saved.contains(k)),
    ];
    setState(() => _chipOrder = order);
  }

  Future<void> _saveChipOrder() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_chipOrderKey, _chipOrder);
  }

  Future<void> _checkFirstLaunch() async {
    final prefs = await SharedPreferences.getInstance();
    final settings = ref.read(leaveStateProvider);
    final bool isFirst = prefs.getBool('is_first_launch') ?? true;

    if (isFirst) {
      setState(() => _showGuide = true);
      if (settings == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _showInitSettingDialog();
        });
      }
    }
  }

  void _showInitSettingDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("설정이 필요합니다 📅", style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text("정확한 연차 관리를 위해\n먼저 입사일을 설정해주세요."),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _openSettings();
            },
            child: const Text("설정하러 가기", style: TextStyle(color: AppPalette.brand, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _closeGuide() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_first_launch', false);
    setState(() => _showGuide = false);
  }

  /// 설정 화면에서 돌아오면 (캘린더 선택이 바뀌었을 수 있으므로) 목록을 다시 읽어옴
  Future<void> _openSettings() async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => const SettingsScreen()),
    );
    if (!mounted) return;
    if (result == SettingsScreen.resultLoggedOut) {
      // 로그아웃 → 로컬 설정을 지우면 MyApp 이 초기 화면(구글 로그인 버튼)으로 바꿔 준다.
      // 바로 구글 로그인 다이얼로그를 띄우지 않고 사용자가 버튼을 눌러 로그인하게 한다.
      await ref.read(leaveStateProvider.notifier).clearLocal();
    } else {
      ref.read(holidayListProvider.notifier).refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(leaveStateProvider);
    final holidayAsync = ref.watch(holidayListProvider);

    final total = settings?.totalLeave ?? 15.0;
    final DateTime? resetDate = settings?.resetDate;

    return Scaffold(
      backgroundColor: AppPalette.background,
      appBar: AppBar(
        title: const Text("내 연차"),
        // 아래 요약 면과 한 덩어리로 이어진다
        backgroundColor: AppPalette.brand,
        foregroundColor: Colors.white,
        titleTextStyle: const TextStyle(fontFamily: AppPalette.display, fontSize: 24, color: Colors.white),
        systemOverlayStyle: SystemUiOverlayStyle.light,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: "설정",
            onPressed: _openSettings,
          ),
        ],
      ),
      // AsyncValue의 상태에 따라 분기 처리 (기존 UI 레이아웃 유지)
      body: holidayAsync.when(
        // skipLoadingOnRefresh: true를 주면
        // 새로고침(refresh) 중에도 로딩 화면으로 가지 않고 기존 data를 계속 보여줍니다.
        skipLoadingOnRefresh: true,
        data: (allEvents) {
          // 잔여 연차는 항상 '현재 집계 주기' 기준
          final List<Map<String, dynamic>> cycleEvents;
          DateTimeRange? cycleRange;
          if (resetDate != null) {
            final p = currentPeriod(resetDate);
            cycleRange = DateTimeRange(start: p.start, end: p.end);
            cycleEvents = filterLeaveEvents(allEvents, p.start, p.end);
          } else {
            cycleEvents = allEvents;
          }
          final usedLeave = cycleEvents.fold<double>(0.0, (sum, item) => sum + (item['deduction'] ?? 0.0));
          final remaining = (total - usedLeave).clamp(0.0, total);

          // 상세 내역은 현재 집계 주기 기준
          final displayEvents = cycleRange == null
              ? allEvents
              : filterLeaveEvents(allEvents, cycleRange.start, cycleRange.end);

          return Stack(
            children: [
              _buildMainContent(total, remaining, allEvents, displayEvents, cycleRange, resetDate),
              if (_showGuide)
                Container(
                  color: Colors.black.withOpacity(0.85),
                  width: double.infinity,
                  height: double.infinity,
                  child: Center(child: GuideCard(onClose: _closeGuide)),
                ),

              // 백그라운드 로딩(새로고침/등록) 중임을 작게 표시
              if (holidayAsync.isRefreshing || _isAddingLeave)
                const Positioned(
                  top: 6,
                  right: 20,
                  child: SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  ),
                ),
            ],
          );
        },
        // 진짜 데이터가 '아예' 없을 때(맨 처음 실행 등)만 이 로딩이 돕니다.
        loading: () => const Center(child: CircularProgressIndicator(color: AppPalette.brand)),
        error: (err, stack) => _buildErrorView(err),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isAddingLeave ? null : _showAddLeaveSheet,
        label: const Text("연차 등록", style: TextStyle(fontFamily: AppPalette.display, fontSize: 18)),
        icon: const Icon(Icons.add),
        backgroundColor: AppPalette.ink,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  /// 동기화 실패 화면: 원인에 따라 "다시 로그인" 또는 "다시 시도" 제공
  Widget _buildErrorView(Object err) {
    final bool needLogin = err is NotSignedInException;
    final String message = needLogin
        ? "구글 계정 로그인이 필요합니다.\n로그인 후 캘린더 일정을 읽어올 수 있어요."
        : "캘린더 동기화 중 오류가 발생했습니다.\n네트워크 상태를 확인한 뒤 다시 시도해 주세요.";

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(needLogin ? Icons.account_circle_outlined : Icons.cloud_off,
                size: 64, color: AppPalette.sub),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppPalette.ink, height: 1.5)),
            if (!needLogin) ...[
              const SizedBox(height: 8),
              Text(
                err.toString(),
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: AppPalette.sub),
              ),
            ],
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => ref.read(holidayListProvider.notifier).refresh(),
              icon: const Icon(Icons.refresh),
              label: const Text("다시 시도"),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppPalette.brand,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => ref.read(holidayListProvider.notifier).reSignIn(),
              icon: const Icon(Icons.login, size: 18),
              label: const Text("다른 계정으로 다시 로그인"),
              style: TextButton.styleFrom(foregroundColor: AppPalette.brand),
            ),
          ],
        ),
      ),
    );
  }

  String _fmtDate(DateTime d) =>
      "${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}";

  String _fmtNum(double n) {
    if (n == n.toInt()) return n.toInt().toString();
    return n.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
  }

  /// 초기화일까지 남은 개월 수 (이번 달 포함, 최소 1)
  int _monthsLeft(DateTime reset) {
    final now = DateTime.now();
    final months = (reset.year - now.year) * 12 + (reset.month - now.month) + 1;
    return months < 1 ? 1 : months;
  }

  /// 남은 연차를 남은 개월 수로 나눈 월 평균 (소수 첫째 자리까지)
  double _monthlyAverage(double remaining, DateTime reset) {
    final avg = remaining / _monthsLeft(reset);
    return (avg * 10).floorToDouble() / 10;
  }

  DateTime _eventStart(Map<String, dynamic> e) =>
      e['date'] is DateTime ? e['date'] : DateTime.parse(e['date'].toString());

  Widget _buildMainContent(
    double total,
    double remaining,
    List<Map<String, dynamic>> allEvents,
    List<Map<String, dynamic>> events,
    DateTimeRange? displayRange,
    DateTime? resetDate,
  ) {
    return RefreshIndicator(
      onRefresh: () => ref.read(holidayListProvider.notifier).refresh(),
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _buildSummary(total, remaining, allEvents, events, resetDate)),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 4),
            sliver: SliverToBoxAdapter(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 12,
                children: [
                  const Text("휴가 내역", style: TextStyle(fontFamily: AppPalette.display, fontSize: 22)),
                  if (displayRange != null)
                    Text(
                      "${_fmtDate(displayRange.start)} ~ ${_fmtDate(displayRange.end)}",
                      style: const TextStyle(fontSize: 13, color: AppPalette.sub),
                    ),
                ],
              ),
            ),
          ),
          if (events.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 24, 20, 0),
                child: Text(
                  "이번 주기에 등록한 휴가가 없어요.\n아래 '연차 등록'으로 첫 휴가를 등록해 보세요.",
                  style: TextStyle(color: AppPalette.sub, height: 1.5),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverList(delegate: SliverChildListDelegate(_buildGroupedRows(events))),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      ),
    );
  }

  /// 이번 달 사용량과 다가오는 휴가를 한 줄로 요약. 탭하면 해당 목록을 보여줌
  Widget _buildUsageSummary(List<Map<String, dynamic>> events) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    // 지난 휴가는 현재 집계 주기 안의 것만 집계
    final resetDate = ref.read(leaveStateProvider)?.resetDate;
    final DateTime? cycleStart = resetDate == null ? null : currentPeriod(resetDate).start;

    final List<Map<String, dynamic>> upcomingEvents = [];
    final List<Map<String, dynamic>> pastEvents = [];
    double thisMonth = 0.0;
    double upcoming = 0.0;
    double past = 0.0;
    for (final e in events) {
      final d = _eventStart(e);
      final DateTime endRaw = e['endDate'] == null
          ? d
          : (e['endDate'] is DateTime ? e['endDate'] : DateTime.parse(e['endDate'].toString()));
      final DateTime endDay = endRaw.isBefore(d) ? d : DateTime(endRaw.year, endRaw.month, endRaw.day);
      final deduction = (e['deduction'] ?? 0.0) as double;
      if (d.year == now.year && d.month == now.month) {
        thisMonth += deduction;
      }
      // 진행 중인 연차(마지막 날이 아직 안 지남)는 다가오는 휴가로 취급
      if (!endDay.isBefore(todayStart)) {
        upcoming += deduction;
        upcomingEvents.add(e);
      } else if (cycleStart == null || !DateTime(d.year, d.month, d.day).isBefore(cycleStart)) {
        past += deduction;
        pastEvents.add(e);
      }
    }

    // 앞의 표시는 위 쿠폰 그림의 범례다. 테두리 = 예정된 휴가, 짙은 칸 = 쓴 휴가
    Widget chip(TicketState? mark, String text, VoidCallback onTap) => Material(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (mark != null) ...[
                    Container(
                      width: 14,
                      height: 10,
                      decoration: BoxDecoration(
                        color: mark == TicketState.used ? AppPalette.deep : null,
                        border: mark == TicketState.planned ? Border.all(color: Colors.white, width: 1.5) : null,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(text, style: const TextStyle(fontSize: 13, color: Colors.white, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        );

    final Map<String, Widget> chips = {
      'month': chip(
        null,
        "${now.month}월 ${_fmtNum(thisMonth)}개",
        () => _showMonthlySheet(DateTime(now.year, now.month), events),
      ),
      'upcoming': chip(
        TicketState.planned,
        "예정 ${_fmtNum(upcoming)}개",
        () => _showEventListSheet("다가오는 휴가", upcomingEvents, upcoming),
      ),
      'past': chip(
        TicketState.used,
        "지난 휴가 ${_fmtNum(past)}개",
        () => _showEventListSheet("이번 주기에 쓴 휴가", pastEvents, past),
      ),
    };

    // 한 줄로 가로 스크롤, 길게 눌러 끌면 순서 변경
    return SizedBox(
      height: MediaQuery.textScalerOf(context).scale(13) + 24,
      child: ReorderableListView(
        scrollDirection: Axis.horizontal,
        buildDefaultDragHandles: false,
        proxyDecorator: (child, index, animation) => Material(color: Colors.transparent, child: child),
        onReorder: (oldIndex, newIndex) {
          setState(() {
            if (newIndex > oldIndex) newIndex -= 1;
            final key = _chipOrder.removeAt(oldIndex);
            _chipOrder.insert(newIndex, key);
          });
          _saveChipOrder();
        },
        children: [
          for (int i = 0; i < _chipOrder.length; i++)
            ReorderableDelayedDragStartListener(
              key: ValueKey(_chipOrder[i]),
              index: i,
              child: Padding(
                padding: EdgeInsets.only(right: i == _chipOrder.length - 1 ? 0 : 8),
                child: Center(child: chips[_chipOrder[i]]!),
              ),
            ),
        ],
      ),
    );
  }

  /// 요약 칩을 눌렀을 때 해당 휴가 목록을 보여주는 시트
  void _showEventListSheet(String title, List<Map<String, dynamic>> events, double totalDeduction) {
    _showSheet(
      (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.45,
        minChildSize: 0.3,
        maxChildSize: 0.95,
        builder: (ctx, scrollController) => _buildDraggableSheetBody(
          scrollController: scrollController,
          title: title,
          events: events,
          totalDeduction: totalDeduction,
        ),
      ),
    );
  }

  /// 월 칩을 눌렀을 때 보여주는 시트. 좌우 화살표로 다른 달의 휴가도 볼 수 있고,
  /// 위로 끌면 화면 꽉 차게 늘어남
  void _showMonthlySheet(DateTime initialMonth, List<Map<String, dynamic>> allEvents) {
    DateTime month = initialMonth;
    _showSheet(
      (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.45,
        minChildSize: 0.3,
        maxChildSize: 0.95,
        builder: (ctx, scrollController) => StatefulBuilder(
          builder: (ctx, setSheetState) {
            final events = filterLeaveEvents(
              allEvents,
              DateTime(month.year, month.month, 1),
              DateTime(month.year, month.month + 1, 0),
            );
            final total = events.fold<double>(0.0, (sum, e) => sum + (e['deduction'] ?? 0.0));
            void shift(int delta) => setSheetState(() => month = DateTime(month.year, month.month + delta));

            return _buildDraggableSheetBody(
              scrollController: scrollController,
              title: "${month.year}년 ${month.month}월에 쓴 휴가",
              events: events,
              totalDeduction: total,
              onPrev: () => shift(-1),
              onNext: () => shift(1),
            );
          },
        ),
      ),
    );
  }

  /// 끌어서 늘릴 수 있는 시트 본문. 헤더(손잡이·제목·합계)는 위에 고정되고 목록만 스크롤되며,
  /// 헤더까지 스크롤 영역에 포함시켜 어디를 잡고 끌어도 시트가 늘어남.
  /// [onPrev]/[onNext] 가 있으면 양 끝에 월 이동 화살표를 둠
  Widget _buildDraggableSheetBody({
    required ScrollController scrollController,
    required String title,
    required List<Map<String, dynamic>> events,
    required double totalDeduction,
    VoidCallback? onPrev,
    VoidCallback? onNext,
  }) {
    final bool hasArrows = onPrev != null;
    // 홈의 휴가 내역과 같은 월별 묶음, 같은 색
    final rows = _buildGroupedRows(events);
    final countText = Text(
      "${events.length}번, 모두 ${_fmtNum(totalDeduction)}개",
      style: const TextStyle(fontSize: 14, color: AppPalette.sub),
    );
    final Widget titleRow = hasArrows
        ? Row(
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left, size: 28),
                color: AppPalette.brand,
                tooltip: "이전 달",
                onPressed: onPrev,
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(title, style: _sheetTitleStyle, textAlign: TextAlign.center),
                    const SizedBox(height: 2),
                    countText,
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right, size: 28),
                color: AppPalette.brand,
                tooltip: "다음 달",
                onPressed: onNext,
              ),
            ],
          )
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(child: Text(title, style: _sheetTitleStyle)),
                countText,
              ],
            ),
          );

    final header = Container(
      color: AppPalette.background,
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: AppPalette.line, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(height: 12),
          titleRow,
        ],
      ),
    );

    return CustomScrollView(
      controller: scrollController,
      slivers: [
        SliverPersistentHeader(
          pinned: true,
          delegate: _FixedHeaderDelegate(height: MediaQuery.textScalerOf(context).scale(hasArrows ? 58 : 34) + (hasArrows ? 54 : 46), child: header),
        ),
        if (events.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text("해당하는 휴가가 없습니다.", style: TextStyle(color: AppPalette.sub))),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (_, i) => rows[i],
                childCount: rows.length,
              ),
            ),
          ),
      ],
    );
  }

  static const TextStyle _sheetTitleStyle = TextStyle(fontFamily: AppPalette.display, fontSize: 22, color: AppPalette.ink);

  void _showSheet(WidgetBuilder builder) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppPalette.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      // 헤더 배경이 모서리를 덮지 않도록 시트 모양대로 잘라냄
      clipBehavior: Clip.antiAlias,
      builder: builder,
    );
  }


  /// 맨 위 바다색 면: 남은 개수, 쿠폰 그림, 초기화일, 목록으로 가는 칩
  Widget _buildSummary(
    double total,
    double remaining,
    List<Map<String, dynamic>> allEvents,
    List<Map<String, dynamic>> cycleEvents,
    DateTime? resetDate,
  ) {
    const body = TextStyle(color: Colors.white, fontSize: 15, height: 1.5);
    final reset = resetDate?.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    double used = 0, planned = 0;
    for (final e in cycleEvents) {
      final days = (e['deduction'] ?? 0.0) as double;
      leaveEndDay(e).isBefore(today) ? used += days : planned += days;
    }
    final all = "${_fmtNum(total)}개 중";
    final usage = used > 0 && planned > 0
        ? "$all ${_fmtNum(used)}개를 썼고, ${_fmtNum(planned)}개는 예정이에요"
        : used > 0
            ? "$all ${_fmtNum(used)}개를 썼어요"
            : planned > 0
                ? "$all ${_fmtNum(planned)}개가 예정이에요"
                : "${_fmtNum(total)}개를 아직 하나도 안 썼어요";
    final daysLeft = reset == null
        ? 0
        : DateTime(reset.year, reset.month, reset.day).difference(DateTime(now.year, now.month, now.day)).inDays;

    return Container(
      color: AppPalette.brand,
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                style: const TextStyle(fontFamily: AppPalette.display, color: Colors.white, height: 1.05),
                children: remaining > 0
                    ? [
                        TextSpan(text: _fmtNum(remaining), style: const TextStyle(fontSize: 80)),
                        const TextSpan(text: " 개 남았어요", style: TextStyle(fontSize: 28)),
                      ]
                    : const [TextSpan(text: "연차를 다 썼어요", style: TextStyle(fontSize: 40))],
              ),
            ),
          ),
          Text(usage, style: body),
          const SizedBox(height: 14),
          LeaveTickets(
            total: total,
            events: cycleEvents,
            semanticsLabel: "연차 ${_fmtNum(total)}개 중 ${_fmtNum(remaining)}개 남음",
            onTapEvent: _showDetail,
          ),
          if (reset != null) ...[
            const SizedBox(height: 14),
            Text(
              daysLeft > 0
                  ? "${reset.year}년 ${reset.month}월 ${reset.day}일에 초기화돼요. $daysLeft일 남았어요."
                  : "오늘까지 쓸 수 있어요. 내일 초기화돼요.",
              style: body.copyWith(fontWeight: FontWeight.w600),
            ),
            if (remaining > 0)
              Text(
                "한 달에 ${_fmtNum(_monthlyAverage(remaining, reset))}개꼴로 쓸 수 있어요 (이번 달 포함 ${_monthsLeft(reset)}개월)",
                style: body,
              ),
          ],
          const SizedBox(height: 14),
          _buildUsageSummary(allEvents),
        ],
      ),
    );
  }

  void _showDetail(Map<String, dynamic> event) => showLeaveDetailSheet(
        context,
        event: event,
        onOpenCalendar: () => _openEventInGoogleCalendar(event['id']),
      );

  /// 휴가 내역을 시작한 달별로 묶는다. 늦은 달이 위에 오고, 달마다 쓴 개수를 함께 적는다
  List<Widget> _buildGroupedRows(List<Map<String, dynamic>> events) {
    final sorted = [...events]..sort((a, b) => _eventStart(b).compareTo(_eventStart(a)));
    final months = <DateTime, List<Map<String, dynamic>>>{};
    for (final e in sorted) {
      final d = _eventStart(e);
      months.putIfAbsent(DateTime(d.year, d.month), () => []).add(e);
    }
    // 휴가가 모두 지나간 달은 제목도 회색으로 가라앉힌다
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    bool isOver(List<Map<String, dynamic>> list) => list.every((e) => leaveEndDay(e).isBefore(today));
    return [
      for (final MapEntry(key: month, value: list) in months.entries) ...[
        Container(
          margin: const EdgeInsets.only(top: 20),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: isOver(list) ? AppPalette.pastHeading : AppPalette.brandLight,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text("${month.year}년 ${month.month}월",
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isOver(list) ? AppPalette.pastHeadingText : AppPalette.ink)),
              ),
              Text(
                "모두 ${_fmtNum(list.fold<double>(0.0, (sum, e) => sum + (e['deduction'] ?? 0.0)))}개",
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isOver(list) ? AppPalette.pastHeadingText : AppPalette.ink),
              ),
            ],
          ),
        ),
        ...list.map(_buildEventTile),
      ],
    ];
  }

  /// 휴가 한 줄. 왼쪽에 날짜, 오른쪽에 쓴 개수
  Widget _buildEventTile(Map<String, dynamic> event) {
    final start = _eventStart(event);
    final startDay = DateTime(start.year, start.month, start.day);
    final endDay = leaveEndDay(event);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // 여러 날 연차는 마지막 날이 지나야 '지난 휴가', 기간 안에 오늘이 있으면 '오늘'
    final bool isPast = endDay.isBefore(today);
    final bool isToday = !startDay.isAfter(today) && !isPast;
    final int daysLeft = startDay.difference(today).inDays;

    // 현재 집계 주기 밖의 휴가는 이번 연차가 아니므로 따로 표시
    final resetDate = ref.read(leaveStateProvider)?.resetDate;
    String? cycleBadge;
    if (resetDate != null) {
      final cycle = currentPeriod(resetDate);
      if (startDay.isBefore(cycle.start)) {
        cycleBadge = "이전 주기 연차";
      } else if (startDay.isAfter(cycle.end)) {
        cycleBadge = "다음 주기 연차";
      }
    }

    final color = isPast ? AppPalette.past : AppPalette.ink;
    final small = TextStyle(fontSize: 13, color: isPast ? AppPalette.past : AppPalette.sub);
    final notes = [
      if (endDay != startDay) "${endDay.month}.${endDay.day} ${_weekday(endDay)}요일까지",
      if (daysLeft > 0) "$daysLeft일 뒤",
      if (isPast) "${today.difference(endDay).inDays}일 전",
    ].join(", ");

    Widget tag(String text, Color bg, Color fg) => Container(
          margin: const EdgeInsets.only(left: 8),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(5)),
          child: Text(text, style: TextStyle(fontSize: 12, color: fg, fontWeight: FontWeight.w600)),
        );

    return Material(
      color: isPast ? AppPalette.pastBackground : Colors.transparent,
      child: InkWell(
        // 탭: 구글 캘린더에서 바로 열기 (수정/삭제), 길게 누르기: 메모/장소 등 상세 보기
        onTap: () => _openEventInGoogleCalendar(event['id']),
        onLongPress: () => _showDetail(event),
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppPalette.line))),
          child: Row(
            children: [
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(84),
                child: Text.rich(
                  TextSpan(
                    text: "${start.month}.${start.day}",
                    style: TextStyle(fontFamily: AppPalette.display, fontSize: 24, color: color),
                    children: [TextSpan(text: " ${_weekday(start)}", style: const TextStyle(fontSize: 15))],
                  ),
                  maxLines: 1,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            event['title'],
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: color),
                          ),
                        ),
                        if (isToday) tag("오늘", AppPalette.sand, AppPalette.ink),
                        if (cycleBadge != null) tag(cycleBadge, AppPalette.accentLight, AppPalette.accent),
                      ],
                    ),
                    if (notes.isNotEmpty) Text(notes, style: small),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                "${_fmtNum((event['deduction'] ?? 0.0) as double)}개",
                style: TextStyle(fontFamily: AppPalette.display, fontSize: 20, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _weekday(DateTime d) => const ['월', '화', '수', '목', '금', '토', '일'][d.weekday - 1];

  /// 휴가 등록 시트에서 기간/종류/제목/장소/메모를 입력받아 앱에서 바로 캘린더에 등록
  Future<void> _showAddLeaveSheet() async {
    final request = await showAddLeaveSheet(context);
    if (request == null || !mounted) return;

    setState(() => _isAddingLeave = true);
    try {
      await ref.read(holidayListProvider.notifier).addLeave(request);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("'${request.title}' 일정을 캘린더에 등록했습니다."),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("등록 실패: 캘린더 쓰기 권한을 확인해 주세요.\n$e"),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppPalette.accent,
        ),
      );
    } finally {
      if (mounted) setState(() => _isAddingLeave = false);
    }
  }

  Future<void> _openEventInGoogleCalendar(String? eventId) async {
    if (eventId == null || eventId.isEmpty) return;
    final email = ref.read(calendarServiceProvider).currentEmail;
    if (email == null) return;
    final String url = "https://www.google.com/calendar/event?eid=${_encodeId(eventId, email)}";
    final Uri uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  /// 구글 캘린더 웹 링크의 eid 는 "<eventId> <계정이메일>" 을 base64 한 값
  String _encodeId(String id, String email) {
    return base64Encode(utf8.encode('$id $email')).replaceAll('=', '');
  }
}

/// 높이가 고정된 스크롤 고정 헤더
class _FixedHeaderDelegate extends SliverPersistentHeaderDelegate {
  final double height;
  final Widget child;
  const _FixedHeaderDelegate({required this.height, required this.child});

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => SizedBox.expand(child: child);

  @override
  bool shouldRebuild(_FixedHeaderDelegate oldDelegate) => oldDelegate.child != child || oldDelegate.height != height;
}
