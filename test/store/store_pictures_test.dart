import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qurani/data/downloader.dart';
import 'package:qurani/ui/features/player_view.dart';

import '../support/harness.dart';
import '../support/phone.dart';

/// The app's own screens for the Google Play page, in both languages, with nothing wrong or half done
/// on them. The rest of the checks don't need them, so they are only made when asked for:
///
///     STORE_PICTURES=/some/folder flutter test test/store
///
/// The surahs, verses, names, numbers and lengths are real; the person's own lists and the sizes are examples.
final folder = Platform.environment['STORE_PICTURES'];

Future<void> keep(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    final image = await (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 3);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$folder/$name.png')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

/// Room for a recording of this length at 128 kbit/s, the rate of most recordings.
Uint8List recording(int seconds) => Uint8List(seconds * 16000)..setAll(0, [0x49, 0x44, 0x33]);

Future<void> tidy(WidgetTester tester, Rig rig) => tester.runAsync(() async {
  final s = rig.services, l = s.library;
  final done = [(102, 67, 326), (102, 36, 860), (102, 18, 1650), (123, 55, 640), (51, 12, 3420)];
  rig.stand.realCounts = true;
  await s.content.refresh(force: true);
  await s.downloads.add([for (final (r, surah, _) in done) rig.track(r, surah)]);
  for (final (r, surah, seconds) in done) {
    rig.downloader.finish(rig.track(r, surah).id, bytes: recording(seconds), total: seconds * 16000);
  }
  await settle(20);
  final open = rig.track(123, 2);
  await s.downloads.add([open]);
  rig.downloader.emit(DownloadRunning(open.id, progress: 0.64, total: 118000000));
  l
    ..toggleFavorite(rig.track(102, 18))
    ..saveVerse('2:255', '')
    ..startKhatma(30)
    ..moveKhatma(14)
    ..memorize(112, 1, 4)
    ..memorize(113, 1, 5)
    ..memorize(67, 1, 12);
  s.settings.set({'lastRead': {'surah': 18, 'verse': 10}});
  await settle(20);
});

void main() {
  setUpAll(Rig.setUp);

  for (final lang in ['ar', 'eng']) {
    Future<Rig> ready(WidgetTester tester, String start, {String theme = 'light'}) async {
      final rig = await phone(tester, lang: lang, theme: theme, filled: false, bars: const FakeViewPadding(top: 10, bottom: 0));
      await tidy(tester, rig);
      if (start == '/surah/18') rig.services.settings.set({'layout': 'pages', 'reading': 'none'});
      await show(tester, rig, start);
      return rig;
    }

    for (final (name, route, theme) in const [
      ('home', '/', 'light'),
      ('reciters', '/reciters', 'light'),
      ('downloads', '/downloads', 'light'),
      ('memorize', '/surah/112?tab=memorize', 'light'),
      ('plan', '/plan', 'light'),
      ('dark', '/surah/36', 'dark'),
      ('pages', '/surah/18', 'light'),
    ]) {
      testWidgets('$lang $name', (tester) async {
        await ready(tester, route, theme: theme);
        expect(tester.takeException(), null);
        await keep(tester, '$lang/$name');
      }, skip: folder == null);
    }

    testWidgets('$lang following and player', (tester) async {
      final rig = await phone(tester, lang: lang, filled: false, bars: const FakeViewPadding(top: 10, bottom: 0));
      await tidy(tester, rig);
      rig.services.settings.set({'layout': 'verses', 'reading': lang == 'ar' ? 'none' : 'tr:1947'});
      await show(tester, rig, '/surah/67');
      rig.output.length = const Duration(seconds: 326); // as long as Maher Al Meaqli's Al-Mulk really is
      final track = rig.track(102, 67);
      await tester.runAsync(() => rig.services.player.play(track, queue: [track]));
      await rest(tester);
      rig.output.at(4600);
      await rest(tester, 10);
      await keep(tester, '$lang/follow');
      await tester.tap(find.descendant(of: find.byType(MiniPlayer), matching: find.byType(Text)).first);
      await rest(tester, 8);
      rig.output.at(94000);
      await rest(tester);
      await keep(tester, '$lang/player');
      expect(tester.takeException(), null);
    }, skip: folder == null);
  }
}
