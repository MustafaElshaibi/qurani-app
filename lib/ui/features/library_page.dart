import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/account.dart';
import '../../data/content.dart';
import '../../data/library.dart';
import '../../data/player.dart';
import '../../domain/quran.dart';
import '../core/icons.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'reading.dart';
import 'tracks.dart';

const _favorites = 'favorites', _recent = 'recent', _saved = 'verses';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  String _shown = _favorites;

  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks, library = context.watch<Library>();
    final account = context.watch<Account>();
    final made = library.playlists;
    final mine = made.where((p) => p.id == _shown).firstOrNull;
    final shown = mine == null && !const [_favorites, _recent, _saved].contains(_shown) ? _favorites : _shown;
    final tracks = switch (shown) {
      _favorites => [for (final f in library.favorites) f.track],
      _recent => [for (final h in library.history) h.track],
      _saved => const <Track>[],
      _ => mine!.tracks,
    };
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: ContentWidth(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 20, 8, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(header: true, child: Text(t('library'), style: context.type.headlineMedium)),
                      if (account.enabled && account.user == null)
                        InkWell(
                          onTap: () => context.push('/account'),
                          child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(t('savedHere'), style: context.type.bodySmall!.copyWith(color: i.accent))),
                        )
                      else
                        Text(t('libraryIntro'), style: context.type.bodySmall!.copyWith(color: i.muted)),
                    ],
                  ),
                ),
                RoundButton(
                  icon: Ph.plus,
                  label: t('newLibrary'),
                  onPressed: () async {
                    final name = await askName(context, title: t('newLibrary'), action: t('create'));
                    if (name != null && mounted) setState(() => _shown = library.createPlaylist(name));
                  },
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: ContentWidth(
            padding: EdgeInsets.zero,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                spacing: 8,
                children: [
                  for (final (id, label) in [(_favorites, t('favorites')), (_recent, t('recent')), (_saved, t('savedVerses')), for (final p in made) (p.id, p.name)])
                    ChoicePill(label: label, selected: shown == id, onTap: () => setState(() => _shown = id)),
                ],
              ),
            ),
          ),
        ),
        if (mine != null || (tracks.isNotEmpty && shown == _favorites))
          SliverToBoxAdapter(
            child: ContentWidth(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (tracks.isNotEmpty) PillButton(label: t('playAll'), icon: Ph.playFill, onPressed: () => context.read<Player>().play(tracks.first, queue: tracks)),
                  if (tracks.isNotEmpty) PillButton(label: t('downloadAll'), icon: Ph.downloadSimple, look: Look.quiet, onPressed: () => askDownloadAll(context, tracks, mine?.name ?? t('favorites'))),
                  if (mine != null) ...[
                    PillButton(
                      label: t('rename'),
                      look: Look.quiet,
                      onPressed: () async {
                        final name = await askName(context, title: t('rename'), action: t('save'), initial: mine.name);
                        if (name != null) library.renamePlaylist(mine.id, name);
                      },
                    ),
                    PillButton(
                      label: t('delete'),
                      look: Look.quiet,
                      onPressed: () async {
                        final yes = await confirm(context, title: t('deleteLibrary', {'name': mine.name}), body: t('deleteLibraryBody'), action: t('delete'), danger: true);
                        if (!yes || !mounted) return;
                        setState(() => _shown = _favorites);
                        library.deletePlaylist(mine.id);
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        if (shown == _saved)
          const _SavedVerses()
        else if (tracks.isEmpty)
          SliverToBoxAdapter(
            child: Message(
              icon: shown == _recent ? Ph.clock : Ph.heart,
              text: t(shown == _recent ? 'emptyRecent' : shown == _favorites ? 'emptyFavorites' : 'emptyLibrary'),
              action: PillButton(label: t('browseReciters'), onPressed: () => context.go('/reciters')),
            ),
          )
        else
          SliverList.builder(
            itemCount: tracks.length,
            itemBuilder: (context, n) => ContentWidth(
              padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
              child: TrackRow(
                track: tracks[n],
                queue: tracks,
                title: context.surahName(tracks[n]),
                subtitle: context.reciterName(tracks[n]),
                lead: Avatar(id: tracks[n].reciterId, name: context.reciterName(tracks[n])),
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }
}

class _SavedVerses extends StatelessWidget {
  const _SavedVerses();
  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final notes = context.watch<Library>().notes.entries.toList()..sort((a, b) => b.value.at.compareTo(a.value.at));
    if (notes.isEmpty) {
      return SliverToBoxAdapter(
        child: Message(icon: Ph.bookmarkSimple, text: t('emptyVerses'), action: PillButton(label: t('allSurahs'), onPressed: () => context.go('/surahs'))),
      );
    }
    return SliverList.builder(itemCount: notes.length, itemBuilder: (_, n) => ContentWidth(child: _SavedVerse(verse: notes[n].key, note: notes[n].value.note)));
  }
}

class _SavedVerse extends StatelessWidget {
  const _SavedVerse({required this.verse, required this.note});
  final String verse, note;
  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks, content = context.watch<Content>();
    final [surah, number] = verse.split(':').map(int.parse).toList();
    final name = t('atVerse', {'name': content.surah(t.lang, surah)?.name ?? '', 'n': number});
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: i.line))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () => context.push('/surah/$surah?v=$number'),
                    child: Text(name, style: context.type.titleMedium!.copyWith(color: i.accent)),
                  ),
                ),
              ),
              RoundButton(icon: Ph.pencilSimple, size: 19, label: t('editNote', {'name': name}), color: i.muted, onPressed: () => editVerseNote(context, verse, name)),
            ],
          ),
          FutureBuilder(
            future: content.verses(surah),
            initialData: content.versesNow(surah),
            builder: (context, s) {
              final v = s.data?.where((v) => v.number == number).firstOrNull;
              return v == null
                  ? (s.hasError ? const SizedBox.shrink() : const Skeleton(count: 1, height: 48))
                  : Text(v.text, maxLines: 3, overflow: TextOverflow.ellipsis, textDirection: TextDirection.rtl, locale: const Locale('ar'), style: quranStyle(context, 24));
            },
          ),
          if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(note, style: context.type.bodyMedium!.copyWith(color: i.muted))),
        ],
      ),
    );
  }
}
