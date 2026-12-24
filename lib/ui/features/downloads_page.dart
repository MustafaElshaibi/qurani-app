import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/downloads.dart';
import '../../data/network.dart';
import '../../data/player.dart';
import '../../data/settings.dart';
import '../core/icons.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'tracks.dart';

/// What is on its way, and what already plays with no internet.
class DownloadsPage extends StatelessWidget {
  const DownloadsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks, downloads = context.watch<Downloads>();
    final all = downloads.all;
    final done = [for (final d in all) if (d.status == DownloadStatus.done) d];
    final open = [for (final d in all) if (d.status != DownloadStatus.done) d];
    final active = open.where((d) => d.active).length;
    final byReciter = <int, List<Download>>{};
    for (final d in done) {
      (byReciter[d.track.reciterId] ??= []).add(d);
    }
    for (final list in byReciter.values) {
      list.sort((a, b) => a.track.surah - b.track.surah);
    }
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: ContentWidth(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text(t('downloads'), style: context.type.headlineMedium)),
                if (done.isNotEmpty) Text(t('downloadsSize', {'n': done.length, 'size': t.size(downloads.bytes)}), style: context.type.bodyMedium!.copyWith(color: i.muted)),
                if (done.isNotEmpty) Text(t('downloadsIntro'), style: context.type.bodySmall!.copyWith(color: i.muted)),
              ],
            ),
          ),
        ),
        if (all.isEmpty)
          SliverToBoxAdapter(
            child: Message(icon: Ph.downloadSimple, text: t('downloadsEmpty'), action: PillButton(label: t('browseReciters'), onPressed: () => context.go('/reciters'))),
          ),
        if (downloads.heldForWifi)
          SliverToBoxAdapter(
            child: ContentWidth(
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 8),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: i.sunken, borderRadius: BorderRadius.circular(14)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [Icon(Ph.wifiHigh, size: 20, color: i.teal), const SizedBox(width: 10), Expanded(child: Text(t('heldForWifi'), style: context.type.bodyMedium))]),
                    if (context.watch<Network>().online) ...[
                      const SizedBox(height: 10),
                      PillButton(label: t('useMobileData'), look: Look.quiet, onPressed: () => context.read<Settings>().set({'wifiOnly': false})),
                    ],
                  ],
                ),
              ),
            ),
          ),
        if (open.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: _Head(
              title: t('underWay'),
              action: active > 0 ? t('pauseAll') : t('resumeAll'),
              onAction: active > 0 ? downloads.pauseAll : downloads.resumeAll,
            ),
          ),
          SliverList.builder(
            itemCount: open.length,
            itemBuilder: (_, n) => ContentWidth(
              padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
              child: _UnderWay(open[n]),
            ),
          ),
        ],
        for (final list in byReciter.values) ...[
          SliverToBoxAdapter(child: _ReciterHead(list)),
          SliverList.builder(
            itemCount: list.length,
            itemBuilder: (context, n) => ContentWidth(
              padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
              child: TrackRow(
                track: list[n].track,
                queue: [for (final d in list) d.track],
                title: context.surahName(list[n].track),
                subtitle: t.join([t.size(list[n].size ?? 0), list[n].track.moshafName]),
                lead: Medallion(list[n].track.surah),
                showFavorite: false,
              ),
            ),
          ),
        ],
        if (done.length > 1)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Center(child: PillButton(label: t('removeAll'), icon: Ph.trash, look: Look.quiet, onPressed: () => askRemove(context, [for (final d in done) d.track], everything: true))),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }
}

class _Head extends StatelessWidget {
  const _Head({required this.title, required this.action, required this.onAction});
  final String title, action;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) => ContentWidth(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    child: Row(
      children: [
        Expanded(child: Text(title, style: context.type.titleLarge)),
        TextButton(onPressed: onAction, child: Text(action, style: context.type.labelLarge!.copyWith(color: context.inks.accent, fontWeight: FontWeight.w500))),
      ],
    ),
  );
}

class _UnderWay extends StatelessWidget {
  const _UnderWay(this.d);
  final Download d;
  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks, n = context.watch<Network>();
    final trouble = d.status == DownloadStatus.failed || d.status == DownloadStatus.missing;
    final wifiOnly = context.select<Settings, bool>((s) => s.wifiOnly);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Medallion(d.track.surah),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.join([context.surahName(d.track), context.reciterName(d.track)]), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.type.titleMedium),
                if (!trouble)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(value: d.progress, minHeight: 4, color: i.teal, backgroundColor: i.line),
                    ),
                  ),
                Text(
                  downloadLine(t, d, wifiWait: wifiOnly && !n.wifi, online: n.online),
                  style: context.type.bodySmall!.copyWith(color: trouble ? i.danger : i.muted),
                ),
              ],
            ),
          ),
          DownloadButton(d.track),
          RoundButton(icon: Ph.x, size: 18, label: t('removeDownload'), color: i.muted, onPressed: () => context.read<Downloads>().remove([d.track])),
        ],
      ),
    );
  }
}

class _ReciterHead extends StatelessWidget {
  const _ReciterHead(this.list);
  final List<Download> list;
  @override
  Widget build(BuildContext context) {
    final t = context.t, first = list.first.track;
    final tracks = [for (final d in list) d.track];
    return ContentWidth(
      padding: const EdgeInsetsDirectional.only(start: 16, end: 4, top: 22, bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => context.push('/reciter/${first.reciterId}'),
              child: Row(
                children: [
                  Avatar(id: first.reciterId, name: context.reciterName(first), size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.reciterName(first), style: context.type.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
                        Text(
                          t('downloadsSize', {'n': list.length, 'size': t.size(list.fold(0, (n, d) => n + (d.size ?? 0)))}),
                          style: context.type.bodySmall!.copyWith(color: context.inks.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          RoundButton(icon: Ph.playFill, label: t('playAll'), color: context.inks.accent, onPressed: () => context.read<Player>().play(tracks.first, queue: tracks)),
          RoundButton(icon: Ph.trash, label: t('removeDownload'), color: context.inks.muted, onPressed: () => askRemove(context, tracks)),
        ],
      ),
    );
  }
}
