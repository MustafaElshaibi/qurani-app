import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/content.dart';
import '../../data/downloads.dart';
import '../../data/network.dart';
import '../../data/player.dart';
import '../../domain/quran.dart';
import '../core/icons.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'home.dart' show MushafEdge;
import 'memorize.dart';
import 'reading.dart';
import 'recitation.dart';
import 'surahs.dart' show pagesOf;
import 'tracks.dart';

enum SurahTab { text, memorize, reciters }

class SurahPage extends StatefulWidget {
  const SurahPage({super.key, required this.id, this.verse, this.page, this.tab = SurahTab.text});
  final int id;

  /// Opens at this verse, or at the first verse on this page of the mushaf.
  final int? verse, page;
  final SurahTab tab;
  @override
  State<SurahPage> createState() => _SurahPageState();
}

class _SurahPageState extends State<SurahPage> {
  late var _tab = widget.tab;

  @override
  Widget build(BuildContext context) {
    final t = context.t, content = context.watch<Content>();
    final surah = content.surah(t.lang, widget.id);
    if (surah == null) {
      return Scaffold(
        appBar: AppBar(leading: const BackArrow()),
        body: widget.id < 1 || widget.id > totalSurahs
            ? Message(title: t('noSuchSurah'), text: '')
            : content.state == LoadState.failed
            ? LoadError(text: t('firstOpen'), onRetry: content.refresh)
            : const Padding(padding: EdgeInsets.all(16), child: Skeleton(height: 80)),
      );
    }
    final recitation = Recitation.of(context, surah);
    final top = <Widget>[
      SliverAppBar(
        pinned: true,
        backgroundColor: Inks.lapis,
        foregroundColor: Colors.white,
        systemOverlayStyle: overlay(Brightness.dark, bottom: Theme.of(context).brightness),
        leading: const BackArrow(color: Colors.white),
        title: Text(surah.name, style: context.type.titleLarge!.copyWith(color: Colors.white)),
        actions: [
          if (recitation != null) DownloadButton(recitation.track, color: Colors.white),
          if (recitation != null) FavoriteButton(recitation.track, color: Colors.white),
          if (recitation != null) TrackMenuButton(recitation.track, color: Colors.white),
        ],
      ),
      SliverToBoxAdapter(child: _Header(surah: surah, all: content.surahs(t.lang))),
      SliverToBoxAdapter(
        child: ContentWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 16),
              if (recitation == null) const Skeleton(count: 1, height: 48) else ...[RecitationPicker(recitation), const SizedBox(height: 10), _Listen(recitation.track)],
              const SizedBox(height: 8),
              _Tabs(tab: _tab, reciters: recitation?.available.length ?? 0, onChanged: (x) => setState(() => _tab = x)),
            ],
          ),
        ),
      ),
    ];
    final bottom = <Widget>[
      SliverToBoxAdapter(
        child: ContentWidth(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
          child: Row(
            children: [
              if (content.surah(t.lang, surah.id - 1) case final Surah s) Expanded(child: _Neighbour(s, next: false)) else const Spacer(),
              const SizedBox(width: 12),
              if (content.surah(t.lang, surah.id + 1) case final Surah s) Expanded(child: _Neighbour(s, next: true)) else const Spacer(),
            ],
          ),
        ),
      ),
    ];
    return Scaffold(
      body: switch (_tab) {
        SurahTab.text => ReadingView(key: ValueKey('text-${surah.id}'), surah: surah, track: recitation?.track, verse: widget.verse, page: widget.page, top: top, bottom: bottom),
        SurahTab.memorize => MemorizeView(key: ValueKey('memorize-${surah.id}'), surah: surah, track: recitation?.track, top: top, bottom: bottom),
        SurahTab.reciters => _RecitersView(surah: surah, available: recitation?.available ?? const [], top: top, bottom: bottom),
      },
    );
  }
}

class BackArrow extends StatelessWidget {
  const BackArrow({super.key, this.color});
  final Color? color;
  @override
  Widget build(BuildContext context) => RoundButton(
    icon: Ph.caretLeft,
    label: context.t('back'),
    color: color,
    onPressed: () => context.canPop() ? context.pop() : context.go('/'),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.surah, required this.all});
  final Surah surah;
  final List<Surah> all;
  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return ColoredBox(
      color: Inks.lapis,
      child: ContentWidth(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Text(
                      t.join([t(surah.makki ? 'makki' : 'madani'), t.arabic ? pagesOf(t, surah) : pagesOf(t, surah).toLowerCase()]),
                      style: context.type.bodyMedium!.copyWith(color: Inks.sky),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.55),
                  child: FittedBox(
                    child: Text(
                      surah.arabic,
                      textDirection: TextDirection.rtl,
                      style: const TextStyle(fontFamily: Fonts.display, fontWeight: FontWeight.w600, fontSize: 54, height: 1.4, color: Inks.leaf),
                    ),
                  ),
                ),
              ],
            ),
            MushafEdge(surahs: all, from: surah.startPage, to: surah.endPage, height: 32),
          ],
        ),
      ),
    );
  }
}

class _Listen extends StatelessWidget {
  const _Listen(this.track);
  final Track track;
  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks;
    final (current, active) = context.select<Player, (bool, bool)>((p) => (p.isCurrent(track), p.isCurrent(track) && p.isActive));
    final d = context.select<Downloads, Download?>((x) => x.of(track));
    final (online, wifi) = context.select<Network, (bool, bool)>((n) => (n.online, n.wifi));
    final kept = d?.status == DownloadStatus.done;
    final note = d == null
        ? (online ? null : t('playOffline'))
        : kept
        ? t('onDevice')
        : downloadLine(t, d, wifiWait: context.read<Downloads>().settings.wifiOnly && !wifi, online: online);
    return Row(
      children: [
        PillButton(
          label: t(active ? 'pause' : 'listen'),
          icon: active ? Ph.pauseFill : Ph.playFill,
          onPressed: () {
            final player = context.read<Player>();
            current ? player.toggle() : player.play(track, queue: queueAround(context.read<Content>(), t.lang, track));
          },
        ),
        const SizedBox(width: 12),
        if (note != null)
          Expanded(
            child: Row(
              children: [
                if (kept) ...[Icon(Ph.checkCircleFill, size: 16, color: i.teal), const SizedBox(width: 6)],
                Flexible(child: Text(note, style: context.type.bodySmall!.copyWith(color: kept ? i.teal : i.muted))),
              ],
            ),
          ),
      ],
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.tab, required this.reciters, required this.onChanged});
  final SurahTab tab;
  final int reciters;
  final ValueChanged<SurahTab> onChanged;
  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks;
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: i.line))),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (x, label) in [(SurahTab.text, t('textTab')), (SurahTab.memorize, t('memorize')), (SurahTab.reciters, t('recitersTab', {'n': reciters}))])
              Semantics(
                selected: tab == x,
                button: true,
                child: InkWell(
                  key: ValueKey('tab-${x.name}'),
                  onTap: () => onChanged(x),
                  child: AnimatedContainer(
                    duration: context.calm ? Duration.zero : const Duration(milliseconds: 250),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 2, color: tab == x ? i.accent : Colors.transparent))),
                    child: Text(label, style: context.type.titleMedium!.copyWith(color: tab == x ? i.accent : i.muted)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Neighbour extends StatelessWidget {
  const _Neighbour(this.surah, {required this.next});
  final Surah surah;
  final bool next;
  @override
  Widget build(BuildContext context) {
    final i = context.inks;
    final text = Flexible(
      child: Column(
        crossAxisAlignment: next ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Text(context.t(next ? 'nextSurah' : 'previousSurah'), style: context.type.bodySmall!.copyWith(color: i.muted), textAlign: next ? TextAlign.end : TextAlign.start),
          Text(surah.name, style: context.type.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
    final arrow = Icon(next ? Ph.caretRight : Ph.caretLeft, size: 18, color: i.muted);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => context.pushReplacement('/surah/${surah.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(mainAxisAlignment: next ? MainAxisAlignment.end : MainAxisAlignment.start, children: next ? [text, const SizedBox(width: 8), arrow] : [arrow, const SizedBox(width: 8), text]),
      ),
    );
  }
}

class _RecitersView extends StatefulWidget {
  const _RecitersView({required this.surah, required this.available, required this.top, required this.bottom});
  final Surah surah;
  final List<Reciter> available;
  final List<Widget> top, bottom;
  @override
  State<_RecitersView> createState() => _RecitersViewState();
}

class _RecitersViewState extends State<_RecitersView> {
  String _query = '';
  @override
  Widget build(BuildContext context) {
    final tracks = [for (final r in widget.available) Track.build(reciter: r, moshaf: r.defaultMoshaf(widget.surah.id), surah: widget.surah)];
    final shown = [for (final x in tracks) if (matches(_query, [x.reciterName])) x];
    return CustomScrollView(
      slivers: [
        ...widget.top,
        SliverToBoxAdapter(
          child: ContentWidth(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: SearchField(hint: context.t('filterReciters'), onChanged: (q) => setState(() => _query = q)),
          ),
        ),
        if (shown.isEmpty) SliverToBoxAdapter(child: Message(text: context.t('noReciter', {'q': _query.trim()}))),
        SliverList.builder(
          itemCount: shown.length,
          itemBuilder: (_, n) => ContentWidth(
            padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
            child: TrackRow(
              track: shown[n],
              queue: tracks,
              title: shown[n].reciterName,
              subtitle: shown[n].moshafName,
              lead: Avatar(id: shown[n].reciterId, name: shown[n].reciterName),
              showFavorite: false,
            ),
          ),
        ),
        ...widget.bottom,
      ],
    );
  }
}
