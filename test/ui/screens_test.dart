import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Size;

import '../support/harness.dart';
import '../support/phone.dart';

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
          await expectClearOfBars(tester, e.key);
        });
      }
    }
  }
}
