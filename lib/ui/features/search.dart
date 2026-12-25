import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/api.dart';
import '../../data/content.dart';
import '../../data/network.dart';
import '../../domain/quran.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'reading.dart' show quranStyle;
import 'surah.dart' show BackArrow;

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  static const _limit = 6;
  static const _longEnough = 3; // letters before the verses are searched too

  String _query = '';
  Timer? _settle;
  List<VerseHit> _hits = const [];
  bool _searching = false, _failed = false;

  @override
  void dispose() {
    _settle?.cancel();
    super.dispose();
  }

  void _type(String q) {
    _settle?.cancel();
    final typed = q.trim();
    final ask = typed.length >= _longEnough && RegExp(r'\p{L}', unicode: true).hasMatch(typed) && context.read<Network>().online;
    setState(() {
      _query = q;
      _hits = const [];
      _failed = false;
      _searching = ask;
    });
    if (!ask) return;
    _settle = Timer(const Duration(milliseconds: 350), () async {
      try {
        final hits = await context.read<Content>().api.search(typed);
        if (mounted && _query.trim() == typed) {
          setState(() {
            _hits = hits;
            _searching = false;
          });
        }
      } on ApiException {
        if (mounted && _query.trim() == typed) {
          setState(() {
            _failed = true;
            _searching = false;
          });
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks, content = context.watch<Content>();
    final other = t.arabic ? 'eng' : 'ar'; // both languages are searched, whichever one is shown
    final q = _query.trim(), latin = latinDigits(q);
    final byNumber = RegExp(r'^\d+$').hasMatch(latin);
    final at = verseReference(q);
    String name(int surah) => content.surah(t.lang, surah)?.name ?? '';
    final surahs = q.isEmpty || at != null
        ? const <Surah>[]
        : [for (final s in content.surahs(t.lang)) if (byNumber ? '${s.id}'.startsWith(latin) : matches(q, [s.name, s.arabic, content.surah(other, s.id)?.name])) s].take(_limit).toList();
    final reciters = q.isEmpty || at != null || byNumber
        ? const <Reciter>[]
        : [for (final r in content.reciters(t.lang)) if (matches(q, [r.name, content.reciter(other, r.id)?.name])) r].take(_limit).toList();
    final small = context.type.bodySmall!.copyWith(color: i.muted);
    Widget row(Widget lead, String title, String kind, String to) => ListTile(
      leading: lead,
      title: Text(title, style: context.type.titleMedium),
      trailing: Text(kind, style: small),
      minTileHeight: 60,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      onTap: () => context.push(to),
    );
    final rows = <Widget>[
      if (at != null) row(Medallion(at.verse, size: 40), t('atVerse', {'name': name(at.surah), 'n': at.verse}), t('goToVerse'), '/surah/${at.surah}?v=${at.verse}'),
      for (final s in surahs) row(Medallion(s.id, size: 40), s.name, t('surah'), '/surah/${s.id}'),
      for (final r in reciters) row(Avatar(id: r.id, name: r.name, size: 40), r.name, t('reciters'), '/reciter/${r.id}'),
      for (final h in _hits)
        InkWell(
          onTap: () => context.push('/surah/${h.verse.surah}?v=${h.verse.number}'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(t('atVerse', {'name': name(h.verse.surah), 'n': h.verse.number}), style: context.type.bodySmall!.copyWith(color: i.teal, fontWeight: FontWeight.w500)),
                Text(h.verse.text, maxLines: 2, overflow: TextOverflow.ellipsis, textDirection: TextDirection.rtl, locale: const Locale('ar'), style: quranStyle(context, 21)),
                if (!t.arabic && h.meaning.isNotEmpty && !content.isHidden(Reading.saheeh)) Text(h.meaning, maxLines: 2, overflow: TextOverflow.ellipsis, style: small),
              ],
            ),
          ),
        ),
    ];
    final note = _searching
        ? t('searchingVerses')
        : _failed
        ? t('verseSearchFailed')
        : q.length >= _longEnough && !context.watch<Network>().online
        ? t('searchNeedsNet')
        : rows.isEmpty && q.isNotEmpty
        ? t('noResults', {'q': q})
        : null;
    return Scaffold(
      appBar: AppBar(
        leading: const BackArrow(),
        titleSpacing: 0,
        toolbarHeight: 68,
        title: Padding(padding: const EdgeInsetsDirectional.only(end: 16), child: SearchField(hint: t('searchHint'), autofocus: true, onChanged: _type)),
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          ContentWidth(padding: EdgeInsets.zero, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows)),
          if (note != null) Padding(padding: const EdgeInsets.all(20), child: Text(note, textAlign: TextAlign.center, style: small)),
        ],
      ),
    );
  }
}
