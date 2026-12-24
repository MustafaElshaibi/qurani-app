import 'package:flutter_test/flutter_test.dart' hide matches;
import 'package:qurani/domain/quran.dart';

// The same cases as the website's tests/quran.test.js: both must treat saved data alike.
Moshaf m(int id, String name, String server, String list, {int? riwayah}) => Moshaf.fromJson({'id': id, 'name': name, 'server': server, 'surah_list': list, 'rewaya_id': riwayah});
final first = m(1, 'Hafs', 'https://cdn.example/a/', '1,2,18'), second = m(9, 'Warsh', 'https://cdn.example/b', '1');
final reciter = Reciter(id: 5, name: 'Reciter', letter: 'R', moshafs: [first, second]);
Surah s(int id, int from, int to, [String name = 'x']) => Surah(id: id, name: name, arabic: name, startPage: from, endPage: to, makki: true);
Track t(String id) => Track({'id': id});

void main() {
  test('a track keeps the id older versions saved, and pads the file name', () {
    final x = Track.build(reciter: reciter, surah: s(18, 293, 304, 'Al-Kahf'));
    expect([x.id, x.url, x.name, x.surah, x.reciterId], ['5-18', 'https://cdn.example/a/018.mp3', 'Al-Kahf', 18, 5]);
  });
  test('a second recitation gets its own id and a slash is added', () {
    final x = Track.build(reciter: reciter, moshaf: second, surah: s(18, 293, 304));
    expect([x.id, x.url], ['5-18-m9', 'https://cdn.example/b/018.mp3']);
  });
  test('pages resolve to the surah that begins there, else the one running through', () {
    final all = [s(112, 604, 604), s(113, 604, 604), s(18, 293, 304), s(19, 305, 312)];
    expect(surahsOnPage(all, 604).length, 2);
    expect(mainSurahOnPage(all, 300)!.id, 18);
    expect(mainSurahOnPage(all, 305)!.id, 19);
  });
  test('verseAt follows the times, including gaps between verses', () {
    const times = [VerseTime(0, 0, 6000), VerseTime(1, 6185, 19000), VerseTime(2, 19145, 30000)];
    expect([verseAt(times, 100), verseAt(times, 6185), verseAt(times, 999999), verseAt(const [], 5)], [0, 1, 2, null]);
  });
  test('the queue ends, or starts again when it repeats', () {
    final q = [t('a'), t('b')];
    expect(nextInQueue(q, 'a', Repeat.none)!.id, 'b');
    expect(nextInQueue(q, 'b', Repeat.none), null);
    expect(nextInQueue(q, 'b', Repeat.playlist)!.id, 'a');
    expect(previousInQueue(q, 'a'), null);
  });
  test('offline the queue moves on to the next surah that is on the device', () {
    final q = [t('a'), t('b'), t('c'), t('d')];
    bool here(Track x) => x.id == 'a' || x.id == 'c';
    expect(nextPlayable(q, 'a', Repeat.none, here)!.id, 'c');
    expect(nextPlayable(q, 'c', Repeat.none, here), null);
    expect(nextPlayable(q, 'c', Repeat.playlist, here)!.id, 'a');
    expect(nextPlayable(q, 'a', Repeat.playlist, (x) => x.id == 'a'), null);
  });
  test('shuffle keeps the current track first and loses nothing', () {
    final q = [t('a'), t('b'), t('c')], out = shuffled(q, q[1]);
    expect(out.first.id, 'b');
    expect(out.map((x) => x.id).toList()..sort(), ['a', 'b', 'c']);
  });
  test('footnote markers never reach the reader', () => expect(plainTranslation('One<sup foot_note=1>1</sup> <i>two</i>'), 'One two'));
  test('search forgives spelling and hamza', () {
    expect(matches('alkahf', ['Al-Kahf']), true);
    expect(matches('الاخلاص', ['الإخلاص']), true);
    expect(matches('yasin', ['Al-Kahf']), false);
  });
  test('times read well', () => expect([formatTime(65), formatTime(3725), formatTime(double.nan)], ['1:05', '1:02:05', '0:00']));
  test('the plain recitation is preferred, but only if it has the surah', () {
    final r = Reciter(id: 1, name: 'x', letter: 'x', moshafs: [m(1, 'Hafs - Mojawwad', 'a', '1,2'), m(2, 'Hafs - Murattal', 'b', '1')]);
    expect([r.defaultMoshaf()!.id, r.defaultMoshaf(2)!.id, r.defaultMoshaf(9)], [2, 1, null]);
  });
  test('the recitation code is the folder on the audio server', () {
    expect(recitationCode('https://cdn.mp3quran.net/audio/maher-muaiqly/r3/'), 'maher-muaiqly/r3');
    expect(recitationCode('https://server12.mp3quran.net/maher/'), null);
    expect(recitationCode(null), null);
  });
  test('wordAt keeps a word lit until the next one begins', () {
    const w = [WordTime(1, 1, 100, 300), WordTime(1, 2, 400, 500), WordTime(2, 1, 900, 1000)];
    expect([wordAt(w, 50), wordAt(w, 350), wordAt(w, 400), wordAt(w, 5000), wordAt(const [], 5), wordAt(null, 5)], [null, w[0], w[1], w[2], null, null]);
  });
  test('cutting a verse into words never changes it, and marks alone are not words', () {
    const text = '۞ إِنَّ ٱلَّذِينَ عِندَ رَبِّكَ ۩';
    final words = splitWords(text);
    expect(words.map((w) => w.text).join(' '), text);
    expect(words.map((w) => w.word), [null, 1, 2, 3, 4, null]);
  });
  test('a verse can be named by its numbers', () {
    expect(verseReference('2:255'), (surah: 2, verse: 255));
    expect(verseReference(' ٢:٢٥٥ '), (surah: 2, verse: 255));
    expect(verseReference('18 10'), (surah: 18, verse: 10));
    expect([verseReference('115:1'), verseReference('18')], [null, null]);
  });
  test('verses repeat, then the passage repeats, then it stops', () {
    final seen = <String>[];
    LoopPlace? at = (index: 0, pass: 1, round: 1);
    while (at != null) {
      seen.add('${at.index}.${at.pass}.${at.round}');
      at = nextStep(at, count: 2, each: 2, rounds: 2);
    }
    expect(seen, ['0.1.1', '0.2.1', '1.1.1', '1.2.1', '0.1.2', '0.2.2', '1.1.2', '1.2.2']);
  });
  test('segments leave out the opening and verses without a length', () {
    const times = [VerseTime(0, 0, 900), VerseTime(1, 1000, 1900), VerseTime(2, 2000, 2000), VerseTime(3, 3000, 3900)];
    expect(segmentsOf(times, 1, 3).map((x) => x.verse), [1, 3]);
  });
  test('styles are read from the names the service sends, in both languages', () {
    String style(String name) => m(1, name, 'x', '1').style;
    expect(style("Rewayat Hafs A'n Assem - Almusshaf Al Mojawwad"), 'mujawwad');
    expect(style("Rewayat Hafs A'n Assem - Almusshaf Al Mo'lim"), 'teaching');
    expect(style("Rewayat Hafs A'n Assem - Murattal"), 'murattal');
    expect(style('حفص عن عاصم - المصحف المجود'), 'mujawwad');
    expect(style('حفص عن عاصم - المصحف المعلم'), 'teaching');
    expect(style('حفص عن عاصم - مرتل'), 'murattal');
  });
  test('filters must all fit the same recitation', () {
    final all = List.generate(114, (i) => i + 1).join(',');
    final list = [
      Reciter(id: 1, name: 'A', letter: 'A', moshafs: [m(1, 'X - Murattal', 'a', all, riwayah: 1), m(2, 'Y - Murattal', 'b', '1', riwayah: 2)]),
      Reciter(id: 2, name: 'B', letter: 'B', moshafs: [m(3, 'Y - Murattal', 'c', all, riwayah: 2)]),
    ];
    expect(const ReciterFilter(riwayah: 2, complete: true).apply(list).map((r) => r.id), [2]);
    expect(const ReciterFilter(withPhoto: true).apply(list, photos: {1}).map((r) => r.id), [1]);
    expect(const ReciterFilter(onDevice: true).apply(list, downloaded: {2}).map((r) => r.id), [2]);
    expect(const ReciterFilter().apply(list).length, 2);
  });
}
