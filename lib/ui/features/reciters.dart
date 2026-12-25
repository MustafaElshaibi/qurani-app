import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/content.dart';
import '../../data/downloads.dart';
import '../../data/network.dart';
import '../../data/player.dart';
import '../../domain/quran.dart';
import '../core/icons.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'surah.dart' show BackArrow;
import 'tracks.dart';

Future<void> openLink(BuildContext context, String url) async {
  final t = context.words;
  final uri = Uri.tryParse(url);
  var ok = false;
  try {
    ok = uri != null && uri.isScheme('https') && await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Exception {
    ok = false;
  }
  if (!ok && context.mounted) toast(context, t('dataError'));
}

class RecitersPage extends StatefulWidget {
  const RecitersPage({super.key});
  @override
  State<RecitersPage> createState() => _RecitersPageState();
}

class _RecitersPageState extends State<RecitersPage> {
  var _filter = const ReciterFilter();

  void _set({String? query, int? Function()? riwayah, String? Function()? style, bool? complete, bool? withPhoto, bool? onDevice}) => setState(
    () => _filter = ReciterFilter(
      query: query ?? _filter.query,
      riwayah: riwayah == null ? _filter.riwayah : riwayah(),
      style: style == null ? _filter.style : style(),
      complete: complete ?? _filter.complete,
      withPhoto: withPhoto ?? _filter.withPhoto,
      onDevice: onDevice ?? _filter.onDevice,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.t, content = context.watch<Content>();
    final all = content.reciters(t.lang);
    final kept = context.watch<Downloads>().readyReciters;
    final photos = {for (final p in content.profiles.values) if (p.photo != null) p.id};
    final shown = _filter.apply(all, photos: photos, downloaded: kept)..sort((a, b) => a.name.compareTo(b.name));
    final recordings = all.fold(0, (n, r) => n + r.recordings);

    final names = <int, String>{}, count = <int, int>{};
    for (final m in all.expand((r) => r.moshafs)) {
      names.putIfAbsent(m.riwayah, () => m.riwayahName);
      count[m.riwayah] = (count[m.riwayah] ?? 0) + 1;
    }
    final riwayahs = names.keys.toList()..sort((a, b) => count[b]! - count[a]!);

    return RefreshIndicator(
      onRefresh: () => content.refresh(force: true),
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: ContentWidth(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(header: true, child: Text(t('allReciters'), style: context.type.headlineMedium)),
                  if (all.isNotEmpty) Text(t('recitersIntro', {'n': all.length, 'r': recordings}), style: context.type.bodyMedium!.copyWith(color: context.inks.muted)),
                  const SizedBox(height: 12),
                  SearchField(hint: t('filterReciters'), value: _filter.query, onChanged: (q) => _set(query: q)),
                ],
              ),
            ),
          ),
          if (all.isEmpty)
            SliverToBoxAdapter(
              child: content.state == LoadState.failed ? LoadError(text: t('firstOpen'), onRetry: content.refresh) : const Padding(padding: EdgeInsets.all(16), child: Skeleton(count: 9, height: 68)),
            )
          else ...[
            SliverToBoxAdapter(
              child: ContentWidth(
                padding: EdgeInsets.zero,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    spacing: 8,
                    children: [
                      ChoicePill(
                        label: _filter.riwayah == null ? t('riwayah') : names[_filter.riwayah] ?? t('riwayah'),
                        selected: _filter.riwayah != null,
                        onTap: () async {
                          final id = await pickOne<int>(
                            context,
                            title: t('riwayah'),
                            selected: _filter.riwayah ?? 0,
                            items: [(value: 0, title: t('everyRiwayah'), note: null, group: null), for (final id in riwayahs) (value: id, title: names[id]!, note: t('recitationCount', {'n': count[id]}), group: null)],
                          );
                          if (id != null) _set(riwayah: () => id == 0 ? null : id);
                        },
                      ),
                      if (kept.isNotEmpty) ChoicePill(label: t('onDevice'), selected: _filter.onDevice, onTap: () => _set(onDevice: !_filter.onDevice)),
                      for (final s in const ['murattal', 'mujawwad', 'teaching']) ChoicePill(label: t(s), selected: _filter.style == s, onTap: () => _set(style: () => _filter.style == s ? null : s)),
                      ChoicePill(label: t('complete'), selected: _filter.complete, onTap: () => _set(complete: !_filter.complete)),
                      if (photos.isNotEmpty) ChoicePill(label: t('withPhoto'), selected: _filter.withPhoto, onTap: () => _set(withPhoto: !_filter.withPhoto)),
                    ],
                  ),
                ),
              ),
            ),
            if (!_filter.isEmpty && shown.isNotEmpty)
              SliverToBoxAdapter(
                child: ContentWidth(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(t('shownOf', {'n': shown.length, 'all': all.length}), style: context.type.bodySmall!.copyWith(color: context.inks.muted)),
                ),
              ),
            if (shown.isEmpty)
              SliverToBoxAdapter(
                child: Message(
                  text: _filter.query.trim().isNotEmpty ? t('noReciter', {'q': _filter.query.trim()}) : t('noReciterFits'),
                  action: PillButton(label: t('clearFilters'), look: Look.quiet, onPressed: () => setState(() => _filter = const ReciterFilter())),
                ),
              )
            else
              SliverList.builder(
                itemCount: shown.length,
                itemBuilder: (_, n) => ContentWidth(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (n == 0 || shown[n].letter != shown[n - 1].letter)
                        Padding(padding: const EdgeInsets.only(top: 14, bottom: 2), child: Text(shown[n].letter, style: context.type.headlineSmall!.copyWith(color: context.inks.teal))),
                      ReciterRow(shown[n]),
                    ],
                  ),
                ),
              ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

class ReciterRow extends StatelessWidget {
  const ReciterRow(this.reciter, {super.key});
  final Reciter reciter;
  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks;
    final kept = context.select<Downloads, int>((d) => d.ready.where((x) => x.reciterId == reciter.id).length);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => context.push('/reciter/${reciter.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Avatar(id: reciter.id, name: reciter.name, size: 52),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(reciter.name, style: context.type.titleMedium),
                  Text(
                    reciter.moshafs.length == 1 ? t('surahCount', {'n': reciter.recordings}) : t.join([t('recitationCount', {'n': reciter.moshafs.length}), t('recordingCount', {'n': reciter.recordings})]),
                    style: context.type.bodySmall!.copyWith(color: i.muted),
                  ),
                ],
              ),
            ),
            if (kept > 0) ...[Icon(Ph.checkCircleFill, size: 16, color: i.teal, semanticLabel: t('onDevice')), const SizedBox(width: 4), Text(t.number(kept), style: context.type.bodySmall!.copyWith(color: i.teal))],
          ],
        ),
      ),
    );
  }
}

class ReciterPage extends StatefulWidget {
  const ReciterPage({super.key, required this.id});
  final int id;
  @override
  State<ReciterPage> createState() => _ReciterPageState();
}

class _ReciterPageState extends State<ReciterPage> {
  int? _moshaf;

  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks, content = context.watch<Content>();
    final reciter = content.reciter(t.lang, widget.id);
    if (reciter == null) {
      return Scaffold(
        appBar: AppBar(leading: const BackArrow()),
        body: content.state == LoadState.loading
            ? const Padding(padding: EdgeInsets.all(16), child: Skeleton())
            : content.state == LoadState.failed
            ? LoadError(text: t('firstOpen'), onRetry: content.refresh)
            : Message(text: t('noSuchReciter')),
      );
    }
    final moshaf = reciter.moshafs.where((m) => m.id == _moshaf).firstOrNull ?? reciter.defaultMoshaf()!;
    final tracks = tracksOf(content, t.lang, reciter, moshaf);
    final downloads = context.watch<Downloads>();
    final kept = tracks.where(downloads.isReady).toList();
    final photo = content.photoOf(reciter.id);
    final small = context.type.bodySmall!.copyWith(color: Inks.sky);
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            backgroundColor: Inks.lapis,
            foregroundColor: Colors.white,
            systemOverlayStyle: overlay(Brightness.dark, bottom: Theme.of(context).brightness),
            leading: const BackArrow(color: Colors.white),
            title: Text(reciter.name, style: context.type.titleLarge!.copyWith(color: Colors.white)),
          ),
          SliverToBoxAdapter(
            child: ColoredBox(
              color: Inks.lapis,
              child: ContentWidth(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
                child: Row(
                  children: [
                    Avatar(id: reciter.id, name: reciter.name, size: 108),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t('recitationCount', {'n': reciter.moshafs.length}), style: context.type.bodyMedium!.copyWith(color: Colors.white)),
                          Text(t('recordingCount', {'n': reciter.recordings}), style: context.type.bodyMedium!.copyWith(color: Colors.white)),
                          if (photo != null) ...[
                            const SizedBox(height: 4),
                            _Credit(text: t('photoBy', {'name': photo.author.isEmpty ? t('unknownAuthor') : photo.author}), url: photo.source, style: small),
                            _Credit(text: photo.license, url: photo.licenseUrl, style: small),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: ContentWidth(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (reciter.moshafs.length > 1)
                    PickField(
                      label: t('recitation'),
                      value: moshaf.name,
                      onTap: () async {
                        final id = await pickOne<int>(
                          context,
                          title: t('recitation'),
                          selected: moshaf.id,
                          items: [for (final m in reciter.moshafs) (value: m.id, title: m.name, note: t('surahCount', {'n': m.surahs.length}), group: null)],
                        );
                        if (id != null) setState(() => _moshaf = id);
                      },
                    )
                  else
                    Text(moshaf.name, style: context.type.bodyMedium!.copyWith(color: i.muted)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      PillButton(
                        label: t('playAll'),
                        icon: Ph.playFill,
                        onPressed: tracks.isEmpty
                            ? null
                            : () {
                                final offline = !context.read<Network>().online;
                                context.read<Player>().play(offline ? kept.firstOrNull ?? tracks.first : tracks.first, queue: tracks);
                              },
                      ),
                      if (kept.length < tracks.length) _DownloadAll(tracks: tracks, name: reciter.name),
                      if (kept.isNotEmpty)
                        PillButton(label: t('downloadsSize', {'n': kept.length, 'size': t.size(kept.fold(0, (n, x) => n + (downloads.of(x)?.size ?? 0)))}), icon: Ph.trash, look: Look.quiet, onPressed: () => askRemove(context, kept)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SliverList.builder(
            itemCount: tracks.length,
            itemBuilder: (_, n) {
              final track = tracks[n];
              final d = downloads.of(track);
              return ContentWidth(
                padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
                child: TrackRow(
                  track: track,
                  queue: tracks,
                  title: track.name,
                  subtitle: t.join([t(track.json['makkia'] == 1 ? 'makki' : 'madani'), if (d?.status == DownloadStatus.done && d?.size != null) t.size(d!.size!)]),
                  lead: Medallion(track.surah),
                ),
              );
            },
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

class _DownloadAll extends StatefulWidget {
  const _DownloadAll({required this.tracks, required this.name});
  final List<Track> tracks;
  final String name;
  @override
  State<_DownloadAll> createState() => _DownloadAllState();
}

class _DownloadAllState extends State<_DownloadAll> {
  bool _busy = false;
  @override
  Widget build(BuildContext context) => PillButton(
    label: context.t('downloadAll'),
    icon: Ph.downloadSimple,
    look: Look.quiet,
    busy: _busy,
    onPressed: () async {
      setState(() => _busy = true);
      await askDownloadAll(context, widget.tracks, widget.name);
      if (mounted) setState(() => _busy = false);
    },
  );
}

/// Who took the photo and on what terms, with a link to where it came from.
class _Credit extends StatelessWidget {
  const _Credit({required this.text, required this.url, required this.style});
  final String text;
  final String? url;
  final TextStyle style;
  @override
  Widget build(BuildContext context) => url == null || url!.isEmpty
      ? Text(text, style: style)
      : Semantics(
          link: true,
          child: InkWell(
            onTap: () => openLink(context, url!),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Text(text, style: style.copyWith(decoration: TextDecoration.underline, decorationColor: Inks.sky.withValues(alpha: 0.5))),
            ),
          ),
        );
}
