import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

import '../../data/content.dart';
import '../../data/library.dart';
import '../../data/network.dart';
import '../../data/player.dart';
import '../../data/settings.dart';
import '../../domain/quran.dart';
import '../core/icons.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'tracks.dart';

TextStyle quranStyle(BuildContext context, double size, {Color? color}) => TextStyle(
  fontFamily: Fonts.quran,
  fontSize: size,
  height: 2.2,
  color: color ?? context.inks.ink,
  leadingDistribution: TextLeadingDistribution.even,
);

typedef Recited = ({int? verse, int? word});

/// The verse and word being recited, changed only when they change.
class RecitedNow extends ValueNotifier<Recited> {
  RecitedNow(this._player) : super((verse: null, word: null)) {
    _player.position.addListener(_look);
    _player.addListener(_look);
  }
  final Player _player;
  Track? _track;
  Times? _times;
  Set<int> _followable = const {};

  /// Words light up only in verses that both sources cut into the same number of words.
  void use(Track? track, Times? times, List<Verse>? verses) {
    _track = track;
    _times = times;
    final last = <int, int>{};
    for (final w in times?.words ?? const <WordTime>[]) {
      if (w.word > (last[w.verse] ?? 0)) last[w.verse] = w.word;
    }
    _followable = {for (final v in verses ?? const <Verse>[]) if (last[v.number] != null && last[v.number] == countWords(v.text)) v.number};
    _look();
  }

  void _look() {
    final times = _times;
    if (times == null || !_player.isCurrent(_track)) {
      value = (verse: null, word: null);
      return;
    }
    final ms = _player.position.value.inMilliseconds;
    final verse = verseAt(times.verses, ms);
    final word = wordAt(times.words, ms);
    value = (verse: verse, word: word != null && word.verse == verse && _followable.contains(verse) ? word.word : null);
  }

  @override
  void dispose() {
    _player.position.removeListener(_look);
    _player.removeListener(_look);
    super.dispose();
  }
}

/// The surah as text. While it is being recited, the current verse is marked and kept in view.
class ReadingView extends StatefulWidget {
  const ReadingView({super.key, required this.surah, required this.track, required this.top, required this.bottom, this.verse, this.page});
  final Surah surah;
  final Track? track;
  final int? verse, page;
  final List<Widget> top, bottom;
  @override
  State<ReadingView> createState() => _ReadingViewState();
}

class _ReadingViewState extends State<ReadingView> {
  final _scroll = ScrollController();
  final _list = ListController();
  late final _recited = RecitedNow(context.read<Player>());
  final _keys = <int, GlobalKey>{}; // the numbers that close the verses, for finding a verse on a page

  List<Verse>? _verses;
  Verse? _opening;
  Object? _error;
  Meanings? _meanings;
  bool _meaningsFailed = false;
  String? _meaningsFor;
  Times? _times;
  Track? _timesFor;
  bool _timesKnown = false;
  bool _following = true;
  int? _marked;
  int? _place; // the verse at the top of the screen
  Timer? _placeTimer;
  late String _layout;
  String? _looks;

  Content get _content => context.read<Content>();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _recited.addListener(_follow);
    _marked = widget.verse;
    unawaited(_load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final settings = context.watch<Settings>();
    final looks = '${settings.layout} ${settings.verseSize}';
    if (_looks != null && looks != _looks && (_place ?? 0) > 1) {
      // Another layout or size: stay at the same verse.
      final verse = _place!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _show(verse, jump: true));
    }
    _looks = looks;
    _layout = settings.layout;
    context.watch<Content>(); // which translations are on offer can change
    _loadMeanings(settings);
    // The connection is back: ask again for what didn't come.
    if (context.watch<Network>().online) {
      if (_error != null) unawaited(_load());
      if (_track != null && !_timesKnown) unawaited(_loadTimes());
    }
  }

  @override
  void didUpdateWidget(ReadingView old) {
    super.didUpdateWidget(old);
    if (old.track != widget.track) unawaited(_loadTimes());
  }

  @override
  void dispose() {
    _placeTimer?.cancel();
    _recited.dispose();
    _scroll.dispose();
    _list.dispose();
    super.dispose();
  }

  Track? get _track => widget.track;

  Future<void> _load() async {
    _error = null;
    final now = _content.versesNow(widget.surah.id);
    try {
      final verses = now ?? await _content.verses(widget.surah.id);
      if (!mounted) return;
      setState(() => _verses = verses);
      _loadMeanings(context.read<Settings>());
      unawaited(_loadTimes());
      _openAtPlace();
      if (widget.surah.id != fatihah && widget.surah.id != tawbah) {
        // The basmalah opens every surah but At-Tawbah, and in Al-Fatihah it is verse 1 itself.
        final first = (await _content.verses(fatihah)).first;
        if (mounted) setState(() => _opening = first);
      }
    } on Exception catch (e) {
      if (mounted && _verses == null) setState(() => _error = e);
    }
  }

  Future<void> _loadTimes() async {
    final track = _track;
    if (track == null || _verses == null) return;
    if (_timesFor != track) {
      _timesKnown = false;
      _times = null;
      _timesFor = track;
      _recited.use(track, null, _verses);
    }
    try {
      final times = await _content.times(track);
      if (!mounted || track != _track) return;
      setState(() {
        _times = times;
        _timesKnown = true;
      });
      _recited.use(track, times, _verses);
    } on Exception {
      // Without the times the recitation still plays; it is asked again when the connection is back.
    }
  }

  void _loadMeanings(Settings settings) {
    final reading = _content.offered(settings.reading, arabic: settings.isArabic);
    if (settings.layout != 'verses' || reading == Reading.none || _verses == null) {
      if (_meaningsFor != null) _meaningsFor = _meanings = null;
      return;
    }
    if (_meaningsFor == reading) return;
    _meaningsFor = reading;
    _meanings = null;
    _meaningsFailed = false;
    _content.meanings(widget.surah.id, reading).then(
      (m) {
        if (mounted && _meaningsFor == reading) setState(() => _meanings = m);
      },
      onError: (Object _) {
        if (mounted && _meaningsFor == reading) setState(() => _meaningsFailed = true);
      },
    );
  }

  // Finding verses ------------------------------------------------------------------------------------------

  List<({int? page, int? juz, List<Verse> verses})>? _pagesCache;
  List<({int? page, int? juz, List<Verse> verses})> get _pages => _pagesCache ??= groupByPage(_verses!);

  int _indexOf(int verse) => _layout == 'pages' ? _pages.indexWhere((p) => p.verses.any((v) => v.number == verse)) : verse - 1;

  /// Goes to the verse that was asked for, or back to the last one read, once.
  void _openAtPlace() {
    final last = context.read<Settings>().lastRead;
    final page = widget.page;
    final asked = widget.verse ?? (page == null ? null : _verses!.where((v) => (v.page ?? 0) >= page).firstOrNull?.number);
    final verse = asked ?? (last?.surah == widget.surah.id ? last!.verse : null);
    if (verse == null || verse <= 1 || verse > _verses!.length) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _show(verse, jump: true));
  }

  void _show(int verse, {bool jump = false}) {
    if (!mounted || !_list.isAttached || !_scroll.hasClients || _verses == null) return;
    final index = _indexOf(verse);
    if (index < 0 || index >= _list.numberOfItems) return;
    final still = jump || context.calm;
    if (_layout == 'verses') {
      _moving = true;
      if (still) {
        _list.jumpToItem(index: index, scrollController: _scroll, alignment: 0.3);
        WidgetsBinding.instance.addPostFrameCallback((_) => _moving = false);
      } else {
        _list.animateToItem(index: index, scrollController: _scroll, alignment: 0.3, duration: (_) => const Duration(milliseconds: 450), curve: (_) => Curves.easeInOut);
        Timer(const Duration(milliseconds: 600), () => _moving = false);
      }
      return;
    }
    // A page of the mushaf can be taller than the screen, so the verse is found inside it.
    void find() {
      final at = _keys[verse]?.currentContext;
      if (at == null || !at.mounted) return;
      _moving = true;
      Scrollable.ensureVisible(at, alignment: 0.45, duration: still ? Duration.zero : const Duration(milliseconds: 450), curve: Curves.easeInOut).whenComplete(() => _moving = false);
    }

    if (_keys[verse]?.currentContext != null) return find();
    _moving = true;
    _list.jumpToItem(index: index, scrollController: _scroll, alignment: 0.1);
    WidgetsBinding.instance.addPostFrameCallback((_) => find());
  }

  bool _moving = false;

  void _follow() {
    final verse = _recited.value.verse;
    if (verse != null && verse > 0 && _following && verse != _followed) {
      _followed = verse;
      WidgetsBinding.instance.addPostFrameCallback((_) => _show(verse));
    }
  }

  int? _followed;

  void _onScroll() {
    _placeTimer?.cancel();
    _placeTimer = Timer(const Duration(milliseconds: 800), _savePlace);
  }

  /// Remembers the verse at the top of the screen.
  void _savePlace() {
    if (!mounted || !_list.isAttached || _verses == null) return;
    final range = _list.unobstructedVisibleRange ?? _list.visibleRange;
    if (range == null) return;
    int? verse;
    if (_layout == 'verses') {
      verse = range.$1 + 1;
    } else {
      for (final v in _pages[range.$1.clamp(0, _pages.length - 1)].verses) {
        final box = _keys[v.number]?.currentContext?.findRenderObject();
        if (box is RenderBox && box.attached && box.localToGlobal(Offset.zero).dy > 160) {
          verse = v.number;
          break;
        }
      }
    }
    if (verse == null || verse == _place) return;
    _place = verse;
    final settings = context.read<Settings>();
    if (settings.lastRead != (surah: widget.surah.id, verse: verse)) settings.set({'lastRead': {'surah': widget.surah.id, 'verse': verse}});
  }

  // Playing -------------------------------------------------------------------------------------------------------

  void _playFrom(int verse) {
    final track = _track, times = _times;
    if (track == null || times == null) return;
    final player = context.read<Player>();
    // A hair past the start, so that rounding never lands on the end of the verse before.
    final at = Duration(milliseconds: (times.verses.where((x) => x.verse == verse).firstOrNull?.start ?? 0) + 30);
    setState(() => _following = true);
    if (player.isCurrent(track) && player.status != PlayerStatus.error) {
      player.seek(at);
      if (!player.isActive) player.toggle();
    } else {
      player.play(track, queue: queueAround(_content, context.words.lang, track), startAt: at);
    }
  }

  void _openVerse(Verse v) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => VerseSheet(verse: v, surah: widget.surah, meaning: _meanings?.texts[v.number], onPlay: _times == null ? null : () => _playFrom(v.number)),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks;
    final size = context.select<Settings, double>((s) => s.verseSize);
    final verses = _verses;
    final current = _track != null && context.select<Player, bool>((p) => p.isCurrent(_track) && p.isActive);
    final body = <Widget>[];
    if (verses == null) {
      body.add(
        SliverToBoxAdapter(
          child: ContentWidth(
            child: _error != null
                ? LoadError(text: t(context.read<Network>().online ? 'textError' : 'textOffline'), onRetry: () => setState(() => unawaited(_load())))
                : const Padding(padding: EdgeInsets.only(top: 20), child: Skeleton(height: 90)),
          ),
        ),
      );
    } else {
      final track = _track;
      final hint = track == null
          ? null
          : track.riwayah != hafs
          ? t('notHafs')
          : _times != null
          ? t('followHint')
          : _timesKnown
          ? t('noTiming')
          : null;
      final about = _meanings;
      body.addAll([
        SliverToBoxAdapter(
          child: ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ReadingToolbar(),
                if (hint != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(hint, style: context.type.bodySmall!.copyWith(color: i.muted))),
                if (_layout == 'verses') const _ChoiceHidden(),
                if (_meaningsFailed)
                  Row(
                    children: [
                      Expanded(child: Text(t('meaningError'), style: context.type.bodySmall!.copyWith(color: i.danger))),
                      TextButton(
                        onPressed: () => setState(() {
                          _meaningsFor = null;
                          _loadMeanings(context.read<Settings>());
                        }),
                        child: Text(t('retry')),
                      ),
                    ],
                  ),
                if (_opening != null)
                  SizedBox(
                    width: double.infinity,
                    child: ValueListenableBuilder(
                      valueListenable: _recited,
                      builder: (context, now, _) => Text(
                        _opening!.text,
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.rtl,
                        locale: const Locale('ar'),
                        style: quranStyle(context, size, color: now.verse == 0 ? i.accent : null),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        SuperSliverList(
          key: ValueKey('$_layout-$size'),
          listController: _list,
          delegate: _layout == 'pages'
              ? SliverChildBuilderDelegate(
                  childCount: _pages.length,
                  (_, n) => ContentWidth(
                    child: _MushafPage(
                      page: _pages[n],
                      size: size,
                      recited: _recited,
                      marked: _marked,
                      keyFor: (v) => _keys.putIfAbsent(v, GlobalKey.new),
                      onPlay: _times == null ? null : _playFrom,
                      onOpen: _openVerse,
                    ),
                  ),
                )
              : SliverChildBuilderDelegate(
                  childCount: verses.length,
                  (_, n) => ContentWidth(
                    padding: EdgeInsets.zero,
                    child: _VerseTile(
                      verse: verses[n],
                      surah: widget.surah,
                      size: size,
                      newPage: n > 0 && verses[n].page != verses[n - 1].page,
                      recited: _recited,
                      marked: _marked == n + 1,
                      meaning: about?.texts[n + 1],
                      about: about,
                      onPlay: _times == null ? null : _playFrom,
                    ),
                  ),
                ),
        ),
        SliverToBoxAdapter(
          child: ContentWidth(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: Text(
              [t('textSource'), if (about != null) t('meaningSource', {'name': t.arabic ? about.nameAr : about.nameEn, 'source': about.source})].join(' '),
              style: context.type.bodySmall!.copyWith(color: i.muted),
            ),
          ),
        ),
      ]);
    }
    return Stack(
      children: [
        NotificationListener<UserScrollNotification>(
          onNotification: (n) {
            // Someone scrolls while it is being recited: let them look around.
            if (n.direction != ScrollDirection.idle && !_moving && current && _following && _times != null) setState(() => _following = false);
            return false;
          },
          child: CustomScrollView(controller: _scroll, slivers: [...widget.top, ...body, ...widget.bottom]),
        ),
        if (current && !_following)
          Positioned(
            bottom: 14,
            left: 0,
            right: 0,
            child: Center(
              child: PillButton(
                label: t('follow'),
                icon: Ph.bookOpen,
                onPressed: () {
                  setState(() => _following = true);
                  final verse = _recited.value.verse;
                  if (verse != null && verse > 0) _show(verse);
                },
              ),
            ),
          ),
      ],
    );
  }
}

/// One verse. Only while a word of it is being recited is it cut into words; the text itself is never changed.
List<InlineSpan> verseSpans(String text, int? word, Color lit, {GestureRecognizer? tap, Color? back}) {
  final style = back == null ? null : TextStyle(backgroundColor: back);
  if (word == null) return [TextSpan(text: text, recognizer: tap, style: style)];
  final parts = splitWords(text);
  return [
    for (final (n, w) in parts.indexed) ...[
      if (n > 0) TextSpan(text: ' ', recognizer: tap, style: style),
      TextSpan(text: w.text, recognizer: tap, style: w.word == word ? TextStyle(color: lit, backgroundColor: back) : style),
    ],
  ];
}

class VerseNumber extends StatelessWidget {
  const VerseNumber({super.key, required this.n, required this.active, required this.onPlay, this.size = 44, this.tapSize = 48});
  final int n;
  final bool active;
  final ValueChanged<int>? onPlay;
  final double size, tapSize;
  @override
  Widget build(BuildContext context) {
    final star = Medallion(n, active: active, size: size);
    if (onPlay == null) return SizedBox(width: tapSize, height: tapSize, child: Center(child: star));
    return Semantics(
      button: true,
      label: context.t('playFromVerse', {'n': n}),
      excludeSemantics: true,
      onTap: () => onPlay!(n),
      child: InkResponse(
        radius: size * 0.6,
        onTap: () => onPlay!(n),
        child: SizedBox(width: tapSize, height: tapSize, child: Center(child: star)),
      ),
    );
  }
}

class _VerseTile extends StatelessWidget {
  const _VerseTile({
    required this.verse,
    required this.surah,
    required this.size,
    required this.newPage,
    required this.recited,
    required this.marked,
    required this.meaning,
    required this.about,
    required this.onPlay,
  });
  final Verse verse;
  final Surah surah;
  final double size;
  final bool newPage, marked;
  final ValueNotifier<Recited> recited;
  final String? meaning;
  final Meanings? about;
  final ValueChanged<int>? onPlay;

  @override
  Widget build(BuildContext context) {
    final i = context.inks, t = context.t;
    final saved = context.select<Library, bool>((l) => l.noteOn(verse.key) != null);
    final name = t('atVerse', {'name': surah.name, 'n': verse.number});
    return Column(
      children: [
        if (newPage)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
            child: Row(
              children: [
                const Expanded(child: Divider()),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(t.join([t('page', {'n': verse.page}), t('juz', {'n': verse.juz})]), style: context.type.bodySmall!.copyWith(color: i.muted)),
                ),
                const Expanded(child: Divider()),
              ],
            ),
          ),
        ValueListenableBuilder(
          valueListenable: recited,
          builder: (context, now, below) {
            final active = now.verse == verse.number;
            return AnimatedContainer(
              duration: context.calm ? Duration.zero : const Duration(milliseconds: 350),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              decoration: BoxDecoration(
                color: active ? i.mark : i.mark.withValues(alpha: marked ? 0.45 : 0),
                border: Border(bottom: BorderSide(color: i.line)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    textDirection: TextDirection.rtl,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text.rich(
                          TextSpan(children: verseSpans(verse.text, active ? now.word : null, i.word)),
                          textDirection: TextDirection.rtl,
                          locale: const Locale('ar'),
                          style: quranStyle(context, size),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(padding: EdgeInsets.only(top: (size * 2.2 - 48).clamp(0, 60) / 2), child: VerseNumber(n: verse.number, active: active, onPlay: onPlay)),
                    ],
                  ),
                  below!,
                ],
              ),
            );
          },
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (meaning != null && meaning!.isNotEmpty)
                        Text(
                          meaning!,
                          textDirection: about!.rtl ? TextDirection.rtl : TextDirection.ltr,
                          locale: Locale(about!.language),
                          style: context.type.bodyLarge!.copyWith(color: i.muted, height: 1.6),
                        ),
                      if (verse.sajdah) Padding(padding: const EdgeInsets.only(top: 6), child: Text(t('sajdah'), style: context.type.bodySmall!.copyWith(color: i.teal, fontWeight: FontWeight.w500))),
                    ],
                  ),
                ),
              ),
              RoundButton(
                icon: saved ? Ph.bookmarkSimpleFill : Ph.bookmarkSimple,
                size: 19,
                label: t(saved ? 'verseSaved' : 'saveThisVerse', {'name': name}),
                color: saved ? i.gold : i.muted,
                onPressed: () => editVerseNote(context, verse.key, name),
              ),
              RoundButton(icon: Ph.copy, size: 19, label: t('copyVerse', {'n': verse.number}), color: i.muted, onPressed: () => copyVerse(context, verse, surah, meaning)),
            ],
          ),
        ),
      ],
    );
  }
}

/// The verses run on as they do in print, cut where the pages of the Madinah mushaf are cut.
class _MushafPage extends StatefulWidget {
  const _MushafPage({required this.page, required this.size, required this.recited, required this.marked, required this.keyFor, required this.onPlay, required this.onOpen});
  final ({int? page, int? juz, List<Verse> verses}) page;
  final double size;
  final ValueNotifier<Recited> recited;
  final int? marked;
  final GlobalKey Function(int) keyFor;
  final ValueChanged<int>? onPlay;
  final ValueChanged<Verse> onOpen;
  @override
  State<_MushafPage> createState() => _MushafPageState();
}

class _MushafPageState extends State<_MushafPage> {
  late final _taps = {for (final v in widget.page.verses) v.number: TapGestureRecognizer()..onTap = () => widget.onOpen(v)};

  @override
  void initState() {
    super.initState();
    widget.recited.addListener(_onRecited);
    _shown = _mine;
  }

  // Only the page being recited needs to change.
  Recited _shown = (verse: null, word: null);
  Recited get _mine => _taps.containsKey(widget.recited.value.verse) ? widget.recited.value : (verse: null, word: null);
  void _onRecited() {
    if (_mine != _shown) setState(() => _shown = _mine);
  }

  @override
  void dispose() {
    widget.recited.removeListener(_onRecited);
    for (final t in _taps.values) {
      t.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i = context.inks, t = context.t, p = widget.page;
    final scale = MediaQuery.textScalerOf(context).scale(widget.size) / widget.size;
    final star = widget.size * 1.05 * scale;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: i.line))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(
            TextSpan(
              children: [
                for (final v in p.verses) ...[
                  ...verseSpans(
                    v.text,
                    _shown.verse == v.number ? _shown.word : null,
                    i.word,
                    tap: _taps[v.number],
                    back: _shown.verse == v.number ? i.mark : (widget.marked == v.number ? i.mark.withValues(alpha: 0.45) : null),
                  ),
                  const TextSpan(text: '\u00a0'),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: MediaQuery.withNoTextScaling(
                      child: VerseNumber(key: widget.keyFor(v.number), n: v.number, active: _shown.verse == v.number, onPlay: widget.onPlay, size: star, tapSize: star * 1.06),
                    ),
                  ),
                  const TextSpan(text: ' '),
                ],
              ],
            ),
            textAlign: TextAlign.justify,
            textDirection: TextDirection.rtl,
            locale: const Locale('ar'),
            style: quranStyle(context, widget.size),
          ),
          if (p.page != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(t.join([t('page', {'n': p.page}), t('juz', {'n': p.juz})]), textAlign: TextAlign.center, style: context.type.bodySmall!.copyWith(color: i.muted)),
            ),
        ],
      ),
    );
  }
}

class ReadingToolbar extends StatelessWidget {
  const ReadingToolbar({super.key});
  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks, s = context.watch<Settings>();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(color: i.sunken, borderRadius: BorderRadius.circular(28)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final (id, label, icon) in [('verses', t('layoutVerses'), Ph.listBullets), ('pages', t('layoutPages'), Ph.bookOpen)])
                          Flexible(
                            child: Semantics(
                              button: true,
                              selected: s.layout == id,
                              child: InkWell(
                                key: ValueKey('layout-$id'),
                                borderRadius: BorderRadius.circular(24),
                                onTap: () => s.set({'layout': id}),
                                child: AnimatedContainer(
                                  duration: context.calm ? Duration.zero : const Duration(milliseconds: 250),
                                  constraints: const BoxConstraints(minHeight: 40),
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                  decoration: BoxDecoration(color: s.layout == id ? i.surface : Colors.transparent, borderRadius: BorderRadius.circular(24)),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(icon, size: 18, color: s.layout == id ? i.accent : i.muted),
                                      const SizedBox(width: 6),
                                      Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.type.labelLarge!.copyWith(fontWeight: FontWeight.w500, color: s.layout == id ? i.accent : i.muted))),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              RoundButton(icon: Ph.minus, size: 18, label: t('smaller'), onPressed: s.verseSize <= Settings.minSize ? null : () => s.set({'verseSize': s.verseSize - Settings.sizeStep})),
              RoundButton(icon: Ph.plus, size: 18, label: t('larger'), onPressed: s.verseSize >= Settings.maxSize ? null : () => s.set({'verseSize': s.verseSize + Settings.sizeStep})),
            ],
          ),
          if (s.layout == 'verses') const Padding(padding: EdgeInsets.only(top: 10), child: MeaningPicker()),
        ],
      ),
    );
  }
}

/// Says that the chosen translation was hidden since, until another is chosen.
class _ChoiceHidden extends StatelessWidget {
  const _ChoiceHidden();

  @override
  Widget build(BuildContext context) {
    final t = context.t, settings = context.watch<Settings>(), content = context.watch<Content>();
    if (settings.chosenReading == null || !content.isHidden(settings.reading)) return const SizedBox.shrink();
    return Row(
      children: [
        Expanded(child: Text(t('choiceHidden'), style: context.type.bodySmall)),
        TextButton(onPressed: () => settings.set({'reading': content.offered(settings.reading, arabic: settings.isArabic)}), child: Text(t('gotIt'))),
      ],
    );
  }
}

/// Chooses what stands under each verse. The two usual answers are there before the full list arrives.
class MeaningPicker extends StatelessWidget {
  const MeaningPicker({super.key, this.showLabel = false});
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.t, content = context.watch<Content>(), settings = context.watch<Settings>();
    final first = t.arabic ? const ['ar', 'en'] : const ['en', 'ar'];
    int rank(String language) => first.contains(language) ? first.indexOf(language) : 9;
    String of(String ar, String en) => t.arabic ? ar : en;
    final items = <({String reading, String title, String language, String group})>[
      (reading: Reading.muyassar, title: of('التفسير الميسر', 'Al-Tafsir al-Muyassar'), language: 'ar', group: of('العربية', 'Arabic')),
      if (!content.isHidden(Reading.saheeh)) (reading: Reading.saheeh, title: of('صحيح إنترناشيونال', 'Saheeh International'), language: 'en', group: 'English'),
      for (final x in content.translations)
        if (x.reading != Reading.saheeh) (reading: x.reading, title: of(x.nameAr, x.nameEn), language: x.language, group: of(x.languageAr, x.languageEn)),
    ]..sort((a, b) => rank(a.language) != rank(b.language) ? rank(a.language) - rank(b.language) : a.group.compareTo(b.group));
    final reading = content.offered(settings.reading, arabic: settings.isArabic);
    final now = items.where((x) => x.reading == reading).firstOrNull;
    return PickField(
      label: t('underVerse'),
      showLabel: showLabel,
      value: reading == Reading.none ? t('arabicOnly') : now?.title ?? t('loading'),
      onTap: () async {
        final chosen = await pickOne<String>(
          context,
          title: t('underVerse'),
          selected: reading,
          items: [(value: Reading.none, title: t('arabicOnly'), note: null, group: null), for (final x in items) (value: x.reading, title: x.title, note: null, group: x.group)],
        );
        if (chosen != null) settings.set({'reading': chosen});
      },
    );
  }
}

void copyVerse(BuildContext context, Verse v, Surah surah, String? meaning) {
  Clipboard.setData(ClipboardData(text: [v.text, if (meaning != null && meaning.isNotEmpty) meaning, '(${surah.name} ${v.key})'].join('\n')));
  toast(context, context.words('copied'));
}

/// Keeps a verse, with a note if there is something to say about it.
Future<void> editVerseNote(BuildContext context, String verse, String name) => showDialog<void>(
  context: context,
  builder: (_) => _NoteDialog(verse: verse, name: name),
);

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.verse, required this.name});
  final String verse, name;
  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final Note? _saved = context.read<Library>().noteOn(widget.verse);
  late final _text = TextEditingController(text: _saved?.note);
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, library = context.read<Library>();
    return AlertDialog(
      title: Text(widget.name, style: context.type.titleLarge),
      content: TextField(
        controller: _text,
        minLines: 3,
        maxLines: 6,
        maxLength: 2000,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: t('notePlaceholder'), counterText: ''),
      ),
      actions: [
        if (_saved != null)
          TextButton(
            onPressed: () {
              library.removeVerse(widget.verse);
              Navigator.pop(context);
            },
            child: Text(t('removeVerse'), style: TextStyle(color: context.inks.danger)),
          ),
        PillButton(label: t('cancel'), look: Look.quiet, onPressed: () => Navigator.pop(context)),
        PillButton(
          label: t(_saved == null ? 'saveVerse' : 'save'),
          onPressed: () {
            library.saveVerse(widget.verse, _text.text);
            Navigator.pop(context);
          },
        ),
      ],
      actionsOverflowButtonSpacing: 8,
    );
  }
}

/// What can be done with a verse touched on a page of the mushaf.
class VerseSheet extends StatefulWidget {
  const VerseSheet({super.key, required this.verse, required this.surah, required this.meaning, required this.onPlay});
  final Verse verse;
  final Surah surah;
  final String? meaning;
  final VoidCallback? onPlay;
  @override
  State<VerseSheet> createState() => _VerseSheetState();
}

class _VerseSheetState extends State<VerseSheet> {
  Meanings? _meanings;

  @override
  void initState() {
    super.initState();
    final settings = context.read<Settings>();
    final content = context.read<Content>();
    final chosen = content.offered(settings.reading, arabic: settings.isArabic);
    final reading = chosen == Reading.none ? (settings.isArabic ? Reading.muyassar : Reading.saheeh) : chosen;
    if (content.isHidden(reading)) return;
    content.meanings(widget.surah.id, reading).then((m) {
      if (mounted) setState(() => _meanings = m);
    }, onError: (Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks, v = widget.verse;
    final name = t('atVerse', {'name': widget.surah.name, 'n': v.number});
    final m = _meanings;
    final meaning = m?.texts[v.number];
    final saved = context.select<Library, bool>((l) => l.noteOn(v.key) != null);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(name, style: context.type.titleLarge),
          Text(v.text, textDirection: TextDirection.rtl, locale: const Locale('ar'), style: quranStyle(context, 26)),
          if (meaning != null) ...[
            const SizedBox(height: 6),
            Text(meaning, textDirection: m!.rtl ? TextDirection.rtl : TextDirection.ltr, style: context.type.bodyLarge!.copyWith(color: i.muted, height: 1.6)),
            const SizedBox(height: 4),
            Text(t('meaningSource', {'name': t.arabic ? m.nameAr : m.nameEn, 'source': m.source}), style: context.type.bodySmall!.copyWith(color: i.muted)),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (widget.onPlay != null)
                PillButton(
                  label: t('playFromVerse', {'n': v.number}),
                  icon: Ph.playFill,
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onPlay!();
                  },
                ),
              PillButton(label: t(saved ? 'editNoteShort' : 'saveVerse'), icon: saved ? Ph.bookmarkSimpleFill : Ph.bookmarkSimple, look: Look.quiet, onPressed: () => editVerseNote(context, v.key, name)),
              PillButton(label: t('copyVerse', {'n': v.number}), icon: Ph.copy, look: Look.quiet, onPressed: () => copyVerse(context, v, widget.surah, meaning)),
            ],
          ),
        ],
      ),
    );
  }
}
