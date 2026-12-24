import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'data/account.dart';
import 'data/api.dart';
import 'data/audio_output.dart';
import 'data/cloud.dart';
import 'data/content.dart';
import 'data/downloader.dart';
import 'data/downloads.dart';
import 'data/library.dart';
import 'data/network.dart';
import 'data/player.dart';
import 'data/settings.dart';
import 'data/store.dart';
import 'ui/core/strings.dart';
import 'ui/core/theme.dart';
import 'ui/features/account_page.dart';
import 'ui/features/downloads_page.dart';
import 'ui/features/home.dart';
import 'ui/features/library_page.dart';
import 'ui/features/live.dart';
import 'ui/features/plan.dart';
import 'ui/features/reciters.dart';
import 'ui/features/search.dart';
import 'ui/features/settings_page.dart';
import 'ui/features/shell.dart';
import 'ui/features/surah.dart';
import 'ui/features/surahs.dart';

/// Everything behind the screens, put together once.
class Services {
  Services({required this.store, required Api api, required Downloader downloader, required AudioOutput output, required this.network, required String deviceLanguage, Cloud? cloud, MediaControls? controls})
    : settings = Settings(store, deviceLanguage: deviceLanguage),
      content = Content(api, store),
      _downloader = downloader {
    library = Library(store, () => settings.forAccount);
    downloads = Downloads(store: store, downloader: downloader, content: content, settings: settings, network: network);
    player = Player(output: output, controls: controls, downloads: downloads, content: content, library: library, settings: settings, network: network);
    account = Account(cloud: cloud, library: library, settings: settings, network: network, store: store);
    content.open();
    downloads.open();
  }

  final Store store;
  final Settings settings;
  final Content content;
  final Network network;
  final Downloader _downloader;
  late final Library library;
  late final Downloads downloads;
  late final Player player;
  late final Account account;

  /// What needs a connection or takes a moment. The screens are already there.
  void start() {
    _lang = settings.lang;
    _keep = settings.keepText;
    account.start();
    network.addListener(_onNetwork);
    settings.addListener(_onSettings);
    _tellWords();
    unawaited(downloads.start());
    unawaited(_fetch());
  }

  Future<void> _fetch() async {
    await content.refresh();
    await _keepText();
  }

  /// The text is small, but on mobile data it waits for a surah to be opened.
  Future<void> _keepText() async {
    if (settings.keepText && network.online && network.wifi && content.hasLists) await content.keepAllText();
  }

  void _onNetwork() {
    if (network.online) unawaited(_fetch());
  }

  String? _lang;
  bool? _keep;
  void _onSettings() {
    if (settings.lang != _lang) {
      _lang = settings.lang;
      _tellWords();
    }
    if (settings.keepText != _keep) {
      _keep = settings.keepText;
      if (settings.keepText) unawaited(_keepText());
    }
  }

  void _tellWords() {
    final t = Words(settings.lang);
    _downloader.setWords((
      running: t('notifyRunning'),
      progress: t('notifyProgress', {'a': '{numFinished}', 'b': '{numTotal}'}),
      done: t('notifyDone'),
      doneBody: t('notifyDoneBody', {'n': '{numFinished}'}),
      failed: t('notifyFailed'),
      failedBody: t('notifyFailedBody'),
    ));
  }

  void onLifecycle(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      player.savePlace();
      account.leaving();
    } else if (state == AppLifecycleState.resumed) {
      account.resumed();
      unawaited(content.refresh());
    }
  }

  void dispose() {
    network.removeListener(_onNetwork);
    settings.removeListener(_onSettings);
    account.dispose();
    player.dispose();
    downloads.dispose();
    library.dispose();
    content.dispose();
    settings.dispose();
    network.dispose();
  }
}

GoRouter buildRouter({String start = '/'}) {
  final inner = GlobalKey<NavigatorState>();
  GoRoute page(String path, Widget Function(GoRouterState) build) => GoRoute(path: path, builder: (_, s) => build(s));
  StatefulShellBranch tab(String path, Widget child) => StatefulShellBranch(routes: [GoRoute(path: path, builder: (_, _) => TabPage(child: child))]);
  return GoRouter(
    initialLocation: start,
    routes: [
      ShellRoute(
        navigatorKey: inner,
        builder: (_, state, child) => Frame(location: state.uri.path, child: child),
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, _, shell) => shell,
            branches: [
              tab('/', const HomePage()),
              tab('/surahs', const SurahsPage()),
              tab('/reciters', const RecitersPage()),
              tab('/library', const LibraryPage()),
              tab('/downloads', const DownloadsPage()),
            ],
          ),
          page('/surah/:id', (s) {
            final id = int.tryParse(s.pathParameters['id']!) ?? 0;
            return SurahPage(
              key: ValueKey(s.uri.toString()),
              id: id,
              verse: int.tryParse(s.uri.queryParameters['v'] ?? ''),
              page: int.tryParse(s.uri.queryParameters['p'] ?? ''),
              tab: s.uri.queryParameters['tab'] == 'memorize' ? SurahTab.memorize : SurahTab.text,
            );
          }),
          page('/reciter/:id', (s) => ReciterPage(id: int.tryParse(s.pathParameters['id']!) ?? 0)),
          page('/live', (_) => const LivePage()),
          page('/plan', (_) => const PlanPage()),
          page('/settings', (_) => const SettingsPage()),
          page('/account', (_) => const AccountPage()),
          page('/search', (_) => const SearchPage()),
        ],
      ),
    ],
  );
}

class QuraniApp extends StatefulWidget {
  const QuraniApp({super.key, required this.services, this.start = '/'});
  final Services services;
  final String start;
  @override
  State<QuraniApp> createState() => _QuraniAppState();
}

class _QuraniAppState extends State<QuraniApp> {
  late final _router = buildRouter(start: widget.start);
  late final _life = AppLifecycleListener(onStateChange: widget.services.onLifecycle);

  @override
  void initState() {
    super.initState();
    _life; // starts listening
  }

  @override
  void dispose() {
    _life.dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.services;
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: s.settings),
        ChangeNotifierProvider.value(value: s.content),
        ChangeNotifierProvider.value(value: s.network),
        ChangeNotifierProvider.value(value: s.library),
        ChangeNotifierProvider.value(value: s.downloads),
        ChangeNotifierProvider.value(value: s.player),
        ChangeNotifierProvider.value(value: s.account),
      ],
      child: Builder(
        builder: (context) {
          final settings = context.watch<Settings>();
          return MaterialApp.router(
            title: settings.isArabic ? 'قرآني' : 'Qurani',
            debugShowCheckedModeBanner: false,
            routerConfig: _router,
            theme: buildTheme(Brightness.light),
            darkTheme: buildTheme(Brightness.dark),
            themeMode: settings.theme,
            locale: settings.locale,
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
          );
        },
      ),
    );
  }
}
