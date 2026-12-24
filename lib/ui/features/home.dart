import 'dart:math';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/content.dart';
import '../../data/library.dart';
import '../../data/player.dart';
import '../../data/settings.dart';
import '../../domain/quran.dart';
import '../core/icons.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'recitation.dart';
import 'surahs.dart';
import 'tracks.dart';

const _wellKnown = [102, 54, 51, 123, 112, 92, 118, 5, 31, 30, 81, 253];
const _oftenRead = [18, 36, 55, 56, 67, 1];

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t, content = context.watch<Content>();
    final surahs = content.surahs(t.lang), reciters = content.reciters(t.lang);
    if (surahs.isEmpty) {
      return content.state == LoadState.failed
          ? LoadError(text: t('firstOpen'), onRetry: content.refresh)
          : const Padding(padding: EdgeInsets.all(16), child: SingleChildScrollView(child: Skeleton(count: 8, height: 72)));
    }
    final featured = content.profiles.values.where((p) => p.featured != null).toList()..sort((a, b) => a.featured!.compareTo(b.featured!));
    final chosen = {...featured.map((p) => p.id), ..._wellKnown}.map((id) => reciters.where((r) => r.id == id).firstOrNull).nonNulls.take(10).toList();
    return RefreshIndicator(
      onRefresh: () => content.refresh(force: true),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          _Hero(surahs: surahs),
          ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 16),
                _Resume(surahs: surahs),
                _Head(title: t('popularReciters'), more: t('allReciters'), to: '/reciters'),
              ],
            ),
          ),
          SizedBox(
            height: 150 * MediaQuery.textScalerOf(context).scale(16) / 16,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: chosen.length,
              separatorBuilder: (_, _) => const SizedBox(width: 4),
              itemBuilder: (_, n) => _ReciterTile(chosen[n]),
            ),
          ),
          ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Head(title: t('oftenRead'), more: t('allSurahs'), to: '/surahs'),
                for (final id in _oftenRead) SurahRow(surahs[id - 1]),
                const SizedBox(height: 24),
                Text(t('credits'), style: context.type.bodySmall!.copyWith(color: context.inks.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Head extends StatelessWidget {
  const _Head({required this.title, required this.more, required this.to});
  final String title, more, to;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 8),
    child: Row(
      children: [
        Expanded(child: Semantics(header: true, child: Text(title, style: context.type.headlineSmall))),
        TextButton(onPressed: () => context.go(to), child: Text(more, style: context.type.labelLarge!.copyWith(color: context.inks.accent, fontWeight: FontWeight.w500))),
      ],
    ),
  );
}

class _ReciterTile extends StatelessWidget {
  const _ReciterTile(this.reciter);
  final Reciter reciter;
  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: () => context.push('/reciter/${reciter.id}'),
    child: SizedBox(
      width: 104,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        child: Column(
          children: [
            Avatar(id: reciter.id, name: reciter.name, size: 76),
            const SizedBox(height: 8),
            Expanded(child: Text(reciter.name, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: context.type.bodySmall!.copyWith(height: 1.3))),
          ],
        ),
      ),
    ),
  );
}

/// The lapis panel: a surah to begin with, and the edge of the mushaf to pick another by hand.
class _Hero extends StatefulWidget {
  const _Hero({required this.surahs});
  final List<Surah> surahs;
  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> {
  int? _page;
  int? _picked; // a surah chosen from a page that holds several

  @override
  Widget build(BuildContext context) {
    final t = context.t, type = context.type;
    final friday = DateTime.now().weekday == DateTime.friday;
    final start = widget.surahs[(friday ? kahf : fatihah) - 1];
    final page = _page ?? start.startPage;
    final here = surahsOnPage(widget.surahs, page);
    final surah = here.where((s) => s.id == _picked).firstOrNull ?? mainSurahOnPage(widget.surahs, page) ?? start;
    final recitation = Recitation.of(context, surah);
    final track = recitation?.track;
    final playing = context.select<Player, bool>((p) => p.current?.surah == surah.id && p.isActive);
    final small = type.bodyMedium!.copyWith(color: Inks.sky);

    return ColoredBox(
      color: Inks.lapis,
      child: ContentWidth(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(t('homeTitle'), style: type.headlineMedium!.copyWith(color: Colors.white))),
            const SizedBox(height: 12),
            SizedBox(
              height: 118,
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  child: AnimatedSwitcher(
                    duration: context.calm ? Duration.zero : const Duration(milliseconds: 350),
                    transitionBuilder: (child, a) => FadeTransition(opacity: a, child: child),
                    child: Text(
                      surah.arabic,
                      key: ValueKey(surah.id),
                      textDirection: TextDirection.rtl,
                      style: const TextStyle(fontFamily: Fonts.display, fontWeight: FontWeight.w600, fontSize: 84, height: 1.35, color: Inks.leaf),
                    ),
                  ),
                ),
              ),
            ),
            if (!t.arabic) Text(surah.name, style: type.headlineSmall!.copyWith(color: Colors.white)),
            const SizedBox(height: 4),
            Text(_page == null && friday ? t('friday') : t.join([t('page', {'n': page}), t(surah.makki ? 'makki' : 'madani')]), style: small),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                PillButton(label: t('read'), look: Look.leaf, onPressed: () => context.push('/surah/${surah.id}')),
                PillButton(
                  label: t(playing ? 'pause' : 'listen'),
                  icon: playing ? Ph.pauseFill : Ph.playFill,
                  look: Look.onLapis,
                  onPressed: track == null
                      ? null
                      : () {
                          final player = context.read<Player>();
                          player.current?.surah == surah.id ? player.toggle() : player.play(track, queue: queueAround(context.read<Content>(), t.lang, track));
                        },
                ),
              ],
            ),
            const SizedBox(height: 22),
            MushafEdge(
              surahs: widget.surahs,
              from: page,
              to: page,
              onChanged: (p) => setState(() {
                _page = p;
                _picked = null;
              }),
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: here.length > 1 && _page != null
                  ? Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [for (final s in here) PillButton(label: s.name, look: s.id == surah.id ? Look.leaf : Look.onLapis, onPressed: () => setState(() => _picked = s.id))],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t('spineHint'), style: type.bodySmall!.copyWith(color: Inks.sky)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            for (final (key, color) in [('makki', Inks.makki), ('madani', Inks.sky)]) ...[
                              Container(width: 4, height: 14, color: color),
                              const SizedBox(width: 6),
                              Text(t(key), style: type.bodySmall!.copyWith(color: Inks.sky)),
                              const SizedBox(width: 16),
                            ],
                          ],
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The edge of a closed mushaf: one line per page, 604 in all, read right to left in both
/// languages. Teal pages are Makkan, sky pages Madinan; the first page of a surah stands taller.
class MushafEdge extends StatelessWidget {
  const MushafEdge({super.key, required this.surahs, required this.from, required this.to, this.onChanged, this.height = 88});
  final List<Surah> surahs;
  final int from, to;
  final ValueChanged<int>? onChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final picture = RepaintBoundary(child: CustomPaint(size: Size(double.infinity, height), painter: _EdgePainter(surahs, from, to)));
    final change = onChanged;
    if (change == null) return ExcludeSemantics(child: picture);
    String describe(int p) => t.join([t('page', {'n': p}), mainSurahOnPage(surahs, p)?.name ?? '']);
    return LayoutBuilder(
      builder: (_, box) {
        void at(Offset o) {
          final p = (totalPages - (o.dx / box.maxWidth * totalPages).floor()).clamp(1, totalPages);
          if (p != from) change(p);
        }

        return Semantics(
          slider: true,
          label: t('spineLabel'),
          value: describe(from),
          increasedValue: describe(min(totalPages, from + 1)),
          decreasedValue: describe(max(1, from - 1)),
          onIncrease: () => change(min(totalPages, from + 1)),
          onDecrease: () => change(max(1, from - 1)),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => at(d.localPosition),
            onHorizontalDragStart: (d) => at(d.localPosition),
            onHorizontalDragUpdate: (d) => at(d.localPosition),
            child: picture,
          ),
        );
      },
    );
  }
}

class _EdgePainter extends CustomPainter {
  const _EdgePainter(this.surahs, this.from, this.to);
  final List<Surah> surahs;
  final int from, to;

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / totalPages, y = size.height / 64;
    final paint = Paint()..strokeWidth = max(0.5, step * 0.55);
    for (var page = 1; page <= totalPages; page++) {
      final s = mainSurahOnPage(surahs, page);
      final x = (totalPages - page + 0.5) * step;
      paint.color = s?.makki ?? true ? Inks.makki : Inks.sky;
      canvas.drawLine(Offset(x, (s?.startPage == page ? 4 : 16) * y), Offset(x, 60 * y), paint);
    }
    final width = max((to - from + 1) * step, 3.0);
    final right = (totalPages - from + 1) * step;
    canvas.drawRect(Rect.fromLTWH(max(0, right - width), 0, width, size.height), Paint()..color = Inks.leaf);
  }

  @override
  bool shouldRepaint(_EdgePainter old) => old.from != from || old.to != to || old.surahs != surahs;
}

/// Ways back to what was begun.
class _Resume extends StatelessWidget {
  const _Resume({required this.surahs});
  final List<Surah> surahs;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final last = context.select<Settings, ({int surah, int verse})?>((s) => s.lastRead);
    final library = context.watch<Library>();
    final silent = context.select<Player, bool>((p) => p.current == null);
    final heard = silent ? library.history.firstOrNull?.track : null;
    final plan = library.plan;
    final read = last != null && last.surah >= 1 && last.surah <= surahs.length ? surahs[last.surah - 1] : null;
    Widget card(IconData icon, String label, String text, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: context.inks.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(icon, color: context.inks.teal, size: 26),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: context.type.bodySmall!.copyWith(color: context.inks.muted)),
                      Text(text, style: context.type.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Column(
      children: [
        if (read != null) card(Ph.bookOpen, t('continueReading'), t('atVerse', {'name': read.name, 'n': last!.verse}), () => context.push('/surah/${read.id}')),
        if (heard != null)
          card(
            Ph.playFill,
            t('continueListening'),
            t.join([context.surahName(heard), context.reciterName(heard)]),
            () => context.read<Player>().play(heard, queue: queueAround(context.read<Content>(), t.lang, heard)),
          ),
        card(
          Ph.flag,
          t('plan'),
          plan == null
              ? t('planInvite')
              : plan.finished
              ? t('khatmaDone')
              : plan.done
              ? t('todayDone')
              : t('todayPages', {'a': plan.from, 'b': plan.until}),
          () => context.push('/plan'),
        ),
        card(Ph.broadcast, t('live'), t('liveTitle'), () => context.push('/live')),
      ],
    );
  }
}
