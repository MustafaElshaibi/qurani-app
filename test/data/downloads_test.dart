import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qurani/data/downloader.dart';
import 'package:qurani/data/downloads.dart';

import '../support/harness.dart';

Future<Rig> open({Rig? from, bool online = true, bool wifi = true}) async {
  final rig = from == null ? Rig(online: online, wifi: wifi) : from.restarted(online: online, wifi: wifi);
  if (online) await rig.services.content.refresh();
  await rig.services.downloads.start();
  return rig;
}

void main() {
  test('a downloaded surah is whole, survives a restart with no connection, and brings its text', () async {
    final rig = await open(), d = rig.services.downloads, t = rig.track(102, 112);
    await d.add([t]);
    expect(d.of(t)!.status, DownloadStatus.waiting);
    expect(d.fileFor(t), null);
    rig.downloader.finish(t.id);
    await settle(20);
    expect(d.isReady(t), true);
    expect(d.of(t)!.size, rig.stand.tone.length);
    await rig.services.store.settled();

    final later = await open(from: rig, online: false);
    expect(later.services.downloads.fileFor(t)!.lengthSync(), rig.stand.tone.length);
    expect((await later.services.content.verses(112)).length, 4);
    expect((await later.services.content.verses(1)).length, 7);
    expect((await later.services.content.meanings(112, 'tr:1947')).texts[1], contains('Allah'));
    expect((await later.services.content.times(t))!.verses.length, 5);
    expect(later.services.content.reciters('ar').length, 12);
  });

  test('half a file never counts as downloaded', () async {
    final rig = await open(), d = rig.services.downloads, t = rig.track(102, 112);
    rig.stand.gone.add('/v4/recitations'); // no second server either
    await d.add([t]);
    rig.downloader.finish(t.id, bytes: rig.stand.tone.sublist(0, 1000));
    await settle(200);
    expect(d.of(t)!.status, DownloadStatus.failed);
    expect(rig.fileOf(t).existsSync(), false);
    expect(d.fileFor(t), null);
  });

  test("a Wi-Fi sign-in page isn't taken for a recitation", () async {
    final rig = await open(), d = rig.services.downloads, t = rig.track(102, 112);
    rig.stand.captive.add('/audio/');
    await d.add([t]);
    rig.downloader.finish(t.id);
    await settle(30);
    expect(rig.downloader.jobs[t.id]!.url, 'http://stand.in/spare/maher/112.mp3');
    expect(d.of(t)!.status, DownloadStatus.waiting);
    rig.downloader.finish(t.id);
    await settle(20);
    expect(d.isReady(t), true);
  });

  test('a recording missing on the first server comes from the second', () async {
    final rig = await open(), d = rig.services.downloads, t = rig.track(102, 112);
    rig.stand.gone.add('/audio/maher/112');
    await d.add([t]);
    rig.downloader.finish(t.id);
    await settle(30);
    rig.downloader.finish(t.id);
    await settle(20);
    expect(d.isReady(t), true);
  });

  test('a full phone and a lost connection are told apart', () async {
    final rig = await open(), d = rig.services.downloads, a = rig.track(102, 112), b = rig.track(102, 113);
    await d.add([a, b]);
    rig.downloader.emit(DownloadFailed(a.id, DownloadProblem.storage));
    rig.downloader.emit(DownloadFailed(b.id, DownloadProblem.connection));
    await settle();
    expect(d.of(a)!.problem, DownloadProblem.storage);
    expect(d.of(b)!.problem, DownloadProblem.connection);
  });

  test('a file deleted behind the app is noticed, and can be fetched again', () async {
    final rig = await open(), d = rig.services.downloads, t = rig.track(102, 112);
    await d.add([t]);
    rig.downloader.finish(t.id);
    await settle(20);
    rig.fileOf(t).deleteSync();
    expect(d.fileFor(t), null);
    expect(d.of(t)!.status, DownloadStatus.missing);
    await rig.services.store.settled();
    final later = await open(from: rig);
    expect(later.services.downloads.of(t)!.status, DownloadStatus.missing);
    await later.services.downloads.resume(t);
    later.downloader.finish(t.id);
    await settle(20);
    expect(later.services.downloads.isReady(t), true);
  });

  test('what was under way when the app was closed goes on when it opens', () async {
    final rig = await open(), d = rig.services.downloads, a = rig.track(102, 112), b = rig.track(102, 113);
    await d.add([a, b]);
    await rig.services.store.settled();
    final later = rig.restarted();
    later.downloader.alive = {a.id}; // the phone still has this one in hand
    await later.services.downloads.start();
    expect(later.downloader.jobs.keys, [b.id]);
    expect(later.services.downloads.isReady(a), false);
  });

  test('a recording that arrived just as the app was closed is not fetched twice', () async {
    final rig = await open(), d = rig.services.downloads, t = rig.track(102, 112);
    await d.add([t]);
    await rig.services.store.settled();
    rig.fileOf(t).writeAsBytesSync(rig.stand.tone);
    final later = rig.restarted();
    await later.services.downloads.start();
    expect([later.services.downloads.isReady(t), later.downloader.jobs.isEmpty], [true, true]);
  });

  test('a whole reciter at once ends with every surah in the list', () async {
    final rig = await open(), d = rig.services.downloads;
    rig.downloader.auto = true;
    await d.add([for (var s = 1; s <= 114; s++) rig.track(102, s)]);
    for (var i = 0; i < 40 && d.ready.length < 114; i++) {
      await settle(25);
    }
    expect(d.ready.length, 114);
    await rig.services.store.settled();
    expect(rig.restarted(online: false).services.downloads.ready.length, 114);
  });

  test('pausing keeps the place, or starts afresh where the server can not go on', () async {
    final rig = await open(), d = rig.services.downloads, t = rig.track(102, 112);
    await d.add([t]);
    rig.downloader.emit(DownloadRunning(t.id, progress: 0.4, total: 1000));
    await settle();
    await d.pause(t);
    await settle();
    expect([d.of(t)!.status, d.of(t)!.progress], [DownloadStatus.paused, 0.4]);
    await d.resume(t);
    await settle();
    expect([d.of(t)!.status, d.of(t)!.progress], [DownloadStatus.running, 0.4]);

    rig.downloader.canPause = false;
    await d.pause(t);
    await settle();
    expect([d.of(t)!.status, d.of(t)!.progress], [DownloadStatus.paused, 0]);
    rig.downloader.jobs.clear();
    await d.resume(t);
    expect(rig.downloader.jobs.keys, [t.id]);
  });

  test('downloads wait for Wi-Fi unless mobile data is allowed', () async {
    final rig = await open(wifi: false), d = rig.services.downloads;
    await d.add([rig.track(102, 112)]);
    expect([rig.downloader.wifiOnly, d.heldForWifi], [true, true]);
    rig.services.settings.set({'wifiOnly': false});
    expect([rig.downloader.wifiOnly, d.heldForWifi], [false, false]);
  });

  test('removing takes the files too, and only those asked for', () async {
    final rig = await open(), d = rig.services.downloads, a = rig.track(102, 112), b = rig.track(5, 112);
    rig.downloader.auto = true;
    await d.add([a, b]);
    await settle(20);
    expect(d.ready.length, 2);
    await d.remove([a]);
    expect([rig.fileOf(a).existsSync(), rig.fileOf(b).existsSync(), d.ready.single.id], [false, true, b.id]);
    expect(d.bytes, rig.stand.tone.length);
  });

  test('a new reciter on the server shows without a new app', () async {
    final rig = await open();
    rig.stand.extraReciters = 2;
    await rig.services.content.refresh(force: true);
    expect(rig.services.content.reciters('eng').length, 14);
    expect(rig.track(900, 1).url, 'http://stand.in/audio/new0/001.mp3');
  });

  test('all the text comes to the device, and a break in between is made good later', () async {
    final rig = await open(), c = rig.services.content;
    expect(await c.keepAllText(onStep: () => rig.network.update(online: c.textsKept < 40, wifi: true)), false);
    expect(c.textsKept, lessThan(60));
    rig.network.update(online: true, wifi: true);
    expect(await c.keepAllText(), true);
    expect(c.textsKept, 114);
    final offline = rig.restarted(online: false);
    var verses = 0;
    for (var s = 1; s <= 114; s++) {
      verses += (await offline.services.content.verses(s)).length;
    }
    expect(verses, 6236);
  });

  test('a list cut short on the disk is not trusted', () async {
    final rig = await open();
    await rig.services.content.verses(112);
    File('${rig.folder.path}/content/text/112.json').writeAsStringSync('[{"surah":112,"ayah":1,"text":"x"},{"surah":112,"ayah":3,"text":"y"}]');
    final later = await open(from: rig);
    expect((await later.services.content.verses(112)).length, 4);
  });
}
