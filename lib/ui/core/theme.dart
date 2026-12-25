import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The site's colours: the three inks of the logo (gold, vermilion, teal) on lapis.
@immutable
class Inks extends ThemeExtension<Inks> {
  const Inks({
    required this.ground,
    required this.surface,
    required this.sunken,
    required this.ink,
    required this.muted,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.teal,
    required this.gold,
    required this.mark,
    required this.word,
    required this.danger,
  });

  final Color ground, surface, sunken, ink, muted, line, accent, onAccent, teal, gold, mark, word, danger;

  // The lapis panel looks the same in both themes.
  static const lapis = Color(0xff0f3a68);
  static const lapisDeep = Color(0xff0a2a4e);
  static const leaf = Color(0xffffb000);
  static const sky = Color(0xffc5dbef);
  static const makki = Color(0xff3fb4c2);

  static const light = Inks(
    ground: Color(0xfff2f6f9),
    surface: Color(0xffffffff),
    sunken: Color(0xffe4ecf2),
    ink: Color(0xff0d2137),
    muted: Color(0xff4d6178),
    line: Color(0xffcfdbe5),
    accent: Color(0xff14508c),
    onAccent: Color(0xffffffff),
    teal: Color(0xff00707f),
    gold: Color(0xff8a5c00),
    mark: Color(0xffffe3a1),
    word: Color(0xffad3108),
    danger: Color(0xffb3370b),
  );

  static const dark = Inks(
    ground: Color(0xff0a1829),
    surface: Color(0xff12253b),
    sunken: Color(0xff1a324d),
    ink: Color(0xffe8eff6),
    muted: Color(0xffa3b6ca),
    line: Color(0xff26415e),
    accent: Color(0xffffbf33),
    onAccent: Color(0xff0a1829),
    teal: Color(0xff4cc3d1),
    gold: Color(0xffffc64d),
    mark: Color(0xff4a3a10),
    word: Color(0xffffc64d),
    danger: Color(0xffff8a5c),
  );

  @override
  Inks copyWith() => this;
  @override
  Inks lerp(Inks? other, double t) => other == null || t < 0.5 ? this : other;
}

abstract final class Fonts {
  static const text = 'Alexandria';
  static const display = 'Reem Kufi';
  static const quran = 'Amiri Quran';
}

ThemeData buildTheme(Brightness brightness) {
  final i = brightness == Brightness.dark ? Inks.dark : Inks.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: i.accent,
    onPrimary: i.onAccent,
    secondary: i.teal,
    onSecondary: i.ground,
    error: i.danger,
    onError: i.ground,
    surface: i.surface,
    onSurface: i.ink,
    onSurfaceVariant: i.muted,
    outline: i.line,
    outlineVariant: i.line,
    surfaceContainerHighest: i.sunken,
  );
  const base = TextStyle(fontFamily: Fonts.text, height: 1.45);
  final text = TextTheme(
    displaySmall: const TextStyle(fontFamily: Fonts.display, fontWeight: FontWeight.w600, fontSize: 32, wordSpacing: 3.8, height: 1.25),
    headlineMedium: const TextStyle(fontFamily: Fonts.display, fontWeight: FontWeight.w600, fontSize: 28, wordSpacing: 3.4, height: 1.25),
    headlineSmall: const TextStyle(fontFamily: Fonts.display, fontWeight: FontWeight.w600, fontSize: 24, wordSpacing: 2.9, height: 1.3),
    titleLarge: const TextStyle(fontFamily: Fonts.display, fontWeight: FontWeight.w600, fontSize: 20, wordSpacing: 2.4, height: 1.3),
    titleMedium: base.copyWith(fontSize: 16, fontWeight: FontWeight.w500),
    bodyLarge: base.copyWith(fontSize: 16),
    bodyMedium: base.copyWith(fontSize: 15),
    bodySmall: base.copyWith(fontSize: 13),
    labelLarge: base.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
    labelMedium: base.copyWith(fontSize: 12),
    labelSmall: base.copyWith(fontSize: 11),
  ).apply(bodyColor: i.ink, displayColor: i.ink);
  final rounded = OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: i.line));
  return ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    extensions: [i],
    fontFamily: Fonts.text,
    textTheme: text,
    scaffoldBackgroundColor: i.ground,
    canvasColor: i.ground,
    splashFactory: InkSparkle.splashFactory,
    dividerTheme: DividerThemeData(color: i.line, space: 1, thickness: 1),
    iconTheme: IconThemeData(color: i.ink, size: 22),
    appBarTheme: AppBarTheme(
      backgroundColor: i.ground,
      foregroundColor: i.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleLarge,
      systemOverlayStyle: overlay(brightness, bottom: brightness),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: i.surface,
      modalBackgroundColor: i.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: i.line,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    ),
    dialogTheme: DialogThemeData(backgroundColor: i.surface, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: i.ink,
      contentTextStyle: text.bodyMedium!.copyWith(color: i.ground),
      behavior: SnackBarBehavior.floating,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 92), // above the tabs
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: i.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      hintStyle: text.bodyLarge!.copyWith(color: i.muted),
      border: rounded,
      enabledBorder: rounded,
      focusedBorder: rounded.copyWith(borderSide: BorderSide(color: i.accent, width: 2)),
      errorBorder: rounded.copyWith(borderSide: BorderSide(color: i.danger)),
      focusedErrorBorder: rounded.copyWith(borderSide: BorderSide(color: i.danger, width: 2)),
      errorStyle: text.bodySmall!.copyWith(color: i.danger),
      errorMaxLines: 4,
      helperStyle: text.bodySmall!.copyWith(color: i.muted),
      helperMaxLines: 4,
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: i.accent,
      inactiveTrackColor: i.line,
      thumbColor: i.accent,
      overlayColor: i.accent.withValues(alpha: 0.12),
      trackHeight: 4,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStatePropertyAll(i.surface),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? i.accent : i.muted),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: i.accent, linearTrackColor: i.line, circularTrackColor: Colors.transparent),
  );
}

/// How the phone's own bars look over the app: clear, with dark or light signs to suit what is
/// under them. [top] is what the page has behind the status bar, [bottom] behind the buttons or line
/// at the bottom.
SystemUiOverlayStyle overlay(Brightness top, {required Brightness bottom}) => (top == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
  statusBarColor: Colors.transparent,
  systemStatusBarContrastEnforced: false,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarDividerColor: Colors.transparent,
  systemNavigationBarContrastEnforced: false,
  systemNavigationBarIconBrightness: bottom == Brightness.dark ? Brightness.light : Brightness.dark,
);

extension InksOf on BuildContext {
  Inks get inks => Theme.of(this).extension<Inks>()!;
  TextTheme get type => Theme.of(this).textTheme;

  /// Someone asked their phone for less movement.
  bool get calm => MediaQuery.disableAnimationsOf(this);
}
