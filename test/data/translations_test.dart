import 'package:flutter_test/flutter_test.dart';
import 'package:qurani/domain/quran.dart';

import '../support/harness.dart';

void main() {
  test('a hidden translation gives way to the usual one of the language, and that to the Arabic alone', () {
    String offered(String chosen, bool arabic, Set<String> hidden) => Reading.offered(chosen, arabic: arabic, hidden: hidden);
    expect(offered('tr:136', false, {'tr:9'}), 'tr:136');
    expect(offered('tr:136', false, {'tr:136'}), Reading.saheeh);
    expect(offered('tr:136', false, {'tr:136', Reading.saheeh}), Reading.none);
    expect(offered('tr:136', true, {'tr:136'}), Reading.none);
    expect(offered(Reading.muyassar, true, {'tr:136'}), Reading.muyassar);
  });

  test('a choice made on the website is followed, kept with no connection, and can be taken back', () async {
    final rig = Rig(), content = rig.services.content;
    await content.refresh();
    expect(content.translations.map((x) => x.reading), ['tr:1947', 'tr:136']);

    rig.stand.hidden.add(136);
    await content.refresh(); // the lists were asked for a moment ago, this one is asked again
    expect(content.translations.map((x) => x.reading), ['tr:1947']);
    expect(content.isHidden('tr:136'), true);
    await rig.services.store.settled();

    final again = rig.restarted(online: false);
    expect(again.services.content.isHidden('tr:136'), true);
    await again.services.content.refresh();
    expect(again.services.content.isHidden('tr:136'), true);

    rig.stand.hidden.clear();
    await content.refresh();
    expect(content.translations.length, 2);
    await rig.services.store.settled();
    expect(rig.restarted(online: false).services.content.isHidden('tr:136'), false);
  });

  test('when the website has no such list, or fails, every translation stays', () async {
    for (final broken in [true, false]) {
      final rig = Rig();
      (broken ? rig.stand.broken : rig.stand.gone).add('translation_settings');
      expect(await rig.services.content.refresh(), true);
      expect(rig.services.content.translations.length, 2);
    }
  });
}
