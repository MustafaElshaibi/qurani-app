import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/content.dart';
import '../../data/library.dart';
import '../../data/network.dart';
import '../../data/player.dart';
import '../../data/settings.dart';
import '../../domain/quran.dart';
import '../../domain/study.dart';
import '../core/icons.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'reading.dart';

/// Repeats a passage verse by verse, with the text hidden if wanted, and keeps what is known by heart.
class MemorizeView extends StatefulWidget {
  const MemorizeView({super.key, required this.surah, required this.track, required this.top, required this.bottom});
  final Surah surah;
  final Track? track;
  final List<Widget> top, bottom;
  @override
  State<MemorizeView> createState() => _MemorizeViewState();
}

class _MemorizeViewState extends State<MemorizeView> {
  static const _startWith = 5; // verses offered at first
  static const _times = [1, 2, 3, 5, 7, 10, 20];

  List<Verse>? _verses;
  bool _failed = false;
  Times? _timing;
  Track? _timingFor;
  bool _timingKnown = false;
  int _from = 1, _to = _startWith, _each = 3, _rounds = 1;
  Silence _silence = const SilenceFor(0);
  bool _hidden = false;
  final _peeked = <int>{};
  final _keys = <int, GlobalKey>{};
  int? _seen;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.select<Network, bool>((n) => n.online)) {
      if (_failed) _load();
      if (!_timingKnown) _loadTiming();
    }
  }

  @override
  void didUpdateWidget(MemorizeView old) {
    super.didUpdateWidget(old);
    if (old.track != widget.track) _loadTiming();
  }

  Future<void> _load() async {
    _failed = false;
    try {
      final verses = await context.read<Content>().verses(widget.surah.id);
      if (mounted) setState(() => _verses = verses);
    } on Exception {
      if (mounted) setState(() => _failed = true);
    }
    await _loadTiming();
  }

  Future<void> _loadTiming() async {
    final track = widget.track;
    if (track == null || !mounted) return;
    if (_timingFor != track) {
      _timing = null;
      _timingKnown = false;
      _timingFor = track;
    }
    try {
      final t = await context.read<Content>().times(track);
      if (mounted && track == widget.track) {
        setState(() {
          _timing = t;
          _timingKnown = true;
        });
      }
    } on Exception {
      // Asked again when the connection is back.
    }
  }

  void _pick(VoidCallback change) {
    context.read<Player>().stopRepeating();
    setState(() {
      change();
      if (_to < _from) _to = _from;
      _peeked.clear();
    });
  }

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      ...widget.top,
      SliverToBoxAdapter(child: ContentWidth(child: _body(context))),
      ...widget.bottom,
    ],
  );

  Widget _body(BuildContext context) {
    final t = context.t, i = context.inks;
    final verses = _verses;
    if (_failed) return LoadError(text: t(context.read<Network>().online ? 'textError' : 'textOffline'), onRetry: _load);
    if (verses == null) return const Padding(padding: EdgeInsets.only(top: 20), child: Skeleton(count: 4, height: 80));

    final last = verses.length;
    final from = _from.clamp(1, last), to = _to.clamp(from, last);
    final library = context.watch<Library>();
    final known = library.knownIn(widget.surah.id);
    final count = countVerses(known);
    final learned = covers(known, from, to);
    final track = widget.track;
    final loop = context.select<Player, LoopState?>((p) => p.loop?.track == track?.id ? p.loop : null);
    final segments = segmentsOf(_timing?.verses, from, to);
    final size = context.select<Settings, double>((s) => s.verseSize);
    if (loop?.verse != _seen) {
      _seen = loop?.verse;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final at = _keys[_seen]?.currentContext;
        if (at != null && at.mounted) Scrollable.ensureVisible(at, alignment: 0.4, duration: context.calm ? Duration.zero : const Duration(milliseconds: 400));
      });
    }

    Future<void> pickNumber(String label, int now, int first, int end, ValueChanged<int> use) async {
      final n = await pickOne<int>(context, title: label, selected: now, items: [for (var v = first; v <= end; v++) (value: v, title: t.number(v), note: null, group: null)]);
      if (n != null) _pick(() => use(n));
    }

    Future<void> pickTimes(String label, int now, ValueChanged<int> use) async {
      final n = await pickOne<int>(context, title: label, selected: now, items: [for (final v in _times) (value: v, title: t('times', {'n': v}), note: null, group: null)]);
      if (n != null) setState(() => use(n));
    }

    String silenceName(Silence s) => switch (s) { SilenceFor(seconds: 0) => t('noSilence'), SilenceFor(:final seconds) => t('seconds', {'n': seconds}), SilenceLikeVerse() => t('asLongAsVerse') };
    Widget pair(Widget a, Widget b) => Padding(padding: const EdgeInsets.only(bottom: 14), child: Row(children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: count / last, minHeight: 8, color: i.gold, backgroundColor: i.sunken, semanticsLabel: t('knownByHeart')),
              ),
            ),
            const SizedBox(width: 14),
            Text(t('knownOf', {'n': count, 'all': last}), style: context.type.bodySmall!.copyWith(color: i.muted)),
          ],
        ),
        const SizedBox(height: 18),
        pair(
          PickField(showLabel: true, label: t('fromVerse'), value: t.number(from), onTap: () => pickNumber(t('fromVerse'), from, 1, last, (n) => _from = n)),
          PickField(showLabel: true, label: t('toVerse'), value: t.number(to), onTap: () => pickNumber(t('toVerse'), to, from, last, (n) => _to = n)),
        ),
        pair(
          PickField(showLabel: true, label: t('eachVerse'), value: t('times', {'n': _each}), onTap: () => pickTimes(t('eachVerse'), _each, (n) => _each = n)),
          PickField(showLabel: true, label: t('wholePassage'), value: t('times', {'n': _rounds}), onTap: () => pickTimes(t('wholePassage'), _rounds, (n) => _rounds = n)),
        ),
        PickField(
          showLabel: true,
          label: t('silence'),
          value: silenceName(_silence),
          onTap: () async {
            final s = await pickOne<Silence>(
              context,
              title: t('silence'),
              selected: _silence,
              items: [for (final s in const [SilenceFor(0), SilenceFor(2), SilenceFor(5), SilenceLikeVerse()]) (value: s, title: silenceName(s), note: null, group: null)],
            );
            if (s != null) setState(() => _silence = s);
          },
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            loop != null
                ? PillButton(label: t('stopRepeating'), icon: Ph.stopFill, onPressed: context.read<Player>().stopRepeating)
                : PillButton(
                    label: t('startRepeating'),
                    icon: Ph.playFill,
                    onPressed: track == null || segments.isEmpty ? null : () => context.read<Player>().repeatVerses(track, segments, each: _each, rounds: _rounds, silence: _silence),
                  ),
            PillButton(label: t(_hidden ? 'showText' : 'hideText'), icon: _hidden ? Ph.eye : Ph.eyeSlash, look: Look.quiet, onPressed: () => setState(() => _hidden = !_hidden)),
            PillButton(
              label: t(learned ? 'knownAlready' : 'iKnowThese'),
              icon: learned ? Ph.checkCircleFill : Ph.checkCircle,
              look: Look.quiet,
              onPressed: () {
                learned ? library.forget(widget.surah.id, from, to) : library.memorize(widget.surah.id, from, to);
                toast(context, t(learned ? 'unmarked' : 'marked'));
              },
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Semantics(
            liveRegion: true,
            child: Text(
              loop != null
                  ? t('repeating', {'v': loop.verse, 'a': loop.pass, 'b': loop.each, 'c': loop.round, 'd': loop.rounds})
                  : _timing == null && _timingKnown
                  ? t(track?.riwayah != hafs ? 'notHafs' : 'noRepeatTiming')
                  : _hidden
                  ? t('peekHint')
                  : '',
              style: context.type.bodySmall!.copyWith(color: i.muted),
            ),
          ),
        ),
        const Divider(),
        for (final v in verses.getRange(from - 1, to))
          _Passage(
            key: _keys.putIfAbsent(v.number, GlobalKey.new),
            verse: v,
            size: size,
            now: loop?.verse == v.number,
            covered: _hidden && !_peeked.contains(v.number),
            onTap: !_hidden ? null : () => setState(() => _peeked.contains(v.number) ? _peeked.remove(v.number) : _peeked.add(v.number)),
          ),
      ],
    );
  }
}

class _Passage extends StatelessWidget {
  const _Passage({super.key, required this.verse, required this.size, required this.now, required this.covered, required this.onTap});
  final Verse verse;
  final double size;
  final bool now, covered;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final i = context.inks, t = context.t;
    Widget text = Text(verse.text, textDirection: TextDirection.rtl, locale: const Locale('ar'), style: quranStyle(context, size));
    if (covered) text = ExcludeSemantics(child: ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 9, sigmaY: 9), child: Opacity(opacity: 0.6, child: text)));
    if (onTap != null) {
      text = Semantics(
        button: true,
        label: t(covered ? 'peek' : 'cover', {'n': verse.number}),
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: text),
      );
    }
    return AnimatedContainer(
      duration: context.calm ? Duration.zero : const Duration(milliseconds: 400),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
      decoration: BoxDecoration(color: now ? i.mark : i.mark.withValues(alpha: 0), border: Border(bottom: BorderSide(color: i.line))),
      child: Row(
        textDirection: TextDirection.rtl,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: ClipRect(child: text)),
          const SizedBox(width: 8),
          Padding(padding: EdgeInsets.only(top: (size * 2.2 - 48).clamp(0, 60) / 2), child: VerseNumber(n: verse.number, active: now, onPlay: null)),
        ],
      ),
    );
  }
}
