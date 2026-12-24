import 'dart:io';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/content.dart';
import '../../data/network.dart';
import '../../domain/quran.dart';
import 'icons.dart';
import 'strings.dart';
import 'theme.dart';

/// The width text and lists keep on tablets.
const readingWidth = 720.0;

enum Look { primary, quiet, leaf, onLapis, danger }

/// The site's round buttons.
class PillButton extends StatelessWidget {
  const PillButton({super.key, required this.label, this.icon, this.onPressed, this.look = Look.primary, this.busy = false});
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Look look;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final i = context.inks;
    final (back, front) = switch (look) {
      Look.primary => (i.accent, i.onAccent),
      Look.quiet => (i.sunken, i.ink),
      Look.leaf => (Inks.leaf, Inks.lapisDeep),
      Look.onLapis => (Colors.transparent, Colors.white),
      Look.danger => (i.danger, i.ground),
    };
    return FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: back,
        foregroundColor: front,
        disabledBackgroundColor: back.withValues(alpha: back.a * 0.5),
        disabledForegroundColor: front.withValues(alpha: 0.6),
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        textStyle: context.type.labelLarge,
        side: look == Look.onLapis ? BorderSide(color: Inks.sky.withValues(alpha: 0.4)) : null,
        shape: const StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 18, color: onPressed == null || busy ? front.withValues(alpha: 0.6) : front), const SizedBox(width: 8)],
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}

/// A round button with only a picture. [label] is what a screen reader says.
class RoundButton extends StatelessWidget {
  const RoundButton({super.key, required this.icon, required this.label, required this.onPressed, this.color, this.size = 22, this.selected});
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final Color? color;
  final double size;
  final bool? selected;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: IconButton(
      icon: Icon(icon, size: size),
      color: color ?? context.inks.ink,
      disabledColor: (color ?? context.inks.ink).withValues(alpha: 0.35),
      tooltip: label,
      onPressed: onPressed,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    ),
  );
}

/// One of several choices.
class ChoicePill extends StatelessWidget {
  const ChoicePill({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final i = context.inks;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? i.accent : i.sunken,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(label, style: context.type.labelLarge!.copyWith(fontWeight: FontWeight.w500, color: selected ? i.onAccent : i.ink)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The eight-pointed star that marks sections in a printed mushaf, holding a number.
class Medallion extends StatelessWidget {
  const Medallion(this.n, {super.key, this.size = 44, this.active = false, this.color});
  final int n;
  final double size;
  final bool active;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? context.inks.gold;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedRotation(
            turns: active ? 1 / 8 : 0,
            duration: context.calm ? Duration.zero : const Duration(milliseconds: 700),
            curve: Curves.easeOut,
            child: CustomPaint(size: Size.square(size), painter: _StarPainter(color)),
          ),
          Text(
            context.t.number(n),
            textScaler: TextScaler.noScaling,
            style: TextStyle(fontFamily: Fonts.text, fontWeight: FontWeight.w500, fontSize: size * (n > 99 ? 0.27 : 0.32), height: 1, color: color),
          ),
        ],
      ),
    );
  }
}

void _star(Canvas canvas, Offset center, double half, double angle, Paint paint) {
  for (final turn in [0.0, pi / 4]) {
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(angle + turn)
      ..drawRect(Rect.fromCircle(center: Offset.zero, radius: half), paint)
      ..restore();
  }
}

class _StarPainter extends CustomPainter {
  const _StarPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) => _star(
    canvas,
    size.center(Offset.zero),
    size.width * 15 / 48,
    0,
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 1.5 / 48,
  );
  @override
  bool shouldRepaint(_StarPainter old) => old.color != color;
}

/// The same star, repeated into a frame. It turns only while the recitation plays.
class StarRing extends StatefulWidget {
  const StarRing({super.key, required this.turning, required this.child, required this.size});
  final bool turning;
  final Widget child;
  final double size;
  @override
  State<StarRing> createState() => _StarRingState();
}

class _StarRingState extends State<StarRing> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: const Duration(seconds: 90));

  void _update() => widget.turning && !context.calm ? _turn.repeat() : _turn.stop();
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(StarRing old) {
    super.didUpdateWidget(old);
    _update();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        RotationTransition(
          turns: _turn,
          child: RepaintBoundary(child: CustomPaint(size: Size.square(widget.size), painter: _RingPainter(context.inks.gold))),
        ),
        widget.child,
      ],
    ),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    for (var k = 0; k < 4; k++) {
      _star(
        canvas,
        size.center(Offset.zero),
        size.width * 0.35,
        k * pi / 16,
        Paint()
          ..color = color.withValues(alpha: k.isOdd ? 0.4 : 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.color != color;
}

/// A photo of the reciter, or a star with the first letter of the name when there is none.
class Avatar extends StatefulWidget {
  const Avatar({super.key, required this.id, required this.name, this.size = 48, this.url});
  final int id;
  final String name;
  final double size;

  /// Shows this picture instead of the reciter's, for a member's own photo.
  final String? url;
  @override
  State<Avatar> createState() => _AvatarState();
}

class _AvatarState extends State<Avatar> {
  static const _backs = [Color(0xff0f3a68), Color(0xff0b5563), Color(0xff1f5b45), Color(0xff6d2c1b), Color(0xff3a3270), Color(0xff7a4a06)];
  Photo? _photo;
  File? _file;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look();
  }

  @override
  void didUpdateWidget(Avatar old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) _look();
  }

  void _look() {
    if (widget.url != null) return;
    final content = context.watch<Content>();
    final photo = content.photoOf(widget.id);
    if (photo == _photo && _file != null) return;
    _photo = photo;
    _file = photo == null ? null : content.photoFile(photo);
    if (photo != null && _file == null) {
      content.fetchPhoto(photo).then((f) {
        if (mounted && f != null && photo == _photo) setState(() => _file = f);
      });
    }
  }

  static String letterOf(String name) {
    final n = name.trim().replaceFirst(RegExp(r'^(ال|شيخ |al[- ]|shaik |sheikh )', caseSensitive: false), '');
    return n.isEmpty ? '' : n.characters.first.toUpperCase();
  }

  Alignment get _focus {
    final m = RegExp(r'^(\d+)% (\d+)%$').firstMatch(_photo?.focus ?? '');
    return m == null ? const Alignment(0, -0.6) : Alignment(int.parse(m[1]!) / 50 - 1, int.parse(m[2]!) / 50 - 1);
  }

  @override
  Widget build(BuildContext context) {
    final px = (widget.size * MediaQuery.devicePixelRatioOf(context)).round();
    return ExcludeSemantics(
      child: ClipOval(
        child: SizedBox.square(
          dimension: widget.size,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(
                color: _backs[widget.id.abs() % _backs.length],
                child: CustomPaint(
                  painter: _StarPainter(const Color(0xffffc64d).withValues(alpha: 0.55)),
                  child: Center(
                    child: Text(
                      letterOf(widget.name),
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(fontFamily: Fonts.display, fontWeight: FontWeight.w600, fontSize: widget.size * 0.34, height: 1.1, color: Colors.white),
                    ),
                  ),
                ),
              ),
              if (widget.url != null)
                Image.network(widget.url!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox())
              else if (_file != null)
                Image.file(_file!, fit: BoxFit.cover, alignment: _focus, cacheWidth: px * 2, errorBuilder: (_, _, _) => const SizedBox()),
            ],
          ),
        ),
      ),
    );
  }
}

/// Something to say instead of a list.
class Message extends StatelessWidget {
  const Message({super.key, this.title, required this.text, this.icon, this.action});
  final String? title;
  final String text;
  final IconData? icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 40, color: context.inks.teal), const SizedBox(height: 16)],
            if (title != null) ...[Text(title!, style: context.type.headlineSmall, textAlign: TextAlign.center), const SizedBox(height: 8)],
            Text(text, style: context.type.bodyLarge!.copyWith(color: context.inks.muted), textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    ),
  );
}

class LoadError extends StatelessWidget {
  const LoadError({super.key, required this.onRetry, this.text});
  final VoidCallback onRetry;
  final String? text;
  @override
  Widget build(BuildContext context) => Message(
    icon: Ph.wifiSlash,
    text: text ?? context.t('dataError'),
    action: PillButton(label: context.t('retry'), icon: Ph.arrowClockwise, onPressed: onRetry),
  );
}

/// What a list looks like before it is there.
class Skeleton extends StatelessWidget {
  const Skeleton({super.key, this.count = 6, this.height = 64});
  final int count;
  final double height;
  @override
  Widget build(BuildContext context) => Semantics(
    label: context.t('loading'),
    child: Column(
      children: [
        for (var n = 0; n < count; n++)
          Container(height: height, margin: const EdgeInsets.only(bottom: 8), decoration: BoxDecoration(color: context.inks.sunken, borderRadius: BorderRadius.circular(12))),
      ],
    ),
  );
}

/// Says that there is no connection, for as long as there is none.
class OfflineStrip extends StatelessWidget {
  const OfflineStrip({super.key});
  @override
  Widget build(BuildContext context) {
    final offline = !context.select<Network, bool>((n) => n.online);
    return AnimatedSize(
      duration: context.calm ? Duration.zero : const Duration(milliseconds: 250),
      child: !offline
          ? const SizedBox(width: double.infinity)
          : Semantics(
              liveRegion: true,
              child: Container(
                width: double.infinity,
                color: context.inks.sunken,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    Icon(Ph.wifiSlash, size: 18, color: context.inks.muted),
                    const SizedBox(width: 10),
                    Expanded(child: Text(context.t('offlineNow'), style: context.type.bodySmall)),
                  ],
                ),
              ),
            ),
    );
  }
}

/// Keeps a page's content at a readable width on tablets.
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.width = readingWidth, this.padding = const EdgeInsets.symmetric(horizontal: 16)});
  final Widget child;
  final double width;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Center(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: SizedBox(width: double.infinity, child: Padding(padding: padding, child: child)),
    ),
  );
}

class SearchField extends StatefulWidget {
  const SearchField({super.key, required this.hint, required this.onChanged, this.autofocus = false, this.value = ''});
  final String hint;
  final ValueChanged<String> onChanged;
  final bool autofocus;
  final String value;
  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  late final _text = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(SearchField old) {
    super.didUpdateWidget(old);
    if (widget.value.isEmpty && old.value.isNotEmpty && _text.text.isNotEmpty) _text.clear();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shape = OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide(color: context.inks.line));
    return ValueListenableBuilder(
      valueListenable: _text,
      builder: (context, value, _) => TextField(
        controller: _text,
        autofocus: widget.autofocus,
        onChanged: widget.onChanged,
        textInputAction: TextInputAction.search,
        style: context.type.bodyLarge,
        decoration: InputDecoration(
          hintText: widget.hint,
          hintMaxLines: 1,
          prefixIcon: Icon(Ph.magnifyingGlass, color: context.inks.muted, size: 20),
          suffixIcon: value.text.isEmpty
              ? null
              : RoundButton(
                  icon: Ph.x,
                  label: context.t('clear'),
                  size: 18,
                  color: context.inks.muted,
                  onPressed: () {
                    _text.clear();
                    widget.onChanged('');
                  },
                ),
          border: shape,
          enabledBorder: shape,
          focusedBorder: shape.copyWith(borderSide: BorderSide(color: context.inks.accent, width: 2)),
        ),
      ),
    );
  }
}

/// A round field that opens a list to choose from.
class PickField extends StatelessWidget {
  const PickField({super.key, required this.label, required this.value, required this.onTap, this.showLabel = false});
  final String label;
  final String value;
  final VoidCallback? onTap;
  final bool showLabel;
  @override
  Widget build(BuildContext context) {
    final i = context.inks;
    final field = Material(
      color: i.surface,
      shape: StadiumBorder(side: BorderSide(color: i.line)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 18, end: 14),
            child: Row(
              children: [
                Expanded(child: Text(value, style: context.type.bodyLarge, maxLines: 1, overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 8),
                Icon(Ph.caretDown, size: 16, color: i.muted),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      label: '$label: $value',
      excludeSemantics: true,
      onTap: onTap,
      child: !showLabel
          ? field
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(label, style: context.type.bodySmall!.copyWith(color: i.muted))),
                field,
              ],
            ),
    );
  }
}

typedef PickItem<T> = ({T value, String title, String? note, String? group});

/// A list to choose one thing from, with a search field when it is long.
Future<T?> pickOne<T>(BuildContext context, {required String title, required List<PickItem<T>> items, T? selected}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _PickList<T>(title: title, items: items, selected: selected),
);

class _PickList<T> extends StatefulWidget {
  const _PickList({required this.title, required this.items, required this.selected});
  final String title;
  final List<PickItem<T>> items;
  final T? selected;
  @override
  State<_PickList<T>> createState() => _PickListState<T>();
}

class _PickListState<T> extends State<_PickList<T>> {
  String _query = '';
  static const _rowHeight = 56.0;
  late final _scroll = ScrollController(
    initialScrollOffset: max(0, (widget.items.indexWhere((x) => x.value == widget.selected) - 2) * _rowHeight),
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i = context.inks;
    final long = widget.items.length > 12;
    final shown = [for (final x in widget.items) if (matches(_query, [x.title, x.group])) x];
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), child: Text(widget.title, style: context.type.titleLarge)),
            if (long) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: SearchField(hint: context.t('search'), onChanged: (q) => setState(() => _query = q))),
            Flexible(
              child: ListView.builder(
                controller: _scroll,
                shrinkWrap: !long,
                padding: EdgeInsets.only(bottom: 16 + MediaQuery.paddingOf(context).bottom),
                itemCount: shown.length,
                itemBuilder: (context, n) {
                  final x = shown[n];
                  final on = x.value == widget.selected;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (x.group != null && (n == 0 || shown[n - 1].group != x.group))
                        Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 4), child: Text(x.group!, style: context.type.bodySmall!.copyWith(color: i.muted))),
                      ListTile(
                        minTileHeight: _rowHeight,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                        title: Text(x.title, style: context.type.bodyLarge!.copyWith(color: on ? i.accent : i.ink, fontWeight: on ? FontWeight.w600 : null)),
                        subtitle: x.note == null ? null : Text(x.note!, style: context.type.bodySmall!.copyWith(color: i.muted)),
                        trailing: on ? Icon(Ph.check, color: i.accent, size: 20) : null,
                        selected: on,
                        onTap: () => Navigator.pop(context, x.value),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool> confirm(BuildContext context, {required String title, required String body, required String action, bool danger = false}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title, style: context.type.titleLarge),
        content: Text(body, style: context.type.bodyMedium!.copyWith(color: context.inks.muted)),
        actions: [
          PillButton(label: context.t('cancel'), look: Look.quiet, onPressed: () => Navigator.pop(context, false)),
          PillButton(label: action, look: danger ? Look.danger : Look.primary, onPressed: () => Navigator.pop(context, true)),
        ],
        actionsOverflowButtonSpacing: 8,
      ),
    ) ??
    false;

Future<String?> askName(BuildContext context, {required String title, required String action, String initial = ''}) => showDialog<String>(
  context: context,
  builder: (_) => _NameDialog(title: title, action: action, initial: initial),
);

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.action, required this.initial});
  final String title, action, initial;
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _text = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final name = _text.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title, style: context.type.titleLarge),
    content: TextField(
      controller: _text,
      autofocus: true,
      maxLength: 60,
      textCapitalization: TextCapitalization.sentences,
      onSubmitted: (_) => _save(),
      decoration: InputDecoration(labelText: context.t('libraryName'), counterText: ''),
    ),
    actions: [
      PillButton(label: context.t('cancel'), look: Look.quiet, onPressed: () => Navigator.pop(context)),
      PillButton(label: widget.action, onPressed: _save),
    ],
  );
}

void toast(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 3)));
