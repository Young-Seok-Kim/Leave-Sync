import 'package:flutter/material.dart';
import '../../core/theme/app_palette.dart';
import '../../data/providers/leave_provider.dart';

enum TicketState { used, planned, left }

/// 화면에 놓인 쿠폰 한 조각. 높이는 모두 같고 폭으로 하루·반차·반반차를 구분한다.
class Ticket {
  /// 연차 개수. 1, 0.5, 0.25 중 하나
  final double size;
  final TicketState state;
  final Map<String, dynamic>? event;

  /// 휴가의 첫 조각인지. 날짜는 여기에만 적는다
  final bool first;

  /// 놓인 자리. [x] 는 한 장 폭을 1로 본 줄 안의 시작 위치
  final int row;
  final double x;

  const Ticket(this.size, this.state, this.event, this.first, this.row, this.x);

  /// 차지하는 폭. 반반차는 날짜가 들어가도록 4분의 1보다 조금 넓게 잡는다
  double get width => widthOf(size);

  static double widthOf(double size) => size == .25 ? .36 : size;
}

/// 휴가를 날짜순으로 한 조각씩 놓고, 남은 연차를 그 뒤에 잇는다. 한 줄에 [columns] 장.
/// 총 연차보다 많이 쓴 몫은 잘라낸다.
List<Ticket> layoutTickets(double total, List<Map<String, dynamic>> cycleEvents, {int columns = 5, DateTime? now}) {
  const eps = 1e-6;
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final sorted = [...cycleEvents]..sort((a, b) => leaveEventDate(a).compareTo(leaveEventDate(b)));

  final placed = <Ticket>[];
  var row = 0;
  double x = 0;
  void put(double size, TicketState state, Map<String, dynamic>? event, bool first) {
    final width = Ticket.widthOf(size);
    if (x + width > columns + eps) {
      row++;
      x = 0;
    }
    placed.add(Ticket(size, state, event, first, row, x));
    x += width;
  }

  void split(double days, TicketState state, [Map<String, dynamic>? event]) {
    var first = true;
    for (final size in const [1.0, .5, .25]) {
      while (days > size - eps) {
        put(size, state, event, first);
        first = false;
        days -= size;
      }
    }
  }

  double budget = total;
  for (final e in sorted) {
    final days = ((e['deduction'] ?? 0.0) as double).clamp(0.0, budget < 0 ? 0.0 : budget).toDouble();
    split(days, leaveEndDay(e).isBefore(today) ? TicketState.used : TicketState.planned, e);
    budget -= days;
  }
  split(budget, TicketState.left);
  return placed;
}

/// 휴가의 마지막 날. 종료일이 없거나 시작일보다 앞이면 시작일로 본다
DateTime leaveEndDay(Map<String, dynamic> e) {
  final s = leaveEventDate(e);
  final raw = e['endDate'];
  final end = raw == null ? s : (raw is DateTime ? raw : DateTime.parse(raw.toString())).toLocal();
  final d = end.isBefore(s) ? s : end;
  return DateTime(d.year, d.month, d.day);
}

/// 연차 한 개가 쿠폰 한 장. 남은 장은 모래색, 예정된 장은 테두리만, 쓴 장은 짙은 바다색으로 그린다.
class LeaveTickets extends StatelessWidget {
  final double total;
  final List<Map<String, dynamic>> events;
  final String semanticsLabel;
  final void Function(Map<String, dynamic> event) onTapEvent;

  const LeaveTickets({
    super.key,
    required this.total,
    required this.events,
    required this.semanticsLabel,
    required this.onTapEvent,
  });

  static const double _gap = 4;

  @override
  Widget build(BuildContext context) {
    final tickets = layoutTickets(total, events, columns: total <= 30 ? 5 : 8);
    if (tickets.isEmpty) return const SizedBox.shrink();
    final columns = total <= 30 ? 5 : 8;

    return LayoutBuilder(builder: (context, box) {
      final unit = (box.maxWidth + _gap) / columns;
      const h = 42.0;
      final rects = [
        for (final t in tickets)
          Rect.fromLTWH(
            t.x * unit,
            t.row * (h + _gap),
            t.width * unit - _gap,
            h,
          ),
      ];
      return Semantics(
        label: semanticsLabel,
        child: GestureDetector(
          onTapUp: (d) {
            final i = rects.indexWhere((r) => r.inflate(_gap / 2).contains(d.localPosition));
            final event = i < 0 ? null : tickets[i].event;
            if (event != null) onTapEvent(event);
          },
          child: CustomPaint(
            size: Size(box.maxWidth, (tickets.last.row + 1) * (h + _gap) - _gap),
            painter: _TicketPainter(tickets, rects),
          ),
        ),
      );
    });
  }
}

class _TicketPainter extends CustomPainter {
  final List<Ticket> tickets;
  final List<Rect> rects;

  const _TicketPainter(this.tickets, this.rects);

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < tickets.length; i++) {
      final t = tickets[i];
      _body(canvas, rects[i], t.state);
      if (t.event != null && t.first) _label(canvas, rects[i], t.event!);
    }
  }

  /// 네 모서리를 둥글게 파낸 티켓 모양. 옆면을 파면 좁은 반반차에서 날짜와 겹친다
  Path _shape(Rect r) {
    final cuts = Path();
    for (final c in [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
      cuts.addOval(Rect.fromCircle(center: c, radius: 5));
    }
    return Path.combine(PathOperation.difference, Path()..addRect(r), cuts);
  }

  void _body(Canvas canvas, Rect r, TicketState state) {
    final shape = _shape(r);
    if (state != TicketState.planned) {
      canvas.drawPath(shape, Paint()..color = state == TicketState.left ? AppPalette.sand : AppPalette.deep);
      return;
    }
    // 선이 모양 밖으로 나가지 않게 안쪽만 남긴다
    canvas.save();
    canvas.clipPath(shape);
    canvas.drawPath(
        shape,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
    canvas.restore();
  }

  void _label(Canvas canvas, Rect r, Map<String, dynamic> event) {
    final d = leaveEventDate(event);
    // 여러 날 휴가는 첫 장에만 적고 이어진다는 표시를 붙인다
    final more = ((event['deduction'] ?? 0.0) as double) > 1 ? '~' : '';
    TextPainter make(double size) => TextPainter(
          text: TextSpan(
              text: '${d.month}.${d.day}$more',
              style: TextStyle(fontFamily: AppPalette.display, fontSize: size, color: Colors.white)),
          textDirection: TextDirection.ltr,
        )..layout();
    // 한 장과 반 장은 같은 크기로 적고, 좁은 반반차만 폭에 맞춰 줄인다
    var t = make(14);
    final room = r.width - 3;
    if (t.width > room) t = make(14 * room / t.width);
    t.paint(canvas, r.center - Offset(t.width / 2, t.height / 2));
  }

  @override
  bool shouldRepaint(_TicketPainter old) => old.tickets != tickets || old.rects != rects;
}
