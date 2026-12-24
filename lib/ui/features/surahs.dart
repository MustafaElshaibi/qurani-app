import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/content.dart';
import '../../data/downloads.dart';
import '../../domain/quran.dart';
import '../core/icons.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

String pagesOf(Words t, Surah s) => s.startPage == s.endPage ? t('page', {'n': s.startPage}) : t('pages', {'a': s.startPage, 'b': s.endPage});

class SurahRow extends StatelessWidget {
  const SurahRow(this.surah, {super.key});
  final Surah surah;

  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks;
    final kept = context.select<Downloads, bool>((d) => d.readySurahs.contains(surah.id));
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: i.line))),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push('/surah/${surah.id}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Medallion(surah.id),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(surah.name, style: context.type.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(
                      t.join([t(surah.makki ? 'makki' : 'madani'), t.arabic ? pagesOf(t, surah) : pagesOf(t, surah).toLowerCase()]),
                      style: context.type.bodySmall!.copyWith(color: i.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (kept) Icon(Ph.checkCircleFill, size: 18, color: i.teal, semanticLabel: t('onDevice')),
              if (!t.arabic) ...[
                const SizedBox(width: 10),
                ExcludeSemantics(child: Text(surah.arabic, textDirection: TextDirection.rtl, style: context.type.headlineSmall)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class SurahsPage extends StatefulWidget {
  const SurahsPage({super.key});
  @override
  State<SurahsPage> createState() => _SurahsPageState();
}

class _SurahsPageState extends State<SurahsPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final t = context.t, content = context.watch<Content>();
    final all = content.surahs(t.lang);
    final latin = latinDigits(_query).trim();
    final byNumber = RegExp(r'^\d+$').hasMatch(latin);
    final shown = [for (final s in all) if (byNumber ? s.id == int.parse(latin) : matches(_query, [s.name, s.arabic])) s];
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: ContentWidth(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text(t('allSurahs'), style: context.type.headlineMedium)),
                const SizedBox(height: 12),
                SearchField(hint: t('filterSurahs'), onChanged: (q) => setState(() => _query = q)),
              ],
            ),
          ),
        ),
        if (all.isEmpty)
          SliverToBoxAdapter(
            child: content.state == LoadState.failed ? LoadError(text: t('firstOpen'), onRetry: content.refresh) : const Padding(padding: EdgeInsets.all(16), child: Skeleton(count: 10)),
          )
        else if (shown.isEmpty)
          SliverToBoxAdapter(child: Message(text: t('noSurah', {'q': _query.trim()})))
        else
          SliverList.builder(itemCount: shown.length, itemBuilder: (_, n) => ContentWidth(child: SurahRow(shown[n]))),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}
