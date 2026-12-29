import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'coin_art.dart';
import 'domain.dart';
import 'prices.dart';
import 'store.dart';

const _green = Color(0xFF1F7A4D);

class Filters {
  String query = '';
  Scope scope = Scope.all;
  Show show = Show.all;
  Rarity? rarity;
  Order order = Order.year;

  /// Whether any coin may be hidden. The order hides none, so it does not count and clearing keeps it.
  bool get active => query.isNotEmpty || scope != Scope.all || show != Show.all || country != null || year != null || rarity != null;
  void clear() { query = ''; scope = Scope.all; show = Show.all; country = null; year = null; rarity = null; }

  String? country;

  /// The last year of a design made in several, which is the heading it goes under.
  int? year;
}

String scopeName(Scope s) => switch (s) { Scope.all => t('Todas', 'All'), Scope.commemorative => t('Conmemorativas', 'Commemorative'), Scope.ordinary => t('Corrientes', 'Ordinary') };
String showName(Show s, {bool friend = false}) => switch (s) { Show.all => t('Todas', 'All'), Show.owned => friend ? t('Tiene', 'Owned') : t('Tengo', 'Owned'), Show.missing => friend ? t('Le faltan', 'Missing') : t('Me faltan', 'Missing'), Show.repeated => t('Repetidas', 'Repeated') };

Color rarityColor(Rarity r) => switch (r) {
  Rarity.veryRare => const Color(0xFF7B3FA0), Rarity.rare => const Color(0xFFC0392B), Rarity.scarce => const Color(0xFFD9822B),
  Rarity.uncommon => const Color(0xFF2E7DB5), Rarity.common => const Color(0xFF7A8594),
};

Widget _dot(Rarity r) => Container(width: 14, height: 14, decoration: BoxDecoration(color: rarityColor(r), shape: BoxShape.circle));

/// What each class means, with [current] marked.
Future<void> showRarityInfo(BuildContext context, [Rarity? current]) => showModalBottomSheet<void>(
  context: context, showDragHandle: true, isScrollControlled: true,
  builder: (c) => SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    _title(c, t('Rareza por tirada', 'Rarity by mintage')), const SizedBox(height: 4),
    Text(t('Según cuántas monedas se fabricaron:', 'By how many coins were made:')), const SizedBox(height: 8),
    for (final r in Rarity.values) Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: r == current ? Theme.of(c).colorScheme.secondaryContainer : null, borderRadius: BorderRadius.circular(12)),
      child: Row(spacing: 12, children: [_dot(r), Expanded(child: Text(rarityName(r), style: const TextStyle(fontWeight: FontWeight.bold))), Expanded(flex: 2, child: Text(rarityRange(r), textAlign: TextAlign.end))])),
    const SizedBox(height: 8),
    Text(t('Es una clasificación de Euromania, no oficial. Una tirada baja no siempre significa un precio alto: también cuentan el estado y cuánta gente la busca. En las conmemorativas alemanas se usa el total de las cinco cecas.',
      "This is Euromania's own scale, not an official one. A low mintage does not always mean a high price: condition and demand count too. German commemoratives use the total of the five mints."), style: Theme.of(c).textTheme.bodySmall),
  ]))));

class Home extends StatefulWidget {
  const Home(this.store, {super.key});
  final Store store;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;
  final filters = Filters();
  int visit = 0;

  void go(Show show, Scope scope, {String? country, int? year}) => setState(() {
    filters..clear()..country = country..year = year..show = show..scope = scope..order = Order.year;
    visit++; tab = 0;
  });

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    return PopScope(
      canPop: tab == 0,
      onPopInvokedWithResult: (done, _) { if (!done) setState(() => tab = 0); },
      child: Scaffold(
        body: SafeArea(child: ListenableBuilder(listenable: s, builder: (_, _) => IndexedStack(index: tab, children: [
          Explorer(s, filters, key: ValueKey(visit)), CollectionView(s, go), FriendsView(s), SettingsView(s),
        ]))),
        bottomNavigationBar: NavigationBar(selectedIndex: tab, onDestinationSelected: (i) => setState(() => tab = i), destinations: [
          NavigationDestination(icon: const Icon(Icons.search), label: t('Explorar', 'Explore')),
          NavigationDestination(icon: const Icon(Icons.collections_bookmark), label: t('Mi colección', 'Collection')),
          NavigationDestination(icon: const Icon(Icons.group), label: t('Amigos', 'Friends')),
          NavigationDestination(icon: const Icon(Icons.settings), label: t('Ajustes', 'Settings')),
        ]),
      ),
    );
  }
}

/// The album. With a [friend] it shows what they have, read-only.
class Explorer extends StatefulWidget {
  const Explorer(this.store, this.filters, {super.key, this.friend});
  final Store store;
  final Filters filters;
  final Friend? friend;
  @override
  State<Explorer> createState() => _ExplorerState();
}

class _ExplorerState extends State<Explorer> {
  late final search = TextEditingController(text: widget.filters.query);
  final scroll = ScrollController();
  Filters get f => widget.filters;

  @override
  void dispose() { search.dispose(); scroll.dispose(); super.dispose(); }

  void clear() { search.clear(); change(f.clear); }
  void change(VoidCallback edit) { setState(edit); if (scroll.hasClients) scroll.jumpTo(0); }

  Widget choice<T>(String label, bool active, List<(T, String)> options, ValueChanged<T> pick) => MenuAnchor(
    menuChildren: [for (final (v, name) in options) MenuItemButton(onPressed: () => change(() => pick(v)), child: Text(name))],
    builder: (_, menu, _) => FilterChip(
      selected: active, showCheckmark: false, onSelected: (_) => menu.isOpen ? menu.close() : menu.open(),
      label: Row(mainAxisSize: MainAxisSize.min, children: [Text(label), const Icon(Icons.arrow_drop_down, size: 18)])),
  );

  @override
  Widget build(BuildContext context) {
    final s = widget.store, owned = widget.friend?.pieces ?? s.owned, friend = widget.friend != null;
    final countries = {for (final x in s.slots) x.coin.cc}.toList()..sort((a, b) => fold(countryName(a)).compareTo(fold(countryName(b))));
    final list = s.slots.where((x) => (f.country == null || x.coin.cc == f.country) && (f.year == null || x.years.last == f.year) && x.inScope(f.scope) && x.shown(f.show, owned) && (f.rarity == null || rarity(x.mintage) == f.rarity) && x.matches(f.query)).toList();
    final byYear = <int, List<Slot>>{};
    for (final x in list) { (byYear[x.years.last] ??= []).add(x); }
    final order = {for (final (i, c) in countries.indexed) c: i};
    for (final l in byYear.values) {
      final at = {for (final (i, x) in l.indexed) x: i};
      l.sort((a, b) {
        var d = (a.coin.commemorative ? 0 : 1) - (b.coin.commemorative ? 0 : 1);
        if (d == 0) d = order[a.coin.cc]! - order[b.coin.cc]!;
        return d == 0 ? at[a]! - at[b]! : d;
      });
    }
    final years = byYear.keys.toList()..sort((a, b) => b - a);
    // By rarity the years go: one list, the fewest made first and the newest among equals.
    final inYears = [for (final y in years) ...byYear[y]!], place = {for (final (i, x) in inYears.indexed) x: i};
    final sections = f.order == Order.year ? [for (final y in years) ('$y', byYear[y]!)]
      : [(t('Más raras primero', 'Rarest first'), inYears..sort((a, b) { final d = byMintage(a, b); return d != 0 ? d : place[a]! - place[b]!; }))];
    final text = MediaQuery.textScalerOf(context);
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 4), child: SearchBar(
        controller: search, hintText: t('País, año o tema', 'Country, year or subject'), leading: const Icon(Icons.search), elevation: const WidgetStatePropertyAll(0),
        onChanged: (v) => change(() => f.query = v),
        trailing: [if (f.query.isNotEmpty) IconButton(tooltip: t('Borrar', 'Clear'), icon: const Icon(Icons.close), onPressed: () { search.clear(); change(() => f.query = ''); })],
      )),
      Align(alignment: Alignment.centerLeft, child: SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), child: Row(spacing: 8, children: [
        if (f.active) ActionChip(avatar: const Icon(Icons.filter_alt_off), label: Text(t('Borrar filtros', 'Clear filters')), onPressed: clear),
        choice<String?>(f.country == null ? t('País', 'Country') : '${flag(f.country!)} ${countryName(f.country!)}', f.country != null,
          [(null, t('Todos los países', 'All countries')), for (final c in countries) (c, '${flag(c)}  ${countryName(c)}')], (v) => f.country = v),
        choice<int?>(f.year == null ? t('Año', 'Year') : '${f.year}', f.year != null, [(null, t('Todos los años', 'All years')), for (final y in {for (final x in s.slots) x.years.last}.toList()..sort((a, b) => b - a)) (y, '$y')], (v) => f.year = v),
        choice<Show>(f.show == Show.all ? (friend ? t('Tiene / Faltan', 'Owned / Missing') : t('Tengo / Faltan', 'Owned / Missing')) : showName(f.show, friend: friend), f.show != Show.all, [for (final v in Show.values) (v, showName(v, friend: friend))], (v) => f.show = v),
        choice<Scope>(f.scope == Scope.all ? t('Tipo', 'Type') : scopeName(f.scope), f.scope != Scope.all, [for (final v in Scope.values) (v, scopeName(v))], (v) => f.scope = v),
        choice<Rarity?>(f.rarity == null ? t('Rareza', 'Rarity') : rarityName(f.rarity!), f.rarity != null, [(null, t('Todas', 'All')), for (final r in Rarity.values) (r, '${rarityName(r)}  ·  ${rarityRange(r)}')], (v) => f.rarity = v),
        choice<Order>(f.order == Order.year ? t('Orden: año', 'Order: year') : t('Orden: rareza', 'Order: rarity'), f.order != Order.year, [(Order.year, t('Más recientes primero', 'Newest first')), (Order.rarity, t('Más raras primero', 'Rarest first'))], (v) => f.order = v),
        IconButton(tooltip: t('Qué significa la rareza', 'What rarity means'), icon: const Icon(Icons.info_outline), onPressed: () => showRarityInfo(context, f.rarity)),
      ]))),
      Expanded(child: list.isEmpty
        ? Center(child: Padding(padding: const EdgeInsets.all(32), child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
            Text(t('Ninguna moneda con estos filtros', 'No coins match these filters'), textAlign: TextAlign.center),
            FilledButton.tonal(onPressed: clear, child: Text(t('Ver todas las monedas', 'Show all coins')))])))
        : LayoutBuilder(builder: (_, box) {
            const gap = 8.0, side = 12.0;
            final columns = ((box.maxWidth - 2 * side + gap) / (112 + gap)).floor().clamp(2, 12);
            final cell = (box.maxWidth - 2 * side - gap * (columns - 1)) / columns;
            return CustomScrollView(controller: scroll, keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, slivers: [
              for (final (name, items) in sections) ...[
                SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), child: Text('$name  ·  ${number(items.length)}', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)))),
                SliverPadding(padding: const EdgeInsets.symmetric(horizontal: side), sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, mainAxisSpacing: gap, crossAxisSpacing: gap, mainAxisExtent: cell + 8 + text.scale(54)),
                  itemCount: items.length, itemBuilder: (_, i) => _Card(s, items[i], owned, widget.friend))),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ]);
          })),
    ]);
  }
}

class _Card extends StatelessWidget {
  const _Card(this.store, this.slot, this.owned, this.friend);
  final Store store;
  final Slot slot;
  final Map<String, int> owned;
  final Friend? friend;

  @override
  Widget build(BuildContext context) {
    final n = slot.count(owned), c = slot.coin, text = Theme.of(context).textTheme, mint = slot.pieces.length == 1 ? slot.pieces.first.mint : '';
    final photo = friend != null || n == 0 ? null : slot.pieces.map((p) => store.row(p.key)).where((o) => o.quantity > 0 && o.photo != null).firstOrNull?.photo;
    return Semantics(label: n > 0 ? t('Conseguida', 'Owned') : t('Falta', 'Missing'), child: Material(
      color: Theme.of(context).colorScheme.surfaceContainer, clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: n > 0 ? const BorderSide(color: _green, width: 2) : BorderSide.none),
      child: InkWell(
        onTap: () {
          // Otherwise the keyboard comes back with the search box on return, over the tabs.
          FocusManager.instance.primaryFocus?.unfocus();
          Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DetailPage(store, slot, friend)));
        },
        child: Padding(padding: const EdgeInsets.all(8), child: Column(children: [
          Expanded(child: Stack(alignment: Alignment.center, children: [
            photo != null ? CoinPhoto(store.photo(photo)) : CoinArt(c, year: slot.yearLabel),
            if (n > 0) Align(alignment: Alignment.topRight, child: Badge(backgroundColor: _green, textColor: Colors.white, label: Text(n > 1 ? '×$n' : '✓'))),
            if (mint.isNotEmpty) Align(alignment: Alignment.topLeft, child: Badge(backgroundColor: Theme.of(context).colorScheme.primary, textColor: Theme.of(context).colorScheme.onPrimary, label: Text(mint))),
          ])),
          const SizedBox(height: 4),
          Text('${flag(c.cc)} ${countryName(c.cc)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: text.labelMedium?.copyWith(fontWeight: FontWeight.bold, height: 1.2)),
          // Always the height of two lines, so the coins of a row stay level.
          SizedBox(height: MediaQuery.textScalerOf(context).scale(11) * 2.4 + 1, child: Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: text.labelSmall?.copyWith(fontSize: 11, height: 1.2, letterSpacing: 0))),
        ])),
      ),
    ));
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.child, this.color, this.onTap});
  final Widget child;
  final Color? color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(color: color ?? Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(16), clipBehavior: Clip.antiAlias,
    child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.all(14), child: child)));
}

Widget _title(BuildContext c, String s) => Text(s, style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold));
Widget _bar(double v, {double height = 4}) => LinearProgressIndicator(value: v, minHeight: height, borderRadius: BorderRadius.circular(height));

class CollectionView extends StatefulWidget {
  const CollectionView(this.store, this.go, {super.key});
  final Store store;
  final void Function(Show show, Scope scope, {String? country, int? year}) go;
  @override
  State<CollectionView> createState() => _CollectionViewState();
}

class _CollectionViewState extends State<CollectionView> {
  Scope scope = Scope.commemorative;
  bool byYear = false;
  @override
  Widget build(BuildContext context) {
    final owned = widget.store.owned, colors = Theme.of(context).colorScheme;
    final list = widget.store.slots.where((s) => s.inScope(scope)).toList(), total = Progress.of(list, owned);
    final repeated = list.where((s) => s.shown(Show.repeated, owned)).length;
    final groups = <String, List<Slot>>{};
    for (final s in list) { (groups[s.coin.cc] ??= []).add(s); }
    final countries = [for (final g in groups.entries) (g.key, Progress.of(g.value, owned))]
      ..sort((a, b) { final d = b.$2.fraction.compareTo(a.$2.fraction); return d != 0 ? d : fold(countryName(a.$1)).compareTo(fold(countryName(b.$1))); });
    final ofYear = <int, List<Slot>>{};
    for (final s in list) { (ofYear[s.years.last] ??= []).add(s); }
    final years = [for (final g in ofYear.entries) (g.key, Progress.of(g.value, owned))]..sort((a, b) => b.$1 - a.$1);
    Widget line(Widget mark, String? name, Progress p, VoidCallback open) => Padding(padding: const EdgeInsets.only(top: 8), child: _Box(onTap: open, child: Row(spacing: 12, children: [
      mark,
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [if (name != null) Text(name, style: const TextStyle(fontWeight: FontWeight.w600)), _bar(p.fraction)])),
      Text('${p.have}/${p.total}'),
    ])));
    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 8, children: [for (final s in Scope.values) ChoiceChip(label: Text(scopeName(s)), selected: scope == s, showCheckmark: false, onSelected: (_) => setState(() => scope = s))]),
      const SizedBox(height: 8),
      _Box(color: colors.primaryContainer, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${number(total.have)} / ${number(total.total)}', style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 12), _bar(total.fraction, height: 8), const SizedBox(height: 8),
        if (widget.store.prices.isNotEmpty && owned.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(
          t('Valor estimado de toda la colección: ', 'Estimated value of the whole collection: ') + euros(widget.store.worth.total) + (widget.store.worth.without == 0 ? '' : t(' · ${widget.store.worth.without} sin precio o sin estado', ' · ${widget.store.worth.without} without price or grade')))),
        Wrap(spacing: 8, children: [
          ActionChip(label: Text(t('Me faltan ${number(total.total - total.have)}', 'Missing ${number(total.total - total.have)}')), onPressed: () => widget.go(Show.missing, scope)),
          ActionChip(label: Text(t('Repetidas ${number(repeated)}', 'Repeated ${number(repeated)}')), onPressed: () => widget.go(Show.repeated, scope)),
        ]),
      ])),
      const SizedBox(height: 12),
      SegmentedButton<bool>(showSelectedIcon: false, selected: {byYear}, onSelectionChanged: (v) => setState(() => byYear = v.first), segments: [
        ButtonSegment(value: false, icon: const Icon(Icons.flag_outlined), label: Text(t('Por país', 'By country'))),
        ButtonSegment(value: true, icon: const Icon(Icons.calendar_today), label: Text(t('Por año', 'By year'))),
      ]),
      if (byYear) for (final (y, p) in years) line(Text('$y', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)), null, p, () => widget.go(Show.all, scope, year: y))
      else for (final (cc, p) in countries) line(Text(flag(cc), style: const TextStyle(fontSize: 24)), countryName(cc), p, () => widget.go(Show.all, scope, country: cc)),
    ]);
  }
}

class DetailPage extends StatelessWidget {
  const DetailPage(this.store, this.slot, this.friend, {super.key});
  final Store store;
  final Slot slot;
  final Friend? friend;

  static String _mint(String m) => switch (m) { 'A' => t('A Berlín', 'A Berlin'), 'D' => t('D Múnich', 'D Munich'), 'F' => 'F Stuttgart', 'G' => 'G Karlsruhe', 'J' => t('J Hamburgo', 'J Hamburg'), _ => m };
  static final _grades = {'C': t('Circulada', 'Circulated'), 'UNC': t('Sin circular', 'Uncirculated'), 'BU': 'BU', 'PP': 'Proof'};

  Future<void> _sales(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try { opened = await launchUrl(salesOf(slot), mode: LaunchMode.externalApplication); } catch (_) { opened = false; }
    if (!opened) messenger.showSnackBar(SnackBar(content: Text(t('No se ha podido abrir eBay', 'eBay could not be opened'))));
  }

  Future<void> _photo(BuildContext context, String piece) async {
    final messenger = ScaffoldMessenger.of(context);
    final source = await showModalBottomSheet<ImageSource>(context: context, showDragHandle: true, builder: (c) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      ListTile(leading: const Icon(Icons.photo_camera), title: Text(t('Hacer una foto', 'Take a photo')), onTap: () => Navigator.pop(c, ImageSource.camera)),
      ListTile(leading: const Icon(Icons.photo_library), title: Text(t('Elegir de la galería', 'Choose from the gallery')), onTap: () => Navigator.pop(c, ImageSource.gallery)),
    ])));
    if (source == null) return;
    try {
      final x = await ImagePicker().pickImage(source: source, maxWidth: 1200, maxHeight: 1200, imageQuality: 88);
      if (x != null) await store.setPhoto(piece, x.path);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(t('No se ha podido guardar la foto', 'The photo could not be saved'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = slot.coin, text = Theme.of(context).textTheme, mintage = slot.mintage;
    final five = c.mints.isNotEmpty && c.commemorative;
    final mints = {for (final p in slot.pieces) if (p.mint.isNotEmpty) p.mint};
    Widget fact(String a, String b) => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: Text(a)), Expanded(child: Text(b, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.bold)))]));
    return Scaffold(
      appBar: AppBar(title: Text('${flag(c.cc)} ${countryName(c.cc)} · ${slot.yearLabel}')),
      body: SafeArea(child: ListenableBuilder(listenable: store, builder: (_, _) => ListView(padding: const EdgeInsets.all(16), children: [
        Center(child: SizedBox(width: 280, child: CoinArt(c, year: slot.yearLabel))),
        const SizedBox(height: 12),
        Text(c.title, textAlign: TextAlign.center, style: text.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        _Box(color: Theme.of(context).colorScheme.secondaryContainer, child: Column(children: [
          if (c.issued != null) fact(t('Emisión', 'Issued'), c.issued!),
          if (slot.years.length == 1) ...[
            fact(five ? t('Tirada (5 cecas)', 'Mintage (5 mints)') : t('Tirada', 'Mintage'), mintage != null ? number(mintage) + (c.setsOnly ? t(', solo en carteras', ', sets only') : '') : c.setsOnly ? t('Solo en carteras', 'Sets only') : t('Sin dato', 'Unknown')),
            if (rarity(mintage) case final r?) InkWell(onTap: () => showRarityInfo(context, r), child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(spacing: 6, children: [
              Flexible(child: Text(t('Rareza por tirada', 'Rarity by mintage'))), Icon(Icons.info_outline, size: 20, semanticLabel: t('Qué significa', 'What it means')),
              Expanded(child: Text(rarityName(r), textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.bold))), _dot(r),
            ]))),
          ] else fact(t('Años con este diseño', 'Years of this design'), '${slot.years.length}'),
          if (mints.isNotEmpty) fact(mints.length == 1 ? t('Ceca', 'Mint') : t('Cecas', 'Mints'), mints.map(_mint).join(', ')),
        ])),
        const SizedBox(height: 8),
        for (final p in slot.pieces) if (slot.pieces.length == 1 || store.row(p.key).quantity > 0) Padding(padding: const EdgeInsets.only(bottom: 8), child: PriceBox(store, p, key: ValueKey(p.key))),
        OutlinedButton.icon(onPressed: () => _sales(context), icon: const Icon(Icons.open_in_new), label: Text(t('Ver por cuánto se vende en eBay', 'See what it sells for on eBay'))),
        Text(t('Abre las ventas ya cerradas. eBay puede pedirte iniciar sesión.', 'Opens completed sales. eBay may ask you to sign in.'), textAlign: TextAlign.center, style: text.bodySmall),
        const SizedBox(height: 16),
        _title(context, friend == null ? t('En mi colección', 'In my collection') : t('Lo que tiene ${friend!.name}', 'What ${friend!.name} has')),
        for (final p in slot.pieces) Padding(padding: const EdgeInsets.only(top: 8), child: _piece(context, p)),
        if (c.commemorative && c.description != null) ...[const SizedBox(height: 16), _title(context, t('El diseño real', 'The real design')), const SizedBox(height: 4), Text(c.description!)],
        const SizedBox(height: 16),
        Text((c.commemorative ? t('Fuente: Banco Central Europeo. ', 'Source: European Central Bank. ') : t('Tiradas: Wikipedia (CC BY-SA). ', 'Mintages: Wikipedia (CC BY-SA). ')) + (hasPicture(c) ? t('Imagen: BCE, recortada y con el tono igualado.', 'Picture: ECB, cropped and colour-matched.') : t('La imagen es una ilustración propia.', 'The picture is our own illustration.')), style: text.bodySmall),
      ]))),
    );
  }

  Widget _piece(BuildContext context, Piece p) {
    final o = store.row(p.key), theirs = friend?.pieces[p.key] ?? 0;
    return _Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p.mint.isEmpty ? '${p.coin.year}' : '${p.coin.year} · ${t('Ceca', 'Mint')} ${p.mint}', style: const TextStyle(fontWeight: FontWeight.w600)),
          if (slot.pieces.length > 1 && p.mintage != null) Text(t('${number(p.mintage!)} piezas', '${number(p.mintage!)} coins'), style: Theme.of(context).textTheme.bodySmall),
        ])),
        if (friend != null) Text(theirs == 0 ? t('Le falta', 'Missing') : '×$theirs', style: const TextStyle(fontWeight: FontWeight.bold))
        else ...[
          IconButton.filledTonal(tooltip: t('Quitar una', 'Remove one'), onPressed: o.quantity == 0 ? null : () => store.add(p.key, -1), icon: const Icon(Icons.remove)),
          SizedBox(width: 40, child: Text('${o.quantity}', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold))),
          IconButton.filled(tooltip: t('Añadir una', 'Add one'), onPressed: () => store.add(p.key, 1), icon: const Icon(Icons.add)),
        ],
      ]),
      if (friend == null && o.quantity > 0) ...[
        Wrap(spacing: 6, children: [for (final g in _grades.entries) ChoiceChip(label: Text(g.value), selected: o.grade == g.key, showCheckmark: false, onSelected: (on) => store.setGrade(p.key, on ? g.key : ''))]),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (o.photo != null) SizedBox(width: 72, child: CoinPhoto(store.photo(o.photo!))),
          TextButton.icon(onPressed: () => _photo(context, p.key), icon: const Icon(Icons.add_a_photo), label: Text(o.photo == null ? t('Añadir mi foto', 'Add my photo') : t('Cambiar foto', 'Change photo'))),
          if (o.photo != null) TextButton(onPressed: () => store.setPhoto(p.key, null), child: Text(t('Quitar', 'Remove'))),
        ]),
      ],
    ]));
  }
}

/// What one piece is worth according to Numista, asked for only when wanted: each question uses up the monthly allowance.
class PriceBox extends StatefulWidget {
  const PriceBox(this.store, this.piece, {super.key});
  final Store store;
  final Piece piece;
  @override
  State<PriceBox> createState() => _PriceBoxState();
}

class _PriceBoxState extends State<PriceBox> {
  bool busy = false;
  String? trouble;
  static String _grade(String g) => switch (g) {
    'g' => 'G', 'vg' => 'VG', 'f' => 'F', 'vf' => t('MBC', 'VF'), 'xf' => t('EBC', 'XF'), 'au' => t('EBC+', 'AU'), 'unc' => t('Sin circular', 'Uncirculated'), _ => g };

  Future<Candidate?> _choose(List<Candidate> list) async => !mounted ? null : showDialog<Candidate>(context: context, builder: (c) => SimpleDialog(
    title: Text(t('¿Cuál es esta moneda en Numista?', 'Which coin is this on Numista?')),
    children: [for (final x in list) SimpleDialogOption(onPressed: () => Navigator.pop(c, x), child: Text('${x.title}\nN#${x.id}'))]));

  Future<void> _load() async {
    setState(() { busy = true; trouble = null; });
    String? problem;
    try { await widget.store.loadPrice(widget.piece, _choose); } on PriceException catch (e) { problem = e.message; }
    if (mounted) setState(() { busy = false; trouble = problem; });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store, p = widget.piece, price = s.prices[p.key], o = s.row(p.key), small = Theme.of(context).textTheme.bodySmall;
    final mine = o.quantity > 0 ? price?.worth(o.grade) : null;
    return _Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(t('Valor estimado', 'Estimated value') + (p.mint.isEmpty ? '' : ' · ${p.mint}'), style: const TextStyle(fontWeight: FontWeight.bold))),
        if (mine != null) Text(euros(mine), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
      ]),
      if (price != null) ...[
        if (price.byGrade.isEmpty) Text(t('Numista aún no tiene precio para esta moneda.', 'Numista has no price for this coin yet.')),
        for (final g in Price.grades) if (price.byGrade[g] case final v?) Padding(padding: const EdgeInsets.only(top: 4), child: Row(children: [Expanded(child: Text(_grade(g))), Text(euros(v))])),
        const SizedBox(height: 6),
        Text('${t('Fuente: Numista', 'Source: Numista')} · N#${price.typeId} · ${price.title} · ${DateFormat.yMMMd(isEnglish ? 'en' : 'es').format(price.at)}', style: small),
      ],
      if (trouble != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(trouble!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      Wrap(children: [
        TextButton.icon(onPressed: busy ? null : _load, icon: busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.euro), label: Text(price == null ? t('Ver precio', 'Show price') : t('Actualizar', 'Refresh'))),
        if (price != null) TextButton(onPressed: busy ? null : () => s.forgetPrice(p.coin), child: Text(t('No es esta moneda', 'Not this coin'))),
      ]),
    ]));
  }
}

class FriendsView extends StatefulWidget {
  const FriendsView(this.store, {super.key});
  final Store store;
  @override
  State<FriendsView> createState() => _FriendsViewState();
}

class _FriendsViewState extends State<FriendsView> {
  late final name = TextEditingController(text: widget.store.name);
  Store get s => widget.store;
  @override
  void dispose() { name.dispose(); super.dispose(); }

  void say(String m) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m))); }

  Future<void> send() async {
    // The iPad needs to know where the share sheet opens from.
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & Size(box.size.width, 200);
    final file = await s.exportFile();
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'application/json')], sharePositionOrigin: origin));
  }

  Future<void> receive() async {
    try {
      final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'Euromania', extensions: ['json'], mimeTypes: ['application/json', 'application/octet-stream', 'text/plain'], uniformTypeIdentifiers: ['public.json', 'public.data'])]);
      if (f == null) return;
      final who = await f.length() > SharedCollection.maxBytes ? null : await s.importBytes(await f.readAsBytes());
      say(who == null ? t('Ese archivo no es una colección de Euromania', 'That file is not a Euromania collection') : t('Colección de $who guardada', "$who's collection saved"));
    } catch (_) { say(t('No se ha podido abrir el archivo', 'The file could not be opened')); }
  }

  Future<void> delete(Friend f) async {
    final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: Text(t('¿Borrar la colección de ${f.name}?', "Delete ${f.name}'s collection?")),
      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('Cancelar', 'Cancel'))), TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('Borrar', 'Delete')))]));
    if (yes == true) await s.deleteFriend(f.id);
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
    _title(context, t('Compartir mi colección', 'Share my collection')), const SizedBox(height: 12),
    TextField(controller: name, maxLength: 40, onChanged: s.setName, decoration: InputDecoration(border: const OutlineInputBorder(), counterText: '', labelText: t('Tu nombre, como lo verá tu amigo', 'Your name, as your friend will see it'))),
    const SizedBox(height: 12),
    FilledButton.icon(onPressed: s.name.isEmpty ? null : send, icon: const Icon(Icons.share), label: Text(t('Enviar a un amigo', 'Send to a friend'))),
    const SizedBox(height: 8),
    Text(t('Se envía un archivo con las monedas que tienes hoy. Tu amigo lo guarda y lo abre desde aquí. Si tu colección cambia, envíaselo otra vez.', 'This sends a file with the coins you have today. Your friend saves it and opens it from here. If your collection changes, send it again.'), style: Theme.of(context).textTheme.bodySmall),
    const Divider(height: 32),
    Row(children: [Expanded(child: _title(context, t('Colecciones de amigos', "Friends' collections"))), TextButton(onPressed: receive, child: Text(t('Abrir archivo', 'Open file')))]),
    if (s.friends.isEmpty) Text(t('Aquí verás las colecciones que te envíen.', 'Collections sent to you appear here.')),
    for (final f in s.friends) Padding(padding: const EdgeInsets.only(top: 8), child: _friend(f)),
  ]);

  Widget _friend(Friend f) {
    final p = Progress.of(s.slots, f.pieces), small = Theme.of(context).textTheme.bodySmall;
    // What each one could give the other: a spare here that is a gap there.
    final give = s.slots.where((x) => x.shown(Show.repeated, s.owned) && x.count(f.pieces) == 0).length;
    final get = s.slots.where((x) => x.shown(Show.repeated, f.pieces) && x.count(s.owned) == 0).length;
    final date = DateFormat.yMMMd(isEnglish ? 'en' : 'es').format(DateTime.fromMillisecondsSinceEpoch(f.sentAt));
    return _Box(
      onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => FriendPage(s, f))),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(f.name, style: const TextStyle(fontWeight: FontWeight.bold)),
          Text('${t('Tiene ${number(p.have)} de ${number(p.total)}', 'Has ${number(p.have)} of ${number(p.total)}')} · $date', style: small),
          Text(t('Puedes darle $give repetidas; te puede dar $get', 'You can give $give spares; they can give you $get'), style: small),
        ])),
        IconButton(tooltip: t('Borrar', 'Delete'), onPressed: () => delete(f), icon: const Icon(Icons.delete_outline)),
      ]));
  }
}

class FriendPage extends StatefulWidget {
  const FriendPage(this.store, this.friend, {super.key});
  final Store store;
  final Friend friend;
  @override
  State<FriendPage> createState() => _FriendPageState();
}

class _FriendPageState extends State<FriendPage> {
  final filters = Filters();
  @override
  Widget build(BuildContext context) {
    final p = Progress.of(widget.store.slots, widget.friend.pieces);
    return Scaffold(
      appBar: AppBar(title: Text(t('Colección de ${widget.friend.name}', "${widget.friend.name}'s collection"))),
      body: SafeArea(child: Column(children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Row(spacing: 12, children: [Expanded(child: _bar(p.fraction)), Text('${number(p.have)} / ${number(p.total)}')])),
        Expanded(child: Explorer(widget.store, filters, friend: widget.friend)),
      ])),
    );
  }
}

class SettingsView extends StatelessWidget {
  const SettingsView(this.store, {super.key});
  final Store store;

  Future<void> _key(BuildContext context) async {
    final field = TextEditingController();
    final v = await showDialog<String>(context: context, builder: (c) => AlertDialog(
      title: Text(t('Clave de Numista', 'Numista key')),
      content: TextField(controller: field, autofocus: true, obscureText: true, autocorrect: false, enableSuggestions: false, decoration: InputDecoration(labelText: t('Pega aquí la clave', 'Paste the key here'))),
      actions: [
        if (store.numistaKey.isNotEmpty) TextButton(onPressed: () => Navigator.pop(c, ''), child: Text(t('Quitar', 'Remove'))),
        TextButton(onPressed: () => Navigator.pop(c), child: Text(t('Cancelar', 'Cancel'))),
        TextButton(onPressed: () { if (field.text.trim().isNotEmpty) Navigator.pop(c, field.text); }, child: Text(t('Guardar', 'Save'))),
      ]));
    if (v != null) await store.setNumistaKey(v);
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
    _title(context, t('Qué cuenta como una moneda', 'What counts as one coin')), const SizedBox(height: 4),
    RadioGroup<CountBy>(groupValue: store.countBy, onChanged: (v) { if (v != null) store.setCountBy(v); }, child: Column(children: [
      RadioListTile(value: CountBy.design, title: Text(t('Por diseño', 'By design')), subtitle: Text(t('Con una basta, sea del año o la ceca que sea.', 'One is enough, whatever its year or mint.'))),
      RadioListTile(value: CountBy.yearAndMint, title: Text(t('Por diseño, año y ceca', 'By design, year and mint')), subtitle: Text(t('Cada año y cada ceca alemana es un hueco distinto.', 'Every year and every German mint is its own gap.'))),
    ])),
    Text(t('Puedes cambiarlo cuando quieras: no se pierde ninguna moneda.', 'Change it whenever you like: no coin is lost.'), style: Theme.of(context).textTheme.bodySmall),
    const Divider(height: 32),
    _title(context, t('Precios', 'Prices')), const SizedBox(height: 4),
    Text(store.numistaKey.isEmpty ? t('Pega tu clave gratuita de Numista para ver el valor de cada moneda. Se guarda cifrada en este móvil.', 'Paste your free Numista key to see what each coin is worth. It is kept encrypted on this phone.')
      : t('La clave de Numista está guardada en este móvil.', 'The Numista key is saved on this phone.')),
    const SizedBox(height: 8),
    Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: () => _key(context), icon: const Icon(Icons.key), label: Text(store.numistaKey.isEmpty ? t('Poner la clave', 'Add the key') : t('Cambiar o quitar la clave', 'Change or remove the key')))),
    const Divider(height: 32),
    _title(context, t('Datos e imágenes', 'Data and pictures')), const SizedBox(height: 8),
    Text(t(
      'Conmemorativas: Banco Central Europeo, que ofrece esta información gratis en ecb.europa.eu. Algunos títulos en español son traducción nuestra.\n\nMonedas corrientes: tiradas de Wikipedia (CC BY-SA 4.0). En varios países faltan los años más recientes.\n\nImágenes: Banco Central Europeo, recortadas y con el tono igualado. El diseño de cada cara nacional es de su país emisor. Donde falta la imagen hay una ilustración propia. Euromania no tiene relación con el BCE ni con ningún emisor.\n\nCatálogo de diciembre de 2026.',
      'Commemoratives: European Central Bank, which offers this information free of charge at ecb.europa.eu. A few Spanish titles are our translation.\n\nOrdinary coins: mintages from Wikipedia (CC BY-SA 4.0). The latest years are missing for several countries.\n\nPictures: European Central Bank, cropped and colour-matched. The design of each national side belongs to its issuing country. Where there is no picture, the illustration is ours. Euromania is not affiliated with the ECB or any issuer.\n\nCatalogue of December 2026.')),
    const SizedBox(height: 16),
    OutlinedButton(onPressed: () => showLicensePage(context: context, applicationName: 'Euromania'), child: Text(t('Licencias de software', 'Software licences'))),
  ]);
}
