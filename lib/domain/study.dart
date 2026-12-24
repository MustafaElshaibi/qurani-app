/// Rules for memorizing and for reading the whole Qur'an. They match the website's src/lib/study.js.
library;

import 'dart:math';

import 'quran.dart';

typedef Range = (int, int);

/// Verses known by heart are kept as text: "1-7,12"
List<Range> parseRanges(String? text) => [
  for (final part in (text ?? '').split(',').where((p) => p.isNotEmpty))
    if (part.split('-').map(int.parse).toList() case final n) (n.first, n.last),
];

String formatRanges(List<Range> ranges) => ranges.map((r) => r.$1 == r.$2 ? '${r.$1}' : '${r.$1}-${r.$2}').join(',');

List<Range> _tidy(List<Range> ranges) {
  final out = <Range>[];
  for (final (a, b) in [...ranges]..sort((x, y) => x.$1 - y.$1)) {
    if (out.isNotEmpty && a <= out.last.$2 + 1) {
      out.last = (out.last.$1, max(out.last.$2, b));
    } else {
      out.add((a, b));
    }
  }
  return out;
}

String addRange(String? text, int from, int to) => formatRanges(_tidy([...parseRanges(text), (from, to)]));
String joinRanges(String? a, String? b) => formatRanges(_tidy([...parseRanges(a), ...parseRanges(b)]));
String removeRange(String? text, int from, int to) => formatRanges([
  for (final (a, b) in parseRanges(text)) ...[
    if (a <= min(b, from - 1)) (a, min(b, from - 1)),
    if (max(a, to + 1) <= b) (max(a, to + 1), b),
  ],
]);
int countVerses(String? text) => parseRanges(text).fold(0, (n, r) => n + r.$2 - r.$1 + 1);
bool covers(String? text, int from, int to) => parseRanges(text).any((r) => r.$1 <= from && to <= r.$2);

/// Days as "2026-12-24" in the reader's own time zone.
String dayOf([DateTime? date]) {
  final d = date ?? DateTime.now();
  return '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';
}

DateTime _utc(String day) {
  final p = day.split('-').map(int.parse).toList();
  return DateTime.utc(p[0], p[1], p[2]);
}

String addDays(String day, int n) => dayOf(_utc(day).add(Duration(days: n)));
int daysBetween(String from, String to) => _utc(to).difference(_utc(from)).inDays;

/// Each time a surah is recalled without help, the next review moves further away.
const _reviewAfter = [1, 3, 7, 14, 30, 60, 120];
({int level, String dueOn}) nextReview(int level, bool remembered, String today) {
  final next = remembered ? min(level + 1, _reviewAfter.length - 1) : 0;
  return (level: next, dueOn: addDays(today, _reviewAfter[next]));
}

/// The reading plan: a khatma over a number of days.
class Khatma {
  const Khatma({required this.startedOn, required this.days, required this.page, this.completed = 0});
  factory Khatma.fromJson(Map<String, dynamic> j) =>
      Khatma(startedOn: '${j['started_on']}', days: (j['days'] as num).toInt(), page: (j['page'] as num).toInt(), completed: (j['completed'] as num? ?? 0).toInt());

  final String startedOn;
  final int days;

  /// The last page read.
  final int page;
  final int completed;

  Map<String, dynamic> toJson() => {'started_on': startedOn, 'days': days, 'page': page, 'completed': completed};
  Khatma copyWith({int? page, int? completed}) => Khatma(startedOn: startedOn, days: days, page: page ?? this.page, completed: completed ?? this.completed);
}

class KhatmaToday {
  const KhatmaToday({required this.last, required this.daysLeft, required this.goal, required this.from, required this.until, required this.done, required this.finished, required this.late});
  final String last;
  final int daysLeft;
  final int goal;
  final int from;
  final int until;
  final bool done;
  final bool finished;
  final bool late;
}

/// What today asks for so that the last page falls on the last day, shared evenly over the days
/// left. Pages already read today count towards it, so the goal stays still while reading.
KhatmaToday khatmaToday(Khatma k, int readToday, String today) {
  final last = addDays(k.startedOn, k.days - 1);
  final daysLeft = max(1, daysBetween(today, last) + 1);
  final start = max(0, k.page - readToday);
  final goal = ((totalPages - start) / daysLeft).ceil();
  final until = min(totalPages, start + goal);
  return KhatmaToday(
    last: last,
    daysLeft: daysLeft,
    goal: goal,
    from: min(totalPages, k.page + 1),
    until: until,
    done: k.page >= until,
    finished: k.page >= totalPages,
    late: daysBetween(last, today) > 0,
  );
}

/// Days in a row with something read, counting today only once it has something.
int streak(Map<String, int> days, String today) {
  var day = (days[today] ?? 0) > 0 ? today : addDays(today, -1);
  var n = 0;
  while ((days[day] ?? 0) > 0) {
    n++;
    day = addDays(day, -1);
  }
  return n;
}
