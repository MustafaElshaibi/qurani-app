import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qurani/data/downloads.dart';
import 'package:qurani/data/player.dart';
import 'package:qurani/ui/core/icons.dart';
import 'package:qurani/ui/features/player_view.dart';
import 'package:qurani/ui/features/tracks.dart';

import '../support/harness.dart';
import '../support/phone.dart';

Future<void> tap(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(what);
  await rest(tester);
}

void main() {
  setUpAll(Rig.setUp);

  testWidgets('no connection: open Downloads, play, go on to the next, all from the device', (tester) async {
    final rig = await phone(tester, online: false);
    await show(tester, rig, '/');
    expect(find.textContaining('No connection'), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('tab/downloads')));
    await tap(tester, find.text('Al-Ikhlas'));
    final player = rig.services.player;
    expect([player.status, player.fromDevice, rig.output.opened.single], [PlayerStatus.playing, true, 'file:102-112.mp3']);
    expect(find.byType(MiniPlayer), findsOneWidget);
    await picture(tester, 'flows/offline-downloads');
    rig.output.end();
    await rest(tester);
    expect(rig.output.opened.last, 'file:102-113.mp3');
    await tap(tester, find.descendant(of: find.byType(MiniPlayer), matching: find.text('Al-Falaq')));
    expect(find.byType(FullPlayer), findsOneWidget);
    rig.output.at(15000);
    await rest(tester);
    await picture(tester, 'flows/full-player');
    expect(tester.takeException(), null);
  });

  testWidgets('no connection: a downloaded surah can be read, another says what is missing', (tester) async {
    final rig = await phone(tester, online: false);
    await show(tester, rig, '/surah/112');
    expect(find.textContaining('Say,', findRichText: true), findsWidgets);
    expect(tester.takeException(), null);
    final other = await phone(tester, online: false);
    await show(tester, other, '/surah/3');
    await picture(tester, 'flows/offline-unread');
    expect(find.textContaining('connection'), findsWidgets);
  });

  testWidgets('no connection and nothing stored yet: the app says so and comes to life when it is back', (tester) async {
    late Rig rig;
    await tester.runAsync(() async {
      rig = Rig(online: false);
      rig.services.start();
      await settle(10);
    });
    await show(tester, rig, '/surahs');
    expect(tester.takeException(), null);
    expect(find.text('Al-Fatihah'), findsNothing);
    await picture(tester, 'flows/first-start-offline');
    await tester.runAsync(() async {
      rig.network.update(online: true, wifi: false);
      await settle(30);
    });
    await rest(tester);
    expect(find.text('Al-Fatihah'), findsOneWidget);
  });

  testWidgets('a download waits for Wi-Fi and one tap lets it go on', (tester) async {
    final rig = await phone(tester, filled: false);
    await tester.runAsync(() async => rig.network.update(online: true, wifi: false));
    await show(tester, rig, '/surah/112');
    await tap(tester, find.byType(DownloadButton).first);
    expect(rig.services.downloads.all.single.status, DownloadStatus.waiting);
    await tap(tester, find.byKey(const ValueKey('tab/downloads')));
    await picture(tester, 'flows/held-for-wifi');
    await tap(tester, find.text('Use mobile data'));
    expect([rig.downloader.wifiOnly, rig.services.settings.wifiOnly], [false, false]);
    await tester.runAsync(() async {
      rig.downloader.finish('102-112');
      await settle(20);
    });
    await rest(tester);
    expect(rig.services.downloads.ready.single.id, '102-112');
    expect(tester.takeException(), null);
  });

  testWidgets('removing a download asks first', (tester) async {
    final rig = await phone(tester);
    await show(tester, rig, '/downloads');
    await tap(tester, find.byIcon(Ph.trash).first);
    expect(rig.services.downloads.ready.length, 3);
    await picture(tester, 'flows/remove');
    await tap(tester, find.text('Cancel'));
    expect(rig.services.downloads.ready.length, 3);
    await tap(tester, find.byIcon(Ph.trash).first);
    await tap(tester, find.descendant(of: find.byType(AlertDialog), matching: find.textContaining('Remove')).last);
    expect(rig.services.downloads.ready.length, 1);
  });

  testWidgets('sign in: wrong password, then right, then out', (tester) async {
    final rig = await phone(tester);
    await show(tester, rig, '/account');
    await tap(tester, find.widgetWithText(FilledButton, 'Sign in').evaluate().isEmpty ? find.text('Sign in').last : find.widgetWithText(FilledButton, 'Sign in'));
    expect(find.textContaining('email'), findsWidgets);
    await tester.enterText(find.byKey(const ValueKey('email')), 'reader@example.com');
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('password')), matching: find.byType(TextField)), 'wrong');
    await tap(tester, find.text('Sign in').last);
    expect(rig.services.account.user, null);
    await picture(tester, 'flows/wrong-password');
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('password')), matching: find.byType(TextField)), 'Correct-Horse1');
    await tap(tester, find.text('Sign in').last);
    expect(rig.services.account.user!.name, 'Reader');
    await picture(tester, 'flows/account');
    await tap(tester, find.text('Sign out'));
    await rest(tester, 15);
    expect(rig.services.account.user, null);
    expect(tester.takeException(), null);
  });

  testWidgets('the privacy policy is in Settings and beside sign-up', (tester) async {
    final rig = await phone(tester);
    await show(tester, rig, '/account');
    await tap(tester, find.textContaining('Create account'));
    expect(find.text('Privacy policy'), findsOneWidget);
    await show(tester, rig, '/settings');
    await tester.scrollUntilVisible(find.text('Privacy policy'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Privacy policy'), findsOneWidget);
  });

  testWidgets('there is no Google sign-in', (tester) async {
    final rig = await phone(tester);
    await show(tester, rig, '/account');
    expect(find.textContaining('Google'), findsNothing);
  });

  testWidgets('search finds a verse by number, a surah, a reciter and words of a verse', (tester) async {
    final rig = await phone(tester);
    await show(tester, rig, '/search');
    Future<void> type(String s) async {
      await tester.enterText(find.byType(TextField), s);
      await tester.pump(const Duration(milliseconds: 400));
      await rest(tester);
    }

    await type('2:255');
    expect(find.textContaining('verse 255'), findsWidgets);
    await type('kahf');
    expect(find.text('Al-Kahf'), findsWidgets);
    await type('الحصري');
    expect(find.textContaining('Hussary'), findsOneWidget);
    await type('Kursi');
    expect(find.textContaining('Kursi'), findsWidgets);
    await picture(tester, 'flows/search');
    expect(tester.takeException(), null);
  });

  testWidgets('a translation hidden on the website leaves the app, and says so to who chose it', (tester) async {
    final rig = await phone(tester);
    rig.services.settings.set({'layout': 'verses', 'reading': 'tr:136'});
    await show(tester, rig, '/surah/112');
    expect(find.text('Muhammad Hamidullah'), findsOneWidget);
    expect(find.textContaining('no longer offered'), findsNothing);

    rig.stand.hidden.add(136);
    await tester.runAsync(rig.services.content.refresh);
    await rest(tester);
    expect(find.textContaining('no longer offered'), findsOneWidget);
    expect(find.text('Muhammad Hamidullah'), findsNothing);
    expect(find.text('Saheeh International'), findsOneWidget);
    await picture(tester, 'hidden translation');
    await tester.tap(find.text('Saheeh International'));
    await rest(tester);
    expect(find.text('Muhammad Hamidullah'), findsNothing);
    await tester.tap(find.text('Saheeh International').last);
    await rest(tester);
    expect(find.textContaining('no longer offered'), findsNothing);

    // The usual English one hidden as well: the Arabic stands alone.
    rig.stand.hidden.add(1947);
    await tester.runAsync(rig.services.content.refresh);
    await rest(tester);
    await tester.tap(find.text('OK'));
    await rest(tester);
    expect(find.text('Arabic only'), findsOneWidget);
    expect(rig.stand.asked.where((x) => x.contains('translations=136')).length, 1);
  });

  testWidgets('one tap changes the language and the direction', (tester) async {
    final rig = await phone(tester);
    await tester.runAsync(() async => rig.services.start());
    await show(tester, rig, '/');
    expect(rig.downloader.words!.running, 'Downloading recitations');
    await tap(tester, find.byKey(const ValueKey('language')));
    expect(rig.downloader.words!.running, isNot('Downloading recitations'));
    expect(find.text('الرئيسية'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('الرئيسية'))), TextDirection.rtl);
  });

  testWidgets('the full player fits a small phone with large text', (tester) async {
    for (final size in const [Size(320, 568), Size(740, 360)]) {
      final rig = await phone(tester, lang: 'ar', size: size, text: 1.6);
      await show(tester, rig, '/downloads');
      await tester.runAsync(() => rig.services.player.play(rig.track(102, 112), queue: [rig.track(102, 112)]));
      await rest(tester);
      await tap(tester, find.descendant(of: find.byType(MiniPlayer), matching: find.byType(Text)).first);
      expect(find.byType(FullPlayer), findsOneWidget);
      expect(tester.takeException(), null);
      await picture(tester, 'flows/full-small-${size.width.round()}');
      await tester.pumpWidget(const SizedBox());
    }
  });
}
