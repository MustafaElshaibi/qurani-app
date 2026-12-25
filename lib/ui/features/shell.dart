import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/downloads.dart';
import '../../data/settings.dart';
import '../core/icons.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'player_view.dart';

const _tabs = [
  ('/', 'home', Ph.house, Ph.houseFill),
  ('/surahs', 'surahs', Ph.bookOpen, Ph.bookOpenFill),
  ('/reciters', 'reciters', Ph.microphone, Ph.microphoneFill),
  ('/library', 'library', Ph.bookmarks, Ph.bookmarksFill),
  ('/downloads', 'downloads', Ph.downloadSimple, Ph.downloadSimpleFill),
];

/// What stays while pages change: the connection notice, the small player and the tabs.
class Frame extends StatelessWidget {
  const Frame({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    // What stands under the phone's bottom bar. The bar at the top of each page answers for the top.
    value: overlay(Theme.of(context).brightness, bottom: Theme.of(context).brightness),
    child: Scaffold(
      resizeToAvoidBottomInset: false,
      // With the phone on its side, the camera and the buttons stand left and right.
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            Expanded(child: child),
            const OfflineStrip(),
            const MiniPlayer(),
            _TabBar(location: location),
          ],
        ),
      ),
    ),
  );
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.location});
  final String location;

  @override
  Widget build(BuildContext context) {
    final t = context.t, i = context.inks;
    final under = context.select<Downloads, int>((d) => d.all.where((x) => x.active).length);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: i.ground,
        border: Border(top: BorderSide(color: i.line)),
      ),
      child: SafeArea(
        top: false,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Row(
            children: [
              for (final (path, label, icon, filled) in _tabs)
                Expanded(
                  child: Semantics(
                    selected: location == path,
                    button: true,
                    child: InkResponse(
                      key: ValueKey('tab$path'),
                      onTap: () => context.go(path),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Badge(
                              isLabelVisible: path == '/downloads' && under > 0,
                              label: Text(t.number(under)),
                              backgroundColor: i.teal,
                              textColor: i.ground,
                              child: Icon(location == path ? filled : icon, color: location == path ? i.accent : i.muted, size: 24),
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              child: Text(
                                t(label),
                                maxLines: 1,
                                style: context.type.labelMedium!.copyWith(color: location == path ? i.accent : i.muted, fontWeight: location == path ? FontWeight.w600 : FontWeight.w400),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The bar above the five tabs: the name, the other language, search and settings.
class TabPage extends StatelessWidget {
  const TabPage({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 16,
        shape: Border(bottom: BorderSide(color: context.inks.line)),
        title: Row(
          children: [
            Image.asset('assets/images/logo.png', width: 36, height: 36, excludeFromSemantics: true),
            const SizedBox(width: 10),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(t.arabic ? 'قرآني' : 'Qurani', style: context.type.headlineSmall),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            key: const ValueKey('language'),
            onPressed: () => context.read<Settings>().set({'lang': t.arabic ? 'eng' : 'ar'}),
            child: Text(t.arabic ? 'English' : 'العربية', style: context.type.labelLarge!.copyWith(fontWeight: FontWeight.w500)),
          ),
          RoundButton(icon: Ph.magnifyingGlass, label: t('search'), onPressed: () => context.push('/search')),
          RoundButton(icon: Ph.gearSix, label: t('settings'), onPressed: () => context.push('/settings')),
          const SizedBox(width: 4),
        ],
      ),
      body: child,
    );
  }
}
