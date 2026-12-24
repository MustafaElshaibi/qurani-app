import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/content.dart';
import '../../data/downloads.dart';
import '../../data/network.dart';
import '../../data/settings.dart';
import '../../domain/quran.dart';
import '../core/strings.dart';
import '../core/widgets.dart';

/// Which recitation to use for a surah, and how to change it.
class Recitation {
  const Recitation({required this.surah, required this.available, required this.reciter, required this.moshafs, required this.moshaf, required this.track});

  static const _firstChoice = 102; // Maher Al Meaqli, until the listener picks someone

  final Surah surah;
  final List<Reciter> available;
  final Reciter reciter;
  final List<Moshaf> moshafs;
  final Moshaf moshaf;
  final Track track;

  /// Null until the reciters are there.
  static Recitation? of(BuildContext context, Surah surah) {
    final lang = context.t.lang;
    final all = context.select<Content, List<Reciter>>((c) => c.reciters(lang));
    final chosen = context.select<Settings, ({int reciter, int? moshaf})?>((s) => s.chosenReciter);
    return find(all, surah, chosen);
  }

  static Recitation? find(List<Reciter> all, Surah surah, ({int reciter, int? moshaf})? chosen) {
    final available = all.where((r) => r.hasSurah(surah.id)).toList()..sort((a, b) => a.name.compareTo(b.name));
    final reciter = available.where((r) => r.id == chosen?.reciter).firstOrNull ?? available.where((r) => r.id == _firstChoice).firstOrNull ?? available.firstOrNull;
    if (reciter == null) return null;
    final moshafs = reciter.moshafs.where((m) => m.has(surah.id)).toList();
    final moshaf = moshafs.where((m) => m.id == chosen?.moshaf).firstOrNull ?? reciter.defaultMoshaf(surah.id)!;
    return Recitation(surah: surah, available: available, reciter: reciter, moshafs: moshafs, moshaf: moshaf, track: Track.build(reciter: reciter, moshaf: moshaf, surah: surah));
  }
}

/// The reciter for this surah and, when they have several, which of their recitations.
class RecitationPicker extends StatelessWidget {
  const RecitationPicker(this.recitation, {super.key});
  final Recitation recitation;

  @override
  Widget build(BuildContext context) {
    final t = context.t, r = recitation, settings = context.read<Settings>();
    // Without a connection, those already on the device come first and say so.
    final offline = context.select<Network, bool>((n) => !n.online);
    final downloads = context.watch<Downloads>();
    final kept = {for (final x in downloads.ready) if (x.surah == r.surah.id) x.reciterId};
    final list = [...r.available.where((x) => kept.contains(x.id)), ...r.available.where((x) => !kept.contains(x.id))];
    return Column(
      children: [
        PickField(
          label: t('recitedBy'),
          value: r.reciter.name,
          onTap: () async {
            final id = await pickOne<int>(
              context,
              title: t('recitedBy'),
              selected: r.reciter.id,
              items: [for (final x in offline ? list : r.available) (value: x.id, title: x.name, note: kept.contains(x.id) ? t('onDevice') : null, group: null)],
            );
            if (id != null) settings.chooseReciter(id, downloads.ready.where((x) => x.surah == r.surah.id && x.reciterId == id).firstOrNull?.moshafId);
          },
        ),
        if (r.moshafs.length > 1) ...[
          const SizedBox(height: 8),
          PickField(
            label: t('recitation'),
            value: r.moshaf.name,
            onTap: () async {
              final id = await pickOne<int>(context, title: t('recitation'), selected: r.moshaf.id, items: [for (final m in r.moshafs) (value: m.id, title: m.name, note: null, group: null)]);
              if (id != null) settings.chooseReciter(r.reciter.id, id);
            },
          ),
        ],
      ],
    );
  }
}
