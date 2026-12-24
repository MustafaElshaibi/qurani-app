import 'package:flutter_test/flutter_test.dart';
import 'package:qurani/data/player.dart';
import 'package:qurani/domain/quran.dart';

import '../support/harness.dart';

void main() {
  late Rig rig;
  late Player player;
  Future<void> ready({List<(int, int)> kept = const []}) async {
    rig = Rig();
    player = rig.services.player;
    await rig.services.content.refresh();
    await rig.services.downloads.start();
    rig.downloader.auto = true;
    await rig.services.downloads.add([for (final (r, s) in kept) rig.track(r, s)]);
    await settle(30);
  }

  void offline() => rig.network.update(online: false, wifi: false);
  List<Track> short(int reciter) => [for (var s = 110; s <= 114; s++) rig.track(reciter, s)];

  test('offline: a downloaded surah plays, seeks, and the next downloaded one follows', () async {
    await ready(kept: [(102, 110), (102, 113)]);
    offline();
    final q = short(102);
    await player.play(q[0], queue: q);
    await settle();
    expect([player.status, player.fromDevice, rig.output.opened.last], [PlayerStatus.playing, true, 'file:102-110.mp3']);
    player.seek(const Duration(seconds: 20));
    expect(rig.output.seeks.last, 20000);
    rig.output.end();
    await settle();
    expect([player.current!.id, player.status, rig.output.opened.last], ['102-113', PlayerStatus.playing, 'file:102-113.mp3']);
    expect(player.hasNext, false);
    rig.output.end();
    await settle();
    expect(player.status, PlayerStatus.paused);
    expect(rig.output.opened.where((o) => o.startsWith('http')), isEmpty);
  });

  test('offline: a surah that is not here says so, and goes on when the connection is back', () async {
    await ready();
    offline();
    final q = short(102);
    await player.play(q[0], queue: q);
    expect([player.status, player.problem], [PlayerStatus.error, PlayerProblem.offline]);
    rig.network.update(online: true, wifi: true);
    await settle();
    expect(player.status, PlayerStatus.playing);
  });

  test('a file that was deleted: from the internet when there is one, a clear reason when not', () async {
    await ready(kept: [(102, 110)]);
    final t = rig.track(102, 110);
    rig.fileOf(t).deleteSync();
    await player.play(t, queue: [t]);
    await settle();
    expect(rig.output.opened.last, t.url);
    player.close();
    offline();
    await player.play(t, queue: [t]);
    expect(player.problem, PlayerProblem.missing);
  });

  test('the second server is used when the first fails', () async {
    await ready();
    rig.output.refused.add('/audio/');
    final t = rig.track(102, 110);
    await player.play(t, queue: [t]);
    await settle();
    expect(rig.output.opened.last, 'http://stand.in/spare/maher/110.mp3');
    expect(player.status, PlayerStatus.playing);
  });

  test('a connection lost in the middle: tried again from the same place, then said', () async {
    await ready();
    final t = rig.track(102, 110);
    await player.play(t, queue: [t]);
    await settle();
    rig.output.at(12000);
    await settle();
    rig.output.fail();
    await settle();
    expect(player.status, PlayerStatus.playing);
    expect(rig.output.position, const Duration(seconds: 12));
    offline();
    rig.output.fail();
    await settle(20);
    expect([player.status, player.problem], [PlayerStatus.error, PlayerProblem.offline]);
  });

  test('the place in a surah is kept for next time', () async {
    await ready();
    final t = rig.track(102, 110);
    await player.play(t, queue: [t]);
    await settle();
    rig.output.at(17000);
    await settle();
    player.savePlace();
    await settle();
    await rig.services.store.settled();
    final later = rig.restarted();
    await later.services.player.play(t, queue: [t]);
    expect(later.output.position, const Duration(seconds: 17));
  });

  test('verses repeat as often as asked, then it stops', () async {
    await ready();
    final t = rig.track(102, 112), times = await rig.services.content.times(t);
    final part = segmentsOf(times!.verses, 1, 2);
    await player.repeatVerses(t, part, each: 2, rounds: 1, silence: const SilenceFor(0));
    final said = <String>[];
    for (var i = 0; i < 4; i++) {
      said.add('${player.loop!.verse}.${player.loop!.pass}');
      final v = part.firstWhere((v) => v.verse == player.loop!.verse);
      rig.output.at(v.start + 10);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      rig.output.at(v.end);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(said, ['1.1', '1.2', '2.1', '2.2']);
    expect([player.loop, rig.output.playing], [null, false]);
  });

  test('sleep at the end of the surah stops there', () async {
    await ready();
    final q = short(102);
    await player.play(q[0], queue: q);
    await settle();
    player.setSleep(null, atEnd: true);
    rig.output.end();
    await settle();
    expect([player.current!.id, player.status, player.sleepAtEnd], ['102-110', PlayerStatus.paused, false]);
  });

  test('a tap on another surah while one is still opening wins', () async {
    await ready();
    final q = short(102);
    final a = player.play(q[0], queue: q), b = player.play(q[1]);
    await Future.wait([a, b]);
    await settle();
    expect(player.current!.id, q[1].id);
    expect(rig.output.opened.last, q[1].url);
  });
}
