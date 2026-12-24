import 'package:flutter_test/flutter_test.dart' hide same;
import 'package:qurani/domain/study.dart';
import 'package:qurani/domain/sync.dart';

Row row(String id, [int v = 1]) => {'id': id, 'v': v};
Rows rows(List<Row> list) => {for (final r in list) '${r['id']}': r};

void main() {
  test('ranges of verses join, split and count', () {
    expect(addRange('', 1, 5), '1-5');
    expect(addRange('1-5,9', 6, 8), '1-9');
    expect(addRange('10-12', 2, 2), '2,10-12');
    expect(removeRange('1-9', 4, 5), '1-3,6-9');
    expect(removeRange('1-3', 1, 3), '');
    expect(joinRanges('1-3', '3-6,8'), '1-6,8');
    expect(countVerses('1-3,8'), 4);
    expect([covers('1-9', 2, 9), covers('1-3,5-9', 2, 6)], [true, false]);
  });
  test('days are counted across months and clock changes', () {
    expect([addDays('2026-12-31', 1), addDays('2028-02-28', 1), daysBetween('2026-03-01', '2026-11-01')], ['2027-01-01', '2028-02-29', 245]);
  });
  test('a remembered surah is reviewed later each time, a forgotten one tomorrow', () {
    expect(nextReview(0, true, '2026-12-24'), (level: 1, dueOn: '2026-12-27'));
    expect(nextReview(6, true, '2026-12-24').level, 6);
    expect(nextReview(4, false, '2026-12-24'), (level: 0, dueOn: '2026-12-25'));
  });
  test("the khatma ends on its last day, and today's goal holds still while reading", () {
    Khatma k(int page) => Khatma(startedOn: '2026-12-01', days: 30, page: page);
    final one = khatmaToday(k(0), 0, '2026-12-01'), half = khatmaToday(k(10), 10, '2026-12-01');
    expect([one.from, one.until], [1, 21]);
    expect([half.from, half.until, half.done], [11, 21, false]);
    expect(khatmaToday(k(21), 21, '2026-12-01').done, true);
    var page = 0;
    for (var d = 0; d < 30; d++) {
      page = khatmaToday(k(page), 0, addDays('2026-12-01', d)).until;
    }
    expect(page, 604);
    final missed = khatmaToday(k(0), 0, '2027-01-10');
    expect([missed.late, missed.until, khatmaToday(k(604), 0, '2026-12-20').finished], [true, 604, true]);
  });
  test("a run of days isn't broken by a today that has only begun", () {
    expect(streak({'2026-12-22': 1, '2026-12-23': 4}, '2026-12-24'), 2);
    expect(streak({'2026-12-22': 1, '2026-12-24': 4}, '2026-12-24'), 1);
    expect(streak({}, '2026-12-24'), 0);
  });

  test('first sign-in joins both sides and saves what only the device had', () {
    final r = merge(local: rows([row('a')]), remote: rows([row('b')]));
    expect(r.rows.keys.toSet(), {'a', 'b'});
    expect([r.push, r.drop], [[row('a')], <Row>[]]);
  });
  test('something deleted on another device stays deleted here', () {
    final r = merge(base: rows([row('a')]), local: rows([row('a')]), remote: {});
    expect([r.rows, r.push, r.drop], [isEmpty, isEmpty, isEmpty]);
  });
  test('something deleted here is deleted in the account', () {
    expect(merge(base: rows([row('a')]), local: {}, remote: rows([row('a')])).drop, [row('a')]);
  });
  test('a change beats a deletion on the other side', () {
    expect(merge(base: rows([row('a')]), local: rows([row('a', 2)]), remote: {}).push, [row('a', 2)]);
    final theirs = merge(base: rows([row('a')]), local: {}, remote: rows([row('a', 2)]));
    expect([theirs.rows['a'], theirs.drop], [row('a', 2), isEmpty]);
  });
  test('when both sides changed, the account wins unless a rule joins them', () {
    final base = rows([row('a')]), local = rows([row('a', 5)]), remote = rows([row('a', 3)]);
    expect(merge(base: base, local: local, remote: remote).rows['a']!['v'], 3);
    expect(merge(base: base, local: local, remote: remote, join: (l, r) => (l['v'] as int) > (r['v'] as int) ? l : r).rows['a']!['v'], 5);
  });
  test("the order of an object's keys, and 1.0 for 1, are not changes", () {
    expect(same({'a': 1, 'b': {'c': 2, 'd': 3}}, {'b': {'d': 3.0, 'c': 2}, 'a': 1.0}), true);
    expect(changes(rows([row('a')]), rows([row('a')])).push, isEmpty);
  });
}
