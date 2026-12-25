import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qurani/main.dart';
import 'package:qurani/ui/core/icons.dart';
import 'package:qurani/ui/features/player_view.dart';
import 'package:qurani/ui/features/reading.dart';
import 'package:qurani/ui/features/settings_page.dart';
import 'package:qurani/ui/features/tracks.dart';

import '../support/harness.dart';
import '../support/phone.dart';

/// Phones differ in what they keep for themselves of the screen.
const phones = {
  'tall bar and camera, swipes': (Size(390, 844), FakeViewPadding(top: 59, bottom: 24)),
  'low bar, buttons': (Size(360, 640), FakeViewPadding(top: 24, bottom: 48)),
  'on its side, camera left, buttons right': (Size(800, 360), FakeViewPadding(left: 44, top: 24, right: 48)),
  'on its side, swipes': (Size(844, 390), FakeViewPadding(left: 44, top: 24, right: 44, bottom: 24)),
};

/// How to get to everything that opens over a page.
final over = <String, (String, Future<void> Function(WidgetTester, Rig))>{
  'player': ('/downloads', openThePlayer),
  'speed and sleep': ('/downloads', (tester, rig) async {
    await openThePlayer(tester, rig);
    await press(tester, find.byType(SpeedAndSleepButton));
  }),
  'menu of the player': ('/downloads', (tester, rig) async {
    await openThePlayer(tester, rig);
    await press(tester, find.descendant(of: find.byType(FullPlayer), matching: find.byType(TrackMenuButton)));
  }),
  'menu of a surah': ('/library', (tester, rig) => press(tester, find.byType(TrackMenuButton).first)),
  'list of reciters': ('/surah/112', (tester, rig) => press(tester, find.byIcon(Ph.caretDown).first)),
  'list of translations': ('/settings', (tester, rig) => press(tester, find.descendant(of: find.byType(MeaningPicker), matching: find.byIcon(Ph.caretDown)))),
  'question': ('/downloads', (tester, rig) async {
    for (var i = 0; i < 10 && find.byIcon(Ph.trash).evaluate().isEmpty; i++) {
      await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -100));
      await rest(tester, 1);
    }
    await press(tester, find.byIcon(Ph.trash).first);
  }),
  'new library': ('/library', (tester, rig) => press(tester, find.byIcon(Ph.plus).first)),
  'licences': ('/settings', (tester, rig) async {
    await press(tester, find.text(rig.lang == 'ar' ? 'رخص البرمجيات والخطوط' : 'Software and font licences'));
    await rest(tester, 10);
  }),
};

Future<void> press(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(what);
  await rest(tester);
}

Future<void> openThePlayer(WidgetTester tester, Rig rig) async {
  await tester.runAsync(() => rig.services.player.play(rig.track(102, 112), queue: [rig.track(102, 112), rig.track(102, 113)]));
  await rest(tester);
  await press(tester, find.byKey(const ValueKey('mini-player')));
  expect(find.byType(FullPlayer), findsOneWidget);
}

void main() {
  setUpAll(Rig.setUp);

  for (final (n, MapEntry(key: kind, value: (size, bars))) in phones.entries.indexed) {
    for (final lang in ['ar', 'eng']) {
      final theme = (n + (lang == 'ar' ? 0 : 1)).isEven ? 'light' : 'dark';
      testWidgets('pages keep clear of the bars: $kind, $lang, $theme', (tester) async {
        for (final route in const ['/', '/surahs', '/surah/18', '/surah/112?tab=memorize', '/reciter/51', '/live', '/plan', '/settings', '/account', '/search', '/downloads', '/library', '/reciters']) {
          final rig = await phone(tester, lang: lang, size: size, theme: theme, bars: bars, online: route != '/downloads');
          await show(tester, rig, route);
          await expectClearOfBars(tester, route);
          await tester.pumpWidget(const SizedBox());
        }
      });
      for (final MapEntry(key: what, value: (route, open)) in over.entries) {
        testWidgets('$what keeps clear of the bars: $kind, $lang, $theme', (tester) async {
          final rig = await phone(tester, lang: lang, size: size, theme: theme, bars: bars);
          await show(tester, rig, route);
          await open(tester, rig);
          expect(tester.takeException(), null);
          await picture(tester, 'bars/$lang-$n-$what');
          await expectClearOfBars(tester, what);
        });
      }
    }
  }

  testWidgets("the phone's signs stay readable: dark on light pages, light on dark ones", (tester) async {
    SystemUiOverlayStyle? style;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    Future<void> look() async {
      await tester.pump();
      style = SystemChrome.latestStyle;
    }

    for (final (theme, signs) in const [('light', Brightness.dark), ('dark', Brightness.light)]) {
      final rig = await phone(tester, theme: theme);
      await show(tester, rig, '/surah/112');
      await look();
      expect([style!.statusBarIconBrightness, style!.systemNavigationBarIconBrightness], [Brightness.light, signs], reason: 'a surah has a dark top');
      await openThePlayer(tester, rig);
      await look();
      expect([style!.statusBarIconBrightness, style!.systemNavigationBarIconBrightness], [signs, signs], reason: 'the player over it');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the app asks to draw behind the bars each time it comes to the front', (tester) async {
    final asked = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setEnabledSystemUIMode') asked.add(call.arguments);
      return null;
    });
    final listener = drawBehindTheBars();
    addTearDown(listener.dispose);
    asked.clear(); // Asked before there is a window, this one is lost on a phone.
    for (final state in const [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    expect(asked, ['SystemUiMode.edgeToEdge']);
  });

  test('the version in Settings is the one in pubspec.yaml', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('version: $appVersion+'));
  });
}
