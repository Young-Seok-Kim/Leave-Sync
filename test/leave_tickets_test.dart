import 'package:flutter_test/flutter_test.dart';
import 'package:leavesync/presentation/home/leave_tickets.dart';

Map<String, dynamic> leave(String start, double days, [String? end]) =>
    {'date': DateTime.parse(start), 'endDate': DateTime.parse(end ?? start), 'deduction': days};

void main() {
  final now = DateTime(2026, 12, 24, 15);
  double sum(List<Ticket> t, [TicketState? s]) =>
      t.where((p) => s == null || p.state == s).fold(0.0, (a, p) => a + p.size);

  test('언제나 날짜순이고 합이 총 연차와 같다', () {
    final t = layoutTickets(17, [
      leave('2026-10-29', .25),
      leave('2026-08-31', .5),
      leave('2026-08-12', 1),
      leave('2026-12-30', 2, '2026-12-31'),
      leave('2026-08-07', .5),
      leave('2026-08-13', .25),
    ], now: now);
    final days = [for (final p in t) if (p.event != null && p.first) (p.event!['date'] as DateTime).day];
    expect(days, [7, 12, 13, 31, 29, 30]);
    expect([sum(t), sum(t, TicketState.used), sum(t, TicketState.planned)], [17, 2.5, 2]);
  });

  test('폭은 하루, 반차, 반반차 순으로 좁고 서로 겹치지 않는다', () {
    final t = layoutTickets(3, [leave('2026-09-01', 1), leave('2026-09-02', .5), leave('2026-09-03', .25)], now: now);
    expect(t[0].width > t[1].width && t[1].width > t[2].width, isTrue);
    for (var i = 1; i < t.length; i++) {
      if (t[i].row == t[i - 1].row) expect(t[i].x, closeTo(t[i - 1].x + t[i - 1].width, 1e-6));
    }
  });

  test('한 줄을 넘치지 않는다', () {
    final t = layoutTickets(9, [
      leave('2026-08-07', .5),
      leave('2026-08-08', .25),
      leave('2026-08-12', 5, '2026-08-19'),
    ], now: now);
    expect(t.every((p) => p.x + p.width <= 5 + 1e-6), isTrue);
    expect(t.last.size, .25);
  });

  test('마지막 날이 오늘이면 아직 예정이다', () {
    expect(layoutTickets(1, [leave('2026-12-23', 1, '2026-12-24')], now: now).single.state, TicketState.planned);
    expect(layoutTickets(1, [leave('2026-12-23', 1)], now: now).single.state, TicketState.used);
  });

  test('총 연차보다 많이 써도 넘치지 않고, 총 연차가 0이면 비어 있다', () {
    final t = layoutTickets(2, [leave('2026-08-10', 3), leave('2026-09-10', 1)], now: now);
    expect([sum(t), sum(t, TicketState.used)], [2, 2]);
    expect(layoutTickets(0, []), isEmpty);
  });
}
