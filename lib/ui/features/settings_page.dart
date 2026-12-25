import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/account.dart';
import '../../data/content.dart';
import '../../data/library.dart';
import '../../data/settings.dart';
import '../../domain/quran.dart';
import '../core/icons.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'player_view.dart' show speedLabel;
import 'reading.dart' show MeaningPicker, quranStyle;
import 'reciters.dart' show openLink;
import 'surah.dart' show BackArrow;

const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '1.0.3');

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks, s = context.watch<Settings>(), account = context.watch<Account>(), content = context.watch<Content>();
    final user = account.user;
    Widget section(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(top: 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [Semantics(header: true, child: Text(title, style: context.type.titleLarge)), ...children]),
    );
    Widget choice<T>(String label, T value, List<(T, String)> options, ValueChanged<T> onChanged) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: context.type.bodySmall!.copyWith(color: i.muted)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final (id, name) in options) ChoicePill(label: name, selected: id == value, onTap: () => onChanged(id))]),
      ],
    );
    Widget toggle(String label, bool value, ValueChanged<bool> onChanged, {String? note}) => SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: value,
      onChanged: onChanged,
      title: Text(label, style: context.type.bodyLarge),
      subtitle: note == null ? null : Text(note, style: context.type.bodySmall!.copyWith(color: i.muted)),
    );
    final opening = content.versesNow(fatihah)?.first.text;

    return Scaffold(
      appBar: AppBar(leading: const BackArrow(), title: Text(t('settings'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (account.enabled)
                  Material(
                    color: i.surface,
                    borderRadius: BorderRadius.circular(16),
                    child: ListTile(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      leading: user == null ? Icon(Ph.user, color: i.teal) : Avatar(id: 0, name: user.name.isEmpty ? user.email : user.name, url: user.avatarUrl, size: 44),
                      title: Text(user == null ? t('signIn') : (user.name.isEmpty ? user.email : user.name), style: context.type.titleMedium),
                      subtitle: Text(user == null ? t('signInIntro') : user.email, style: context.type.bodySmall!.copyWith(color: i.muted)),
                      trailing: Icon(Ph.caretRight, size: 18, color: i.muted),
                      onTap: () => context.push('/account'),
                    ),
                  ),
                section(t('appearance'), [
                  choice(t('language'), s.lang, [('ar', 'العربية'), ('eng', 'English')], (x) => s.set({'lang': x})),
                  choice(t('theme'), s.theme.name, [('system', t('themeSystem')), ('light', t('themeLight')), ('dark', t('themeDark'))], (x) => s.set({'theme': x})),
                ]),
                section(t('downloading2'), [
                  toggle(t('wifiOnly'), s.wifiOnly, (x) => s.set({'wifiOnly': x})),
                  toggle(t('keepText'), s.keepText, (x) => s.set({'keepText': x}), note: '${t('keepTextBody')}\n${t('textKept', {'n': content.textsKept})}'),
                ]),
                section(t('reading'), [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(t('textSize'), style: context.type.bodySmall!.copyWith(color: i.muted)),
                      Slider(
                        min: Settings.minSize.toDouble(),
                        max: Settings.maxSize.toDouble(),
                        divisions: (Settings.maxSize - Settings.minSize) ~/ Settings.sizeStep,
                        value: s.verseSize,
                        semanticFormatterCallback: (v) => t.number(v),
                        onChanged: (v) => s.set({'verseSize': v.round()}),
                      ),
                      if (opening != null) Text(opening, textAlign: TextAlign.center, textDirection: TextDirection.rtl, locale: const Locale('ar'), style: quranStyle(context, s.verseSize)),
                    ],
                  ),
                  choice(t('layout'), s.layout, [('verses', t('layoutVerses')), ('pages', t('layoutPages'))], (x) => s.set({'layout': x})),
                  const MeaningPicker(showLabel: true),
                ]),
                section(t('listening'), [
                  choice(t('speed'), s.rate, [for (final r in speeds) (r, speedLabel(t, r))], (x) => s.set({'rate': x})),
                  toggle(t('autoplay'), s.autoplay, (x) => s.set({'autoplay': x})),
                ]),
                section(t('yourData'), [
                  Row(
                    children: [
                      Expanded(child: Text(t('clearHistory'), style: context.type.bodyLarge)),
                      const SizedBox(width: 12),
                      PillButton(
                        label: t('clear'),
                        look: Look.quiet,
                        onPressed: () async {
                          final library = context.read<Library>();
                          if (!await confirm(context, title: '${t('clearHistory')}${t.arabic ? '؟' : '?'}', body: t('clearHistoryBody'), action: t('clear'), danger: true)) return;
                          library.clearHistory();
                          s.set({'lastRead': null});
                          if (context.mounted) toast(context, t('cleared'));
                        },
                      ),
                    ],
                  ),
                ]),
                section(t('about'), [
                  Text(t('credits'), style: context.type.bodyMedium),
                  Text(t('photoCredits'), style: context.type.bodyMedium),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      PillButton(label: t('privacy'), look: Look.quiet, onPressed: () => openLink(context, content.api.config.privacy)),
                      PillButton(label: t('licences'), look: Look.quiet, onPressed: () => showLicensePage(context: context, applicationName: t.arabic ? 'قرآني' : 'Qurani', applicationVersion: appVersion)),
                    ],
                  ),
                  Text(t('version', {'v': appVersion}), style: context.type.bodySmall!.copyWith(color: i.muted)),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
