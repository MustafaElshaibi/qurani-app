import 'dart:math';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/content.dart';
import '../../data/library.dart';
import '../../domain/quran.dart';
import '../../domain/study.dart';
import '../core/icons.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'surah.dart' show BackArrow;

class PlanPage extends StatelessWidget {
  const PlanPage({super.key});
  @override
  Widget build(BuildContext context) {
    final t = context.t, library = context.watch<Library>();
    final k = library.khatma, plan = library.plan;
    final surahs = context.select<Content, List<Surah>>((c) => c.surahs(t.lang));
    return Scaffold(
      appBar: AppBar(leading: const BackArrow(), title: Text(t('plan'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(t('planIntro'), style: context.type.bodyMedium!.copyWith(color: context.inks.muted)),
                _Section(title: t('khatma'), aside: (k?.completed ?? 0) > 0 ? t('khatmaCount', {'n': k!.completed}) : null, child: k == null || plan == null ? const _Start() : _Khatma(k: k, plan: plan, surahs: surahs)),
                if (k != null || library.days.isNotEmpty) _Section(title: t('readingDays'), child: _Days(library.days)),
                _Section(title: t('knownByHeart'), aside: library.versesKnown > 0 ? t('verseCount', {'n': library.versesKnown}) : null, child: _Known(library.memorized, surahs)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.aside});
  final String title;
  final String? aside;
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 26),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(child: Semantics(header: true, child: Text(title, style: context.type.headlineSmall))),
            if (aside != null) Text(aside!, style: context.type.bodySmall!.copyWith(color: context.inks.muted)),
          ],
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

class _Start extends StatefulWidget {
  const _Start();
  @override
  State<_Start> createState() => _StartState();
}

class _StartState extends State<_Start> {
  int _days = 30;
  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t('khatmaIntro'), style: context.type.bodyMedium!.copyWith(color: context.inks.muted)),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final n in const [7, 15, 30, 60, 90, 180, 365]) ChoicePill(label: t('dayCount', {'n': n}), selected: _days == n, onTap: () => setState(() => _days = n))],
        ),
        const SizedBox(height: 16),
        Text(t('khatmaPreview', {'n': (totalPages / _days).ceil(), 'date': t.date(addDays(dayOf(), _days - 1))}), style: context.type.bodyLarge),
        const SizedBox(height: 16),
        PillButton(label: t('startKhatma'), onPressed: () => context.read<Library>().startKhatma(_days)),
      ],
    );
  }
}

class _Khatma extends StatelessWidget {
  const _Khatma({required this.k, required this.plan, required this.surahs});
  final Khatma k;
  final KhatmaToday plan;
  final List<Surah> surahs;

  @override
  Widget build(BuildContext context) {
    final t = context.t, library = context.read<Library>();
    final next = mainSurahOnPage(surahs, plan.from);
    final small = context.type.bodySmall!.copyWith(color: Inks.sky);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: Inks.lapis, borderRadius: BorderRadius.circular(22)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(t(plan.finished ? 'khatmaDone' : plan.done ? 'todayDone' : 'today'), style: context.type.bodyMedium!.copyWith(color: Inks.sky)),
              const SizedBox(height: 4),
              Text(
                plan.finished ? t('khatmaPraise') : plan.done ? t('tomorrowFrom', {'n': plan.from}) : t('todayPages', {'a': plan.from, 'b': plan.until}),
                style: context.type.headlineMedium!.copyWith(color: Colors.white),
              ),
              const SizedBox(height: 18),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: k.page / totalPages, minHeight: 12, color: Inks.leaf, backgroundColor: Colors.white.withValues(alpha: 0.15)),
              ),
              const SizedBox(height: 10),
              Text(t('pagesRead', {'n': k.page, 'all': totalPages, 'p': (k.page / totalPages * 100).round()}), style: small),
              if (!plan.finished) Text(plan.late ? t('khatmaLate', {'date': t.date(plan.last)}) : t('khatmaEnds', {'date': t.date(plan.last), 'n': plan.daysLeft}), style: small),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: plan.finished
                    ? [PillButton(label: t('startAgain'), look: Look.leaf, onPressed: () => library.startKhatma(k.days))]
                    : [
                        if (next != null) PillButton(label: t('readFrom', {'name': next.name}), look: Look.leaf, onPressed: () => context.push('/surah/${next.id}?p=${plan.from}')),
                        if (!plan.done) PillButton(label: t('readToday'), icon: Ph.check, look: Look.onLapis, onPressed: () => library.moveKhatma(plan.until)),
                      ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(t('lastPage'), style: context.type.bodySmall!.copyWith(color: context.inks.muted)),
            RoundButton(icon: Ph.minus, size: 18, label: t('pageBack'), onPressed: k.page <= 0 ? null : () => library.moveKhatma(k.page - 1)),
            Text(t.number(k.page), style: context.type.titleMedium),
            RoundButton(icon: Ph.plus, size: 18, label: t('pageOn'), onPressed: plan.finished ? null : () => library.moveKhatma(k.page + 1)),
            TextButton(
              onPressed: () async {
                if (await confirm(context, title: t('endKhatmaAsk'), body: t('endKhatmaBody'), action: t('endKhatma'), danger: true)) library.endKhatma();
              },
              child: Text(t('endKhatma')),
            ),
          ],
        ),
      ],
    );
  }
}

/// The last four weeks, one square a day, darker where more was read.
class _Days extends StatelessWidget {
  const _Days(this.days);
  final Map<String, int> days;
  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks, today = dayOf();
    final run = streak(days, today);
    final shown = [for (var n = 27; n >= 0; n--) addDays(today, -n)];
    final most = shown.fold(1, (m, d) => max(m, days[d] ?? 0));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Ph.fire, color: run > 0 ? i.danger : i.muted),
            const SizedBox(width: 8),
            Expanded(child: Text(run > 0 ? t('streak', {'n': run}) : t('noStreak'), style: context.type.titleMedium)),
          ],
        ),
        const SizedBox(height: 14),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            children: [
              for (final d in shown)
                Semantics(
                  label: t.join([t.date(d), t('pageCount', {'n': days[d] ?? 0})]),
                  excludeSemantics: true,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(i.gold.withValues(alpha: (days[d] ?? 0) == 0 ? 0 : 0.2 + 0.5 * days[d]! / most), i.sunken),
                      borderRadius: BorderRadius.circular(8),
                      border: d == today ? Border.all(color: i.accent, width: 2) : null,
                    ),
                    alignment: Alignment.center,
                    child: Text(t.number(int.parse(d.substring(8))), style: context.type.labelMedium, textScaler: TextScaler.noScaling),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Known extends StatelessWidget {
  const _Known(this.memorized, this.surahs);
  final Map<int, Memorized> memorized;
  final List<Surah> surahs;
  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks, today = dayOf(), library = context.read<Library>();
    if (memorized.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t('memorizeIntro'), style: context.type.bodyMedium!.copyWith(color: i.muted)),
          const SizedBox(height: 16),
          PillButton(label: t('memorizeStart'), onPressed: () => context.push('/surah/112?tab=memorize')),
        ],
      );
    }
    final rows = memorized.entries.where((e) => e.key <= surahs.length).toList()
      ..sort((a, b) => a.value.dueOn == b.value.dueOn ? a.key - b.key : a.value.dueOn.compareTo(b.value.dueOn));
    return Column(
      children: [
        for (final e in rows)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: i.line))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  onTap: () => context.push('/surah/${e.key}?tab=memorize'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(surahs[e.key - 1].name, style: context.type.titleMedium),
                        Text(
                          t.join([t('verseCount', {'n': countVerses(e.value.verses)}), e.value.dueOn.compareTo(today) <= 0 ? t('reviewNow') : t('reviewOn', {'date': t.date(e.value.dueOn)})]),
                          style: context.type.bodySmall!.copyWith(color: i.muted),
                        ),
                      ],
                    ),
                  ),
                ),
                if (e.value.dueOn.compareTo(today) <= 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        PillButton(label: t('remembered'), icon: Ph.check, onPressed: () => library.reviewed(e.key, true)),
                        PillButton(label: t('needsWork'), look: Look.quiet, onPressed: () => library.reviewed(e.key, false)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
