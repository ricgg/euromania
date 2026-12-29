import 'package:material_ui/material_ui.dart';

import 'domain.dart';
import 'screens.dart' show rarityColor, showRarityInfo;
import 'style.dart';

/// What the album shows. Several of a kind can be picked: any of them will do.
class Filters {
  String query = '';
  Scope scope = Scope.all;
  Show show = Show.all;
  Order order = Order.year;
  Set<String> countries = {};

  /// The last year of a design made in several, which is the heading it goes under.
  Set<int> years = {};

  /// In cents.
  Set<int> faces = {};
  Set<Rarity> rarities = {};

  Filters copy() => Filters()..query = query..scope = scope..show = show..order = order..countries = {...countries}..years = {...years}..faces = {...faces}..rarities = {...rarities};
  void take(Filters o) { query = o.query; scope = o.scope; show = o.show; order = o.order; countries = {...o.countries}; years = {...o.years}; faces = {...o.faces}; rarities = {...o.rarities}; }

  /// Those of the panel, which is what its button counts.
  int get picked => [scope != Scope.all, countries.isNotEmpty, years.isNotEmpty, faces.isNotEmpty, rarities.isNotEmpty].where((x) => x).length;

  /// Whether any coin may be hidden. The order hides none, so it does not count and clearing keeps it.
  bool get active => query.isNotEmpty || show != Show.all || picked > 0;
  void clear() { query = ''; show = Show.all; reset(); }
  void reset() { scope = Scope.all; countries = {}; years = {}; faces = {}; rarities = {}; }

  bool passes(Slot x, Map<String, int> owned) => (countries.isEmpty || countries.contains(x.coin.cc)) && (years.isEmpty || years.contains(x.years.last)) && x.inScope(scope) && x.shown(show, owned)
    && (faces.isEmpty || faces.contains(x.coin.face)) && (rarities.isEmpty || rarities.contains(rarity(x.mintage))) && x.matches(query);
}

String scopeName(Scope s) => switch (s) { Scope.all => t('Todas', 'All'), Scope.commemorative => t('Conmemorativas', 'Commemorative'), Scope.ordinary => t('Series', 'Series') };
String showName(Show s, {bool friend = false}) => switch (s) { Show.all => t('Todas', 'All'), Show.owned => friend ? t('Tiene', 'Owned') : t('Tengo', 'Owned'), Show.missing => friend ? t('Le faltan', 'Missing') : t('Me faltan', 'Missing'), Show.repeated => t('Repetidas', 'Spares') };
String orderName(Order o) => o == Order.year ? t('Más recientes primero', 'Newest first') : t('Más raras primero', 'Rarest first');

/// Next to the search box, with how many filters are on.
class FilterButton extends StatelessWidget {
  const FilterButton({super.key, required this.count, required this.onPressed});
  final int count;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Badge(isLabelVisible: count > 0, label: Text('$count'), backgroundColor: colors.primary, textColor: colors.onPrimary, offset: const Offset(-2, 0),
      child: IconButton(tooltip: count == 0 ? t('Filtros', 'Filters') : t('Filtros: $count puestos', 'Filters: $count on'), onPressed: onPressed, icon: const Icon(Icons.tune_rounded),
        style: IconButton.styleFrom(fixedSize: const Size.square(50), backgroundColor: colors.surfaceContainer, foregroundColor: count > 0 ? colors.primary : colors.onSurface)));
  }
}

/// One picked filter, which a touch takes away.
class PickedChip extends StatelessWidget {
  const PickedChip(this.label, this.onRemove, {super.key});
  final String label;
  final VoidCallback onRemove;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(button: true, label: t('Quitar filtro: $label', 'Remove filter: $label'), excludeSemantics: true, onTap: onRemove, child: Material(color: colors.primaryContainer, shape: const StadiumBorder(), clipBehavior: Clip.antiAlias, child: InkWell(onTap: onRemove,
      child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 40), child: Padding(padding: const EdgeInsets.fromLTRB(14, 6, 10, 6), child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
        Text(label, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: colors.onPrimaryContainer)), Icon(Icons.close_rounded, size: 18, color: colors.onPrimaryContainer)]))))));
  }
}

/// The whole of the filters in one panel, as in Eraria. Nothing changes until its button is pressed, which says how many coins there will be.
/// Gives back what was picked, or null.
Future<Filters?> showFilters(BuildContext context, {required Filters now, required List<Slot> slots, required Map<String, int> owned, required Scope visible}) => showModalBottomSheet<Filters>(
  context: context, isScrollControlled: true, useSafeArea: true, backgroundColor: Theme.of(context).colorScheme.surface, builder: (_) => FractionallySizedBox(heightFactor: 0.97, child: _Panel(now.copy(), slots, owned, visible)));

class _Panel extends StatefulWidget {
  const _Panel(this.f, this.slots, this.owned, this.visible);
  final Filters f;
  final List<Slot> slots;
  final Map<String, int> owned;
  final Scope visible;
  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  Filters get f => widget.f;
  late final countries = {for (final x in widget.slots) x.coin.cc}.toList()..sort((a, b) => fold(countryName(a)).compareTo(fold(countryName(b))));
  late final years = {for (final x in widget.slots) x.years.last}.toList()..sort((a, b) => b - a);

  void _toggle<T>(Set<T> s, T v) => setState(() { if (!s.remove(v)) s.add(v); });

  Widget _pill(String label, bool on, VoidCallback tap, {Color? dot, bool wide = false}) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(button: true, selected: on, label: label, excludeSemantics: true, onTap: tap, child: Material(color: on ? colors.primary : colors.surfaceContainer, shape: const StadiumBorder(), clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: tap, child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 44), child: Padding(padding: EdgeInsets.symmetric(horizontal: wide ? 4 : 16, vertical: 8),
        child: Row(mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, spacing: 8, children: [
          if (dot != null) Container(width: 10, height: 10, decoration: BoxDecoration(color: on ? colors.onPrimary : dot, shape: BoxShape.circle)),
          Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: on ? colors.onPrimary : colors.onSurface)))),
        ]))))));
  }

  Widget _section(String name, Widget child, {Widget? trailing}) => Padding(padding: const EdgeInsets.only(bottom: 26), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [SectionTitle(name, trailing: trailing), child]));

  @override
  Widget build(BuildContext context) {
    final series = widget.visible != Scope.commemorative && f.scope != Scope.commemorative;
    if (!series) f.faces = {};
    final n = widget.slots.where((x) => f.passes(x, widget.owned)).length, text = Theme.of(context).textTheme;
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(8, 8, 8, 4), child: Row(children: [
        IconButton(tooltip: t('Cerrar', 'Close'), onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
        Expanded(child: Text(t('Filtrar monedas', 'Filter coins'), style: text.titleLarge)),
        TextButton(onPressed: f.picked == 0 ? null : () => setState(f.reset), child: Text(t('Quitar todos', 'Clear all'))),
      ])),
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), children: [
        if (widget.visible == Scope.all) _section(t('Tipo', 'Type'), Segments(options: [for (final s in Scope.values) (s, scopeName(s), scopeName(s))], value: f.scope, onChanged: (v) => setState(() => f.scope = v))),
        _section(t('Año', 'Year'), LayoutBuilder(builder: (_, box) {
          final columns = (box.maxWidth / 84).floor().clamp(3, 8), width = (box.maxWidth - 8 * (columns - 1)) / columns;
          return Wrap(spacing: 8, runSpacing: 8, children: [for (final y in years) SizedBox(width: width, child: _pill('$y', f.years.contains(y), () => _toggle(f.years, y), wide: true))]);
        })),
        _section(t('País', 'Country'), Wrap(spacing: 8, runSpacing: 8, children: [for (final c in countries) _pill('${flag(c)}  ${countryName(c)}', f.countries.contains(c), () => _toggle(f.countries, c))])),
        if (series) _section(t('Valor de la moneda', 'Value of the coin'), Wrap(spacing: 8, runSpacing: 8, children: [for (final v in seriesFaces) _pill(faceShort(v), f.faces.contains(v), () => _toggle(f.faces, v))])),
        _section(t('Rareza', 'Rarity'), Wrap(spacing: 8, runSpacing: 8, children: [for (final r in Rarity.values) _pill(rarityName(r), f.rarities.contains(r), () => _toggle(f.rarities, r), dot: rarityColor(r))]),
          trailing: IconButton(tooltip: t('Qué significa la rareza', 'What rarity means'), icon: const Icon(Icons.info_outline_rounded), onPressed: () => showRarityInfo(context))),
        _section(t('Orden', 'Order'), Segments(options: [for (final o in Order.values) (o, orderName(o), orderName(o))], value: f.order, onChanged: (v) => setState(() => f.order = v))),
      ])),
      SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 12), child: SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.pop(context, f),
        child: Text(n == 0 ? t('Ninguna moneda así', 'No coins like that') : n == 1 ? t('Ver 1 moneda', 'Show 1 coin') : t('Ver ${number(n)} monedas', 'Show ${number(n)} coins')))))),
    ]);
  }
}
