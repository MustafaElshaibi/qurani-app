import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qurani/app.dart';
import 'package:qurani/data/downloader.dart';

import '../support/harness.dart';

/// Set PICTURES to a folder to keep a picture of every screen.
final pictures = Platform.environment['PICTURES'];
final shot = GlobalKey();

Future<void> picture(WidgetTester tester, String name) async {
  if (pictures == null) return;
  await tester.runAsync(() async {
    final image = await (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$pictures/$name.png')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

/// Files and answers are real work, so the test's own clock has to stand aside for them.
Future<void> rest(WidgetTester tester, [int turns = 5]) async {
  for (var i = 0; i < turns; i++) {
    await tester.runAsync(() => settle(4));
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<Rig> phone(WidgetTester tester, {String lang = 'eng', Size size = const Size(390, 844), double text = 1, String theme = 'light', bool online = true, bool filled = true, bool signedIn = false}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final cloud = FakeCloud();
  late final Rig rig;
  await tester.runAsync(() async {
    rig = Rig(lang: lang, cloud: cloud);
    final s = rig.services;
    s.settings.set({'theme': theme});
    await s.content.refresh();
    await s.downloads.start();
    s.account.start();
    if (filled) {
      final l = s.library;
      rig.downloader.auto = true;
      await s.downloads.add([rig.track(102, 112), rig.track(102, 113), rig.track(51, 67)]);
      await settle(20);
      rig.downloader.auto = false;
      final open = [rig.track(5, 18), rig.track(5, 36), rig.track(5, 55)];
      await s.downloads.add(open);
      rig.downloader.emit(DownloadRunning(open[0].id, progress: 0.42, total: 40000000));
      rig.downloader.emit(DownloadFailed(open[1].id, DownloadProblem.storage));
      l
        ..toggleFavorite(rig.track(102, 18))
        ..toggleFavorite(rig.track(51, 67))
        ..createPlaylist('Evening', rig.track(102, 67))
        ..saveVerse('2:255', 'Before sleep')
        ..startKhatma(30)
        ..memorize(112, 1, 4);
      s.settings.set({'lastRead': {'surah': 18, 'verse': 10}});
      await settle(20);
    }
    if (signedIn) await cloud.signIn('reader@example.com', 'Correct-Horse1');
    await settle(10);
    if (!online) rig.network.update(online: false, wifi: false);
  });
  return rig;
}

Future<void> show(WidgetTester tester, Rig rig, String start) async {
  await tester.pumpWidget(RepaintBoundary(key: shot, child: QuraniApp(services: rig.services, start: start)));
  await rest(tester, 12);
}

const routes = {
  'home': '/',
  'surahs': '/surahs',
  'reciters': '/reciters',
  'library': '/library',
  'downloads': '/downloads',
  'surah': '/surah/18',
  'short-surah': '/surah/112',
  'memorize': '/surah/112?tab=memorize',
  'reciter': '/reciter/51',
  'live': '/live',
  'plan': '/plan',
  'settings': '/settings',
  'account': '/account',
  'search': '/search',
};

void main() {
  setUpAll(Rig.setUp);

  for (final lang in ['ar', 'eng']) {
    for (final (kind, size, text, theme) in const [('phone', Size(390, 844), 1.0, 'light'), ('dark', Size(390, 844), 1.0, 'dark'), ('small-large-text', Size(320, 568), 1.6, 'light'), ('tablet', Size(900, 1200), 1.0, 'light'), ('sideways', Size(740, 360), 1.0, 'dark')]) {
      for (final e in routes.entries) {
        testWidgets('${e.key} fits: $lang, $kind', (tester) async {
          final rig = await phone(tester, lang: lang, size: size, text: text, theme: theme);
          await show(tester, rig, e.value);
          expect(tester.takeException(), null);
          await picture(tester, '$lang-$kind/${e.key}');
        });
      }
    }
  }
}
