import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qurani/app.dart';
import 'package:qurani/data/downloader.dart';

import 'harness.dart';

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

Future<Rig> phone(WidgetTester tester, {String lang = 'eng', Size size = const Size(390, 844), double text = 1, String theme = 'light', bool online = true, bool filled = true, bool signedIn = false, FakeViewPadding bars = const FakeViewPadding(top: 40, bottom: 24)}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size
    // The phone's own bars: the clock at the top, the line or buttons at the bottom.
    ..padding = bars
    ..viewPadding = bars;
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

/// Everything that can be read or touched keeps out of the places where the phone draws its own
/// bars, its camera and its buttons. What scrolls is taken to its end first.
Future<void> expectClearOfBars(WidgetTester tester, String where) async {
  void look(String when) {
    final view = tester.view, size = view.physicalSize / view.devicePixelRatio, p = view.viewPadding;
    final free = Rect.fromLTRB(p.left, p.top, size.width - p.right, size.height - p.bottom).inflate(0.5);
    for (final e in find.byWidgetPredicate((w) => w is RichText || w is EditableText || w is Image).evaluate()) {
      final box = e.renderObject;
      if (box is! RenderBox || !box.hasSize || box.size.isEmpty) continue;
      // A tap area may be larger than its sign; what counts is what one sees.
      final rect = box.localToGlobal(Offset.zero) & box.size;
      final seen = rect.intersect(Offset.zero & size);
      if (seen.width <= 1 || seen.height <= 1) continue;
      final list = Scrollable.maybeOf(e, axis: Axis.vertical)?.position;
      final canGoOn = list != null && list.pixels < list.maxScrollExtent - 1; // it can be scrolled up into view
      final outside = [
        if (seen.top < free.top) Rect.fromLTRB(seen.left, seen.top, seen.right, seen.bottom < free.top ? seen.bottom : free.top),
        if (seen.bottom > free.bottom && !canGoOn) Rect.fromLTRB(seen.left, seen.top > free.bottom ? seen.top : free.bottom, seen.right, seen.bottom),
        if (seen.left < free.left) Rect.fromLTRB(seen.left, seen.top, seen.right < free.left ? seen.right : free.left, seen.bottom),
        if (seen.right > free.right) Rect.fromLTRB(seen.left > free.right ? seen.left : free.right, seen.top, seen.right, seen.bottom),
      ];
      for (final part in outside) {
        // Hidden behind another layer, or cut off by what it scrolls in, it isn't there.
        final hit = tester.hitTestOnBinding(part.center);
        if (hit.path.any((h) => h.target == box)) fail('$where, $when: ${e.widget.toStringShort()} "${e.widget is RichText ? (e.widget as RichText).text.toPlainText() : ''}" at $rect lies under the bars of $size, $p');
      }
    }
  }

  look('as it opens');
  for (final s in find.byType(Scrollable).hitTestable().evaluate().toList()) {
    if (!s.mounted) continue;
    final position = (s as StatefulElement).state as ScrollableState;
    if (position.position.axis == Axis.vertical && position.position.maxScrollExtent > 0) position.position.jumpTo(position.position.maxScrollExtent);
  }
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 400));
  look('scrolled to its end');
}

Future<void> show(WidgetTester tester, Rig rig, String start) async {
  await tester.pumpWidget(RepaintBoundary(key: shot, child: QuraniApp(services: rig.services, start: start)));
  await rest(tester, 12);
}

