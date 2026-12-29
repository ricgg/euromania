import 'package:material_ui/material_ui.dart';

/// The look of the app: Eraria's surfaces and type, one blue for what can be touched or is picked, and no outlines.
ThemeData appTheme(Brightness b) {
  final light = b == Brightness.light;
  Color pick(int l, int d) => Color(light ? l : d);
  final ink = pick(0xFF0D1421, 0xFFFFFFFF), grey = pick(0xFF526476, 0xFF94A6BA), page = pick(0xFFECEFF3, 0xFF0D1421), card = pick(0xFFFCFDFE, 0xFF171D2A);
  final raised = pick(0xFFE0E5EC, 0xFF263042), sheet = pick(0xFFF8F9FB, 0xFF1C2433), blue = pick(0xFF2A5DB0, 0xFF8FB3F7), line = pick(0x140D1421, 0x14FFFFFF);
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2A5DB0), brightness: b).copyWith(
    primary: blue, onPrimary: pick(0xFFFFFFFF, 0xFF0D1421), primaryContainer: pick(0xFFDCE7FA, 0xFF1D3257), onPrimaryContainer: pick(0xFF17346B, 0xFFDCE7FA),
    secondaryContainer: raised, onSecondaryContainer: ink, surface: page, onSurface: ink, onSurfaceVariant: grey,
    surfaceContainerLow: sheet, surfaceContainer: card, surfaceContainerHigh: sheet, surfaceContainerHighest: raised, outline: grey, outlineVariant: line, surfaceTint: Colors.transparent,
  );
  TextStyle style(double size, FontWeight w, {double height = 1.4, double track = 0, Color? color}) => TextStyle(fontFamily: 'Manrope', fontSize: size, fontWeight: w, height: height, letterSpacing: track,
    color: color ?? ink, fontVariations: [FontVariation.weight(w.value.toDouble())], fontFeatures: const [FontFeature.tabularFigures()]);
  const bold = FontWeight.w700, half = FontWeight.w600, medium = FontWeight.w500;
  final text = TextTheme(
    displaySmall: style(40, bold, height: 1.1, track: -1), headlineMedium: style(30, bold, height: 1.2, track: -0.6), headlineSmall: style(23, bold, height: 1.25, track: -0.4),
    titleLarge: style(19, bold, height: 1.3, track: -0.2), titleMedium: style(16, bold), titleSmall: style(14, half),
    bodyLarge: style(16, medium), bodyMedium: style(14.5, medium), bodySmall: style(12.5, medium, color: grey),
    labelLarge: style(14.5, half), labelMedium: style(12, half), labelSmall: style(11, medium));
  final button = ButtonStyle(minimumSize: const WidgetStatePropertyAll(Size(48, 48)), padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20)), shape: const WidgetStatePropertyAll(StadiumBorder()),
    textStyle: WidgetStatePropertyAll(text.labelLarge), elevation: const WidgetStatePropertyAll(0));
  // Not an outline one, which would write the label across its edge.
  final field = UnderlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none);
  return ThemeData(
    colorScheme: scheme, scaffoldBackgroundColor: page, fontFamily: 'Manrope', textTheme: text, splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarThemeData(backgroundColor: page, elevation: 0, scrolledUnderElevation: 0, centerTitle: false, titleSpacing: 4, titleTextStyle: text.titleLarge),
    filledButtonTheme: FilledButtonThemeData(style: button),
    // Second to the filled one, told apart by its fill and not by a line around it.
    outlinedButtonTheme: OutlinedButtonThemeData(style: button.copyWith(side: const WidgetStatePropertyAll(BorderSide.none), foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? grey : ink), backgroundColor: WidgetStatePropertyAll(raised))),
    textButtonTheme: TextButtonThemeData(style: button.copyWith(padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)))),
    chipTheme: ChipThemeData(
      side: BorderSide.none, shape: const StadiumBorder(), showCheckmark: false, padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      color: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? blue : raised), iconTheme: IconThemeData(size: 18, color: ink),
      labelStyle: text.titleSmall!.copyWith(color: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? scheme.onPrimary : ink))),
    inputDecorationTheme: InputDecorationThemeData(filled: true, fillColor: card, border: field, enabledBorder: field, disabledBorder: field, focusedBorder: field, focusColor: card, hoverColor: Colors.transparent,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), floatingLabelStyle: WidgetStateTextStyle.resolveWith((s) => text.bodyMedium!.copyWith(color: s.contains(WidgetState.focused) ? blue : grey)), labelStyle: text.bodyMedium!.copyWith(color: grey), hintStyle: text.bodyMedium!.copyWith(color: grey)),
    searchBarTheme: SearchBarThemeData(backgroundColor: WidgetStatePropertyAll(card), elevation: const WidgetStatePropertyAll(0), textStyle: WidgetStatePropertyAll(text.bodyLarge), hintStyle: WidgetStatePropertyAll(text.bodyLarge!.copyWith(color: grey)),
      constraints: const BoxConstraints(minHeight: 50), padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14))),
    dialogTheme: DialogThemeData(backgroundColor: sheet, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)), titleTextStyle: text.titleLarge, contentTextStyle: text.bodyMedium!.copyWith(color: grey)),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: sheet, elevation: 0, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28)))),
    popupMenuTheme: PopupMenuThemeData(color: sheet, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)), textStyle: text.bodyMedium),
    listTileTheme: ListTileThemeData(titleTextStyle: text.titleSmall!.copyWith(fontSize: 15), subtitleTextStyle: text.bodySmall, iconColor: grey),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), contentTextStyle: text.bodyMedium!.copyWith(color: page)),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: blue, linearTrackColor: raised),
    dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1), iconTheme: IconThemeData(color: ink),
  );
}

/// The gap between two cards, between sections, and how round a card is.
const gapS = 10.0, gapL = 28.0, round = 20.0;

/// The name of a tab, at its top.
class PageTitle extends StatelessWidget {
  const PageTitle(this.name, {super.key, this.note});
  final String name;
  final String? note;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(left: 4, bottom: 14), child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, spacing: 12, children: [
    Expanded(child: Semantics(header: true, child: Text(name, style: Theme.of(context).textTheme.headlineMedium))),
    if (note != null) Text(note!, style: Theme.of(context).textTheme.bodySmall),
  ]));
}

/// The name of a section, over its card.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.name, {super.key, this.trailing});
  final String name;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(left: 4, bottom: 8), child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 32), child: Row(children: [
    Expanded(child: Semantics(header: true, child: Text(name, style: Theme.of(context).textTheme.titleLarge))), ?trailing])));
}

/// What explains the card over it.
class Note extends StatelessWidget {
  const Note(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 0), child: Text(text, style: Theme.of(context).textTheme.bodySmall));
}

class Box extends StatelessWidget {
  const Box({super.key, required this.child, this.color, this.onTap, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final Color? color;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Material(color: color ?? Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(round), clipBehavior: Clip.antiAlias,
    child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)));
}

/// Rows that belong together, in one card with hairlines between them.
class Group extends StatelessWidget {
  const Group({super.key, required this.children, this.inset = 16});
  final List<Widget> children;
  final double inset;
  @override
  Widget build(BuildContext context) => Material(color: Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(round), clipBehavior: Clip.antiAlias, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    for (final (i, c) in children.indexed) ...[if (i > 0) Divider(indent: inset), c]]));
}

/// A few choices in one line, with the picked one on a lid that slides.
class Segments<T> extends StatelessWidget {
  const Segments({super.key, required this.options, required this.value, required this.onChanged});
  /// The value, what is written, and what is read aloud.
  final List<(T, String, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme, dark = theme.brightness == Brightness.dark, at = options.indexWhere((o) => o.$1 == value);
    return Container(height: 48, padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: colors.surfaceContainerHighest.withValues(alpha: dark ? 0.6 : 1), borderRadius: BorderRadius.circular(24)), child: Stack(children: [
      AnimatedAlign(alignment: Alignment(options.length < 2 ? 0 : -1 + 2 * at / (options.length - 1), 0), curve: const Cubic(0.2, 0.8, 0.2, 1),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260),
        child: FractionallySizedBox(widthFactor: 1 / options.length, heightFactor: 1, child: DecoratedBox(decoration: BoxDecoration(color: dark ? const Color(0xFF3A465C) : Colors.white, borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Color(0x1F0D1421), blurRadius: 8, offset: Offset(0, 2))])))),
      Row(children: [for (final (v, name, spoken) in options) Expanded(child: Semantics(button: true, selected: v == value, label: spoken, excludeSemantics: true, onTap: () => onChanged(v),
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => onChanged(v), child: Center(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: FittedBox(fit: BoxFit.scaleDown,
          child: Text(name, maxLines: 1, style: theme.textTheme.titleSmall?.copyWith(color: v == value ? colors.onSurface : colors.onSurfaceVariant)))))))) ]),
    ]));
  }
}
