import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'config.dart';
import 'data/api.dart';
import 'data/audio_output.dart';
import 'data/cloud.dart';
import 'data/downloader.dart';
import 'data/network.dart';
import 'data/store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  drawBehindTheBars();
  final services = await openServices();
  runApp(QuraniApp(services: services));
  services.start();
}

/// The app draws behind the phone's own bars, on every Android version alike, and leaves room for them.
///
/// Android keeps this with the window, not with the app. The app's code starts before there is a window (the
/// recitation service starts it), and goes on when the window is closed and opened again, so it asks each time it
/// comes to the front.
AppLifecycleListener drawBehindTheBars() {
  void ask() => unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  ask();
  return AppLifecycleListener(onResume: ask);
}

/// Puts the app together from what the phone offers. Nothing here waits for the internet.
Future<Services> openServices({AppConfig config = const AppConfig()}) async {
  _addLicences();
  final (folder, _) = await (getApplicationSupportDirectory(), initializeDateFormatting()).wait;
  final store = Store(folder);
  final network = Network();
  await network.start();
  // Each of these is an extra the app can do without: the lock screen, and the account.
  final MediaControls? controls = await _orNull(() => MediaControls.start('Qurani'));
  final Cloud? cloud = config.accountsEnabled ? await _orNull(() => SupabaseCloud.start(config)) : null;
  if (!store.has('content/logo.png')) {
    final logo = await rootBundle.load('assets/images/logo.png');
    unawaited(store.writeBytes('content/logo.png', logo.buffer.asUint8List()));
  }
  return Services(
    store: store,
    api: Api(config),
    downloader: BackgroundDownloader(),
    output: DeviceAudio(),
    network: network,
    cloud: cloud,
    controls: controls,
    deviceLanguage: PlatformDispatcher.instance.locale.languageCode,
  );
}

Future<T?> _orNull<T>(Future<T> Function() start) async {
  try {
    return await start().timeout(const Duration(seconds: 8));
  } on Object catch (e) {
    debugPrint('Starting without it: $e');
    return null;
  }
}

void _addLicences() => LicenseRegistry.addLicense(() async* {
  for (final (name, file) in const [('Alexandria (font)', 'OFL-Alexandria.txt'), ('Reem Kufi (font)', 'OFL-ReemKufi.txt'), ('Amiri Quran (font)', 'OFL-AmiriQuran.txt'), ('Phosphor Icons', 'LICENSE-Phosphor.txt')]) {
    yield LicenseEntryWithLineBreaks([name], await rootBundle.loadString('assets/fonts/$file'));
  }
});
