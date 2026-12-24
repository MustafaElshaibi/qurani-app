import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Whether there is a connection, and whether it is one that costs nothing.
class Network extends ChangeNotifier {
  Network({this.online = true, this.wifi = true});

  bool online;
  bool wifi;
  StreamSubscription<List<ConnectivityResult>>? _watch;

  Future<void> start() async {
    final connectivity = Connectivity();
    try {
      _set(await connectivity.checkConnectivity());
      _watch = connectivity.onConnectivityChanged.listen(_set, onError: (_) {});
    } on Exception {
      // The device can't say. Requests then show for themselves whether they get through.
    }
  }

  void _set(List<ConnectivityResult> now) {
    update(online: now.any((r) => r != ConnectivityResult.none), wifi: now.any((r) => r == ConnectivityResult.wifi || r == ConnectivityResult.ethernet));
  }

  void update({required bool online, required bool wifi}) {
    if (online == this.online && wifi == this.wifi) return;
    this.online = online;
    this.wifi = wifi;
    notifyListeners();
  }

  @override
  void dispose() {
    _watch?.cancel();
    super.dispose();
  }
}
