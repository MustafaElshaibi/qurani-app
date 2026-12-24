/// Keeps a device and an account the same. Pure, so every case is unit tested. It matches the
/// website's src/lib/sync.js. Data is held as rows by key. `base` is what both sides last agreed
/// on, which is what tells something deleted here from something added there.
library;

import 'dart:convert';

typedef Row = Map<String, dynamic>;
typedef Rows = Map<String, Row>;

/// The database hands objects back with their keys in another order and 1.0 as 1, so neither may count.
Object? canonical(Object? v) => switch (v) {
  Map() => {for (final k in v.keys.map((k) => '$k').toList()..sort()) k: canonical(v[k])},
  List() => [for (final x in v) canonical(x)],
  double() when v == v.truncateToDouble() && v.abs() < 1e15 => v.toInt(),
  _ => v,
};

bool same(Object? a, Object? b) => jsonEncode(canonical(a)) == jsonEncode(canonical(b));

typedef Join = Row Function(Row mine, Row theirs);
typedef Merged = ({Rows rows, List<Row> push, List<Row> drop});

/// [join] settles a row that changed on both sides. The account's version wins unless told otherwise.
Merged merge({Rows base = const {}, required Rows local, required Rows remote, Join? join}) {
  final rows = <String, Row>{};
  final push = <Row>[];
  final drop = <Row>[];
  for (final key in {...remote.keys, ...local.keys, ...base.keys}) {
    final b = base[key], l = local[key], r = remote[key];
    final Row? kept;
    if (same(l, b)) {
      kept = r;
    } else if (same(r, b)) {
      kept = l;
    } else {
      // Removed on one side, changed on the other: keep it.
      kept = l != null && r != null ? (join?.call(l, r) ?? r) : (l ?? r);
    }
    if (kept != null) rows[key] = kept;
    if (same(kept, r)) continue;
    if (kept != null) {
      push.add(kept);
    } else {
      drop.add(r!);
    }
  }
  return (rows: rows, push: push, drop: drop);
}

/// What changed on this device since the last agreement.
({List<Row> push, List<Row> drop}) changes(Rows base, Rows local) => (
  push: [for (final e in local.entries) if (!same(e.value, base[e.key])) e.value],
  drop: [for (final e in base.entries) if (!local.containsKey(e.key)) e.value],
);
