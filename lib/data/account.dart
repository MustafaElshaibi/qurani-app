import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/sync.dart';
import 'cloud.dart';
import 'library.dart';
import 'network.dart';
import 'settings.dart';
import 'store.dart';

typedef User = ({String id, String email, String name, String? avatarPath, String? avatarUrl, String createdAt});

/// Who is signed in, and keeping what they saved the same on this device, on the website and on
/// their other devices.
class Account extends ChangeNotifier {
  Account({required this.cloud, required this.library, required this.settings, required this.network, required this.store});

  static const _base = 'state/agreed.json'; // {userId, rows}: what this device and the account last agreed on
  static const _delay = Duration(seconds: 3);
  static const _stale = Duration(minutes: 2);

  /// Null when accounts are switched off in this build.
  final Cloud? cloud;
  final Library library;
  final Settings settings;
  final Network network;
  final Store store;

  User? user;
  bool syncing = false;
  StreamSubscription<Session?>? _sessions;
  Timer? _timer;
  DateTime? _loadedAt;
  Future<void> _queue = Future.value();
  bool _showing = false;

  bool get enabled => cloud != null;

  void start() {
    final cloud = this.cloud;
    if (cloud == null) return;
    _sessions = cloud.sessions.listen(_onSession);
    _onSession(cloud.session);
    library.addListener(_onChange);
    settings.addListener(_onChange);
    network.addListener(_onNetwork);
  }

  Future<void> _onSession(Session? s) async {
    if (s == null) {
      if (user != null) {
        user = null;
        notifyListeners();
      }
      return;
    }
    if (user?.id == s.userId) return;
    // Someone else was here and left without signing out: their data isn't for this account.
    final last = _agreed;
    if (last != null && last.userId != s.userId) _clearDevice();
    user = (id: s.userId, email: s.email, name: '', avatarPath: null, avatarUrl: null, createdAt: s.createdAt);
    notifyListeners();
    unawaited(_enqueue(_exchange).then<void>((_) {}, onError: (_) {}));
    await refreshProfile();
  }

  Future<void> refreshProfile() async {
    final u = user;
    if (u == null) return;
    try {
      final p = await cloud!.profile();
      if (user?.id != u.id) return;
      user = (id: u.id, email: u.email, name: p.name, avatarPath: p.avatarPath, avatarUrl: p.avatarUrl, createdAt: u.createdAt);
      notifyListeners();
    } on CloudException {
      // The email stands in for the name until there is a connection.
    }
  }

  // Keeping both sides the same -------------------------------------------------------------------------

  ({String userId, Map<String, Rows> rows})? get _agreed => switch (store.read(_base)) {
    {'userId': final String id, 'rows': final Map<dynamic, dynamic> rows} => (
      userId: id,
      rows: {for (final t in rows.entries) '${t.key}': {for (final r in (t.value as Map).entries) '${r.key}': (r.value as Map).cast<String, dynamic>()}},
    ),
    _ => null,
  };
  Future<void> _keep(String id, Map<String, Rows> rows) => store.write(_base, {'userId': id, 'rows': rows});

  void _onChange() {
    if (_showing || user == null) return;
    _timer ??= Timer(_delay, () => _enqueue(_save).then<void>((_) {}, onError: (_) {}));
  }

  void _onNetwork() {
    if (network.online && user != null) unawaited(sync());
  }

  /// The app is on screen again: look for changes from other devices, if it has been a while.
  void resumed() {
    if (user != null && (_loadedAt == null || DateTime.now().difference(_loadedAt!) > _stale)) unawaited(sync());
  }

  /// The app is being put away: don't wait.
  void leaving() {
    if (_timer != null) unawaited(_enqueue(_save).then<void>((_) {}, onError: (_) {}));
  }

  Future<bool> sync() async {
    try {
      await _enqueue(_exchange);
      return true;
    } on CloudException {
      return false;
    }
  }

  /// One at a time, and a failure never blocks the next. What didn't get through stays different
  /// from the last agreement, so the next exchange sends it.
  Future<void> _enqueue(Future<void> Function() job) {
    final run = _queue.then((_) => job());
    _queue = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  /// Reads the account, settles it with this device, shows the result and saves what is new.
  Future<void> _exchange() async {
    final id = user?.id;
    if (id == null) return;
    syncing = true;
    notifyListeners();
    try {
      final remote = Map.fromEntries(
        await Future.wait([
          for (final t in tables)
            cloud!.pull(t.name, t.id).then((rows) => MapEntry(t.name, <String, Row>{for (final r in rows) t.key(r): t.fromRemote?.call(r) ?? r})),
        ]),
      );
      if (user?.id != id) return;
      final last = _agreed;
      final base = last?.userId == id ? last!.rows : const <String, Rows>{};
      final mine = library.snapshot();
      final merged = {for (final t in tables) t.name: merge(base: base[t.name] ?? const {}, local: mine[t.name]!, remote: remote[t.name]!, join: t.join)};
      final rows = {for (final e in merged.entries) e.key: e.value.rows};
      _show(rows, mine);
      _loadedAt = DateTime.now();
      await _send({for (final e in merged.entries) e.key: (push: e.value.push, drop: e.value.drop)});
      await _keep(id, rows);
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  void _show(Map<String, Rows> rows, Map<String, Rows> mine) {
    _showing = true;
    try {
      if (tables.any((t) => t.name != 'user_settings' && !same(rows[t.name], mine[t.name]))) library.replace(rows);
      final theirs = rows['user_settings']?['mine']?['data'];
      if (theirs is Map && !same(theirs, settings.forAccount)) settings.set({for (final k in Settings.synced) if (theirs.containsKey(k)) k: theirs[k]});
    } finally {
      _showing = false;
    }
  }

  /// Saves only what changed on this device since the last agreement.
  Future<void> _save() async {
    _timer?.cancel();
    _timer = null;
    final id = user?.id;
    final last = _agreed;
    if (id == null || last?.userId != id) return;
    final rows = library.snapshot();
    await _send({for (final t in tables) t.name: changes(last!.rows[t.name] ?? const {}, rows[t.name]!)});
    if (user?.id == id) await _keep(id, rows);
  }

  Future<void> _send(Map<String, ({List<Row> push, List<Row> drop})> work) async {
    for (final t in tables) {
      if (work[t.name]!.push.isNotEmpty) await cloud!.push(t.name, work[t.name]!.push);
    }
    for (final t in tables.reversed) {
      if (work[t.name]!.drop.isNotEmpty) await cloud!.drop(t.name, t.id, work[t.name]!.drop);
    }
  }

  /// What was saved goes with its account. Downloaded recordings stay: they are files, not data.
  void _clearDevice() {
    _timer?.cancel();
    _timer = null;
    _showing = true;
    library.clearAll();
    _showing = false;
    unawaited(store.write(_base, null));
  }

  // What people do ------------------------------------------------------------------------------------------

  /// False when it didn't get through: then they are still signed in and nothing was removed.
  Future<bool> signOut() async {
    try {
      await _enqueue(_save);
      await cloud!.signOut();
    } on CloudException {
      return false;
    }
    user = null;
    _clearDevice();
    notifyListeners();
    return true;
  }

  Future<bool> delete() async {
    try {
      await cloud!.deleteAccount();
    } on CloudException {
      return false;
    }
    user = null;
    _clearDevice();
    notifyListeners();
    return true;
  }

  @override
  void dispose() {
    _sessions?.cancel();
    _timer?.cancel();
    library.removeListener(_onChange);
    settings.removeListener(_onChange);
    network.removeListener(_onNetwork);
    super.dispose();
  }
}
