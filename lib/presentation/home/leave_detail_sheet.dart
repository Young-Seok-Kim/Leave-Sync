import 'package:leavesync/core/theme/app_palette.dart';
import 'package:leavesync/core/utils/memo_text.dart';
import 'package:flutter/material.dart';

/// 상세 사용 내역 항목을 탭했을 때 보여주는 상세 정보 시트
Future<void> showLeaveDetailSheet(
  BuildContext context, {
  required Map<String, dynamic> event,
  required VoidCallback onOpenCalendar,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) =>
        _LeaveDetailSheet(event: event, onOpenCalendar: onOpenCalendar),
  );
}

class _LeaveDetailSheet extends StatelessWidget {

  final Map<String, dynamic> event;
  final VoidCallback onOpenCalendar;

  const _LeaveDetailSheet({required this.event, required this.onOpenCalendar});

  DateTime _toDate(dynamic v) =>
      v is DateTime ? v : DateTime.parse(v.toString());

  String _fmt(DateTime d) =>
      "${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')} (${_weekday(d)})";

  String _weekday(DateTime d) =>
      const ['월', '화', '수', '목', '금', '토', '일'][d.weekday - 1];

  String _fmtNum(double n) => n == n.toInt()
      ? n.toInt().toString()
      : n.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');

  @override
  Widget build(BuildContext context) {
    final start = _toDate(event['date']).toLocal();
    DateTime end =
        event['endDate'] != null ? _toDate(event['endDate']).toLocal() : start;
    if (end.isBefore(start)) end = start;

    final bool sameDay = DateUtils.isSameDay(start, end);
    final bool allDay = event['allDay'] == true;
    final int dayCount = DateTime(end.year, end.month, end.day)
            .difference(DateTime(start.year, start.month, start.day))
            .inDays +
        1;

    String period;
    if (sameDay) {
      period = _fmt(start);
      if (!allDay) {
        period += "  ${_time(start)} ~ ${_time(end)}";
      }
    } else {
      period = "${_fmt(start)} ~ ${_fmt(end)}";
    }

    final deduction = (event['deduction'] ?? 0.0) as double;
    final String location = (event['location'] ?? '').toString().trim();
    final String memo = memoToPlainText((event['description'] ?? '').toString());
    final String calendarName = (event['calendarName'] ?? '').toString().trim();

    // 메모 등 내용이 길어도 하단 버튼이 항상 보이도록, 정보 영역만 스크롤되고 버튼은 고정
    final maxHeight = MediaQuery.of(context).size.height * 0.85;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: AppPalette.line,
                    borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    (event['title'] ?? '').toString(),
                    style: const TextStyle(
                        fontFamily: AppPalette.display, fontSize: 24),
                  ),
                ),
                const SizedBox(width: 12),
                Text("${_fmtNum(deduction)}개",
                    style: const TextStyle(
                        fontFamily: AppPalette.display,
                        fontSize: 24,
                        color: AppPalette.brand)),
              ],
            ),
            const SizedBox(height: 20),
            // 메모가 길면 이 영역만 스크롤되고 아래 버튼은 항상 보인다
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _row(
                        "기간",
                        dayCount > 1
                            ? "$period\n총 $dayCount일 (주말·공휴일 제외 ${_fmtNum(deduction)}개 차감)"
                            : period),
                    if (location.isNotEmpty)
                      _row("장소", location),
                    if (memo.isNotEmpty) _row("메모", memo),
                    if (calendarName.isNotEmpty)
                      _row("캘린더", calendarName),
                    if (location.isEmpty && memo.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Text("장소와 메모가 없는 일정입니다.",
                            style: TextStyle(fontSize: 12, color: AppPalette.sub)),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  onOpenCalendar();
                },
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text("구글 캘린더에서 열기 (수정/삭제)"),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppPalette.brand,
                  side: const BorderSide(color: AppPalette.brand),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _time(DateTime d) =>
      "${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}";

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 60,
            child: Text(label,
                style: const TextStyle(color: AppPalette.sub, fontSize: 13)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(
                    fontSize: 14, height: 1.4, color: AppPalette.ink)),
          ),
        ],
      ),
    );
  }
}
