import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'coin_art.dart';
import 'collect.dart';
import 'domain.dart';
import 'gaps_page.dart';
import 'item_page.dart';
import 'items.dart';
import 'live.dart';
import 'nav_pill.dart';
import 'numista_page.dart';
import 'prices.dart';
import 'stats.dart';
import 'stats_page.dart';
import 'series_page.dart';
import 'store.dart';
import 'style.dart';
import 'update.dart';

const _green = Color(0xFF1F7A4D);

class Filters {
  String query = '';
  Scope scope = Scope.all;
  Show show = Show.all;
  Rarity? rarity;

  /// In cents.
  int? face;
  Order order = Order.year;

  /// Whether any coin may be hidden. The order hides none, so it does not count and clearing keeps it.
  bool get active => query.isNotEmpty || scope != Scope.all || show != Show.all || country != null || year != null || rarity != null || face != null;
  void clear() { query = ''; scope = Scope.all; show = Show.all; country = null; year = null; rarity = null; face = null; }

  String? country;

  /// The last year of a design made in several, which is the heading it goes under.
  int? year;
}

String scopeName(Scope s) => switch (s) { Scope.all => t('Todas', 'All'), Scope.commemorative => t('Conmemorativas', 'Commemorative'), Scope.ordinary => t('Series', 'Series') };
String showName(Show s, {bool friend = false}) => switch (s) { Show.all => t('Todas', 'All'), Show.owned => friend ? t('Tiene', 'Owned') : t('Tengo', 'Owned'), Show.missing => friend ? t('Le faltan', 'Missing') : t('Me faltan', 'Missing'), Show.repeated => t('Repetidas', 'Repeated') };

String daysOf(int n) => n == 1 ? t('1 día', '1 day') : t('$n días', '$n days');
String agoOf(int n) => n <= 0 ? t('hoy', 'today') : t('hace ${daysOf(n)}', '${daysOf(n)} ago');

/// Each dark enough for white to be read on it.
Color rarityColor(Rarity r) => switch (r) {
  Rarity.veryRare => const Color(0xFF7B3FA0), Rarity.rare => const Color(0xFFC0392B), Rarity.scarce => const Color(0xFFB45309),
  Rarity.uncommon => const Color(0xFF1F6FA8), Rarity.common => const Color(0xFF5B6777),
};

Widget _dot(Rarity r) => Container(width: 10, height: 10, decoration: BoxDecoration(color: rarityColor(r), shape: BoxShape.circle));

/// The class of a coin, to be seen at a glance.
class RarityChip extends StatelessWidget {
  const RarityChip(this.rarity, {super.key});
  final Rarity rarity;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6), decoration: ShapeDecoration(color: rarityColor(rarity), shape: const StadiumBorder()),
    child: Text(rarityName(rarity), style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w700, height: 1.25)));
}

/// What each class means, with [current] marked.
Future<void> showRarityInfo(BuildContext context, [Rarity? current]) => showModalBottomSheet<void>(
  context: context, showDragHandle: true, isScrollControlled: true,
  builder: (c) => SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    SectionTitle(t('Rareza por tirada', 'Rarity by mintage')),
    Text(t('Según cuántas monedas se fabricaron:', 'By how many coins were made:')), const SizedBox(height: 8),
    for (final r in Rarity.values) Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: r == current ? Theme.of(c).colorScheme.primaryContainer : null, borderRadius: BorderRadius.circular(12)),
      child: Row(spacing: 12, children: [Expanded(child: Align(alignment: Alignment.centerLeft, heightFactor: 1, child: RarityChip(r))), Expanded(child: Text(rarityRange(r), textAlign: TextAlign.end))])),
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
    visit++; tab = 0; pill = const PillState();
  });

  PillState pill = const PillState();

  @override
  void initState() {
    super.initState();
    if (!widget.store.chosen) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) askWhatICollect(context, widget.store); });
  }

  void open(int i) => setState(() { tab = i; pill = const PillState(); });

  /// The page scrolling, not a row of filters nor a bounce past its ends.
  bool _scrolled(ScrollUpdateNotification n) {
    if (n.metrics.axis != Axis.vertical || MediaQuery.disableAnimationsOf(context)) return false;
    final end = n.metrics.maxScrollExtent, to = n.metrics.pixels.clamp(0.0, end), next = pill.scrolled((n.metrics.pixels - (n.scrollDelta ?? 0)).clamp(0.0, end), to);
    if (next.compact != pill.compact) { setState(() => pill = next); } else { pill = next; }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    return PopScope(
      canPop: tab == 0,
      onPopInvokedWithResult: (done, _) { if (!done) open(0); },
      child: Scaffold(
        // The page goes on under the bar, which is glass; the lists leave room for it at their end.
        extendBody: true,
        body: SafeArea(bottom: false, child: NotificationListener<ScrollUpdateNotification>(onNotification: _scrolled, child: Column(children: [
          UpdateBanner(updates),
          Expanded(child: ListenableBuilder(listenable: s, builder: (_, _) => IndexedStack(index: tab, children: [
            Explorer(s, filters, key: ValueKey(visit)), CollectionView(s, go), FriendsView(s), SettingsView(s),
          ]))),
        ]))),
        bottomNavigationBar: NavPill(index: tab, compact: pill.compact, onTap: open, items: [
          (Icons.search_rounded, t('Explorar', 'Explore')), (Icons.collections_bookmark_outlined, t('Mi colección', 'Collection')), (Icons.group_outlined, t('Amigos', 'Friends')), (Icons.settings_outlined, t('Ajustes', 'Settings')),
        ]),
      ),
    );
  }
}

Future<void> _numista(BuildContext context, Store store) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => NumistaPage(store)));

/// The margins of a tab's list, with room at the end for the floating bar.
EdgeInsets _page(BuildContext c) => EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(c).bottom);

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

  void clear() { search.clear(); FocusManager.instance.primaryFocus?.unfocus(); change(f.clear); }
  void change(VoidCallback edit) { setState(edit); if (scroll.hasClients) scroll.jumpTo(0); }

  Widget choice<T>(String label, bool active, List<(T, String)> options, ValueChanged<T> pick) => MenuAnchor(
    menuChildren: [for (final (v, name) in options) MenuItemButton(onPressed: () => change(() => pick(v)), child: Text(name))],
    builder: (_, menu, _) => FilterChip(
      selected: active, showCheckmark: false, onSelected: (_) => menu.isOpen ? menu.close() : menu.open(),
      label: Row(mainAxisSize: MainAxisSize.min, children: [Text(label), const SizedBox(width: 2), const Icon(Icons.expand_more_rounded, size: 18)])),
  );

  @override
  Widget build(BuildContext context) {
    final s = widget.store, owned = widget.friend?.pieces ?? s.owned, friend = widget.friend != null;
    // Settled in the settings: there is nothing left to pick here.
    if (s.visible != Scope.all) f.scope = Scope.all;
    final series = s.visible != Scope.commemorative && f.scope != Scope.commemorative;
    if (!series) f.face = null;
    final countries = {for (final x in s.slots) x.coin.cc}.toList()..sort((a, b) => fold(countryName(a)).compareTo(fold(countryName(b))));
    final list = s.slots.where((x) => (f.country == null || x.coin.cc == f.country) && (f.year == null || x.years.last == f.year) && x.inScope(f.scope) && x.shown(f.show, owned) && (f.face == null || x.coin.face == f.face) && (f.rarity == null || rarity(x.mintage) == f.rarity) && x.matches(f.query)).toList();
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
      if (!friend) Padding(padding: const EdgeInsets.fromLTRB(16, 12, 20, 0), child: PageTitle(t('Explorar', 'Explore'), note: list.length == 1 ? t('1 moneda', '1 coin') : t('${number(list.length)} monedas', '${number(list.length)} coins'))),
      Padding(padding: EdgeInsets.fromLTRB(16, friend ? 12 : 0, 16, 8), child: SearchBar(
        controller: search, hintText: t('País, año o tema', 'Country, year or subject'), leading: Icon(Icons.search_rounded, color: Theme.of(context).colorScheme.onSurfaceVariant),
        onChanged: (v) => change(() => f.query = v),
        trailing: [if (f.query.isNotEmpty) IconButton(tooltip: t('Borrar', 'Clear'), icon: const Icon(Icons.close), onPressed: () { search.clear(); change(() => f.query = ''); })],
      )),
      Align(alignment: Alignment.centerLeft, child: SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), child: Row(spacing: 8, children: [
        if (f.active) ActionChip(avatar: const Icon(Icons.close_rounded), label: Text(t('Borrar filtros', 'Clear filters')), onPressed: clear),
        choice<String?>(f.country == null ? t('País', 'Country') : '${flag(f.country!)} ${countryName(f.country!)}', f.country != null,
          [(null, t('Todos los países', 'All countries')), for (final c in countries) (c, '${flag(c)}  ${countryName(c)}')], (v) => f.country = v),
        choice<int?>(f.year == null ? t('Año', 'Year') : '${f.year}', f.year != null, [(null, t('Todos los años', 'All years')), for (final y in {for (final x in s.slots) x.years.last}.toList()..sort((a, b) => b - a)) (y, '$y')], (v) => f.year = v),
        choice<Show>(f.show == Show.all ? (friend ? t('Tiene / Faltan', 'Owned / Missing') : t('Tengo / Faltan', 'Owned / Missing')) : showName(f.show, friend: friend), f.show != Show.all, [for (final v in Show.values) (v, showName(v, friend: friend))], (v) => f.show = v),
        if (s.visible == Scope.all) choice<Scope>(f.scope == Scope.all ? t('Tipo', 'Type') : scopeName(f.scope), f.scope != Scope.all, [for (final v in Scope.values) (v, scopeName(v))], (v) => f.scope = v),
        if (series) choice<int?>(f.face == null ? t('Valor', 'Value') : faceName(f.face!), f.face != null, [(null, t('Todos', 'All')), for (final v in seriesFaces) (v, faceName(v))], (v) => f.face = v),
        choice<Rarity?>(f.rarity == null ? t('Rareza', 'Rarity') : rarityName(f.rarity!), f.rarity != null, [(null, t('Todas', 'All')), for (final r in Rarity.values) (r, '${rarityName(r)}  ·  ${rarityRange(r)}')], (v) => f.rarity = v),
        choice<Order>(f.order == Order.year ? t('Orden: año', 'Order: year') : t('Orden: rareza', 'Order: rarity'), f.order != Order.year, [(Order.year, t('Más recientes primero', 'Newest first')), (Order.rarity, t('Más raras primero', 'Rarest first'))], (v) => f.order = v),
        IconButton(tooltip: t('Qué significa la rareza', 'What rarity means'), icon: const Icon(Icons.info_outline), onPressed: () => showRarityInfo(context, f.rarity)),
      ]))),
      Expanded(child: list.isEmpty
        ? Center(child: Padding(padding: const EdgeInsets.all(32), child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
            Text(t('Ninguna moneda con estos filtros', 'No coins match these filters'), textAlign: TextAlign.center),
            FilledButton.tonal(onPressed: clear, child: Text(t('Ver todas las monedas', 'Show all coins')))])))
        : LayoutBuilder(builder: (_, box) {
            const gap = 10.0, side = 16.0;
            final columns = ((box.maxWidth - 2 * side + gap) / (104 + gap)).floor().clamp(2, 12);
            final cell = (box.maxWidth - 2 * side - gap * (columns - 1)) / columns;
            return CustomScrollView(controller: scroll, keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, slivers: [
              for (final (name, items) in sections) ...[
                SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 10), child: Row(children: [Expanded(child: Text(name, style: Theme.of(context).textTheme.titleLarge)), Text(number(items.length), style: Theme.of(context).textTheme.bodySmall)]))),
                SliverPadding(padding: const EdgeInsets.symmetric(horizontal: side), sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, mainAxisSpacing: gap, crossAxisSpacing: gap, mainAxisExtent: cell + 10 + text.scale(56)),
                  itemCount: items.length, itemBuilder: (_, i) => _Card(s, items[i], owned, widget.friend))),
              ],
              SliverToBoxAdapter(child: SizedBox(height: 16 + MediaQuery.paddingOf(context).bottom)),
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
    final photo = friend != null || n == 0 ? null : slot.pieces.expand((p) => store.itemsOf(p.key)).expand((i) => i.photos).firstOrNull;
    return Semantics(label: n > 0 ? t('$n en la colección', '$n in the collection') : t('Falta', 'Missing'), child: Material(
      color: Theme.of(context).colorScheme.surfaceContainer, clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(round), side: n > 0 ? const BorderSide(color: _green, width: 1.5) : BorderSide.none),
      child: InkWell(
        onTap: () {
          // Otherwise the keyboard comes back with the search box on return, over the tabs.
          FocusManager.instance.primaryFocus?.unfocus();
          Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DetailPage(store, slot, friend)));
        },
        child: Padding(padding: const EdgeInsets.all(8), child: Column(children: [
          Expanded(child: Stack(alignment: Alignment.center, children: [
            photo != null ? CoinPhoto(store.photo(photo)) : CoinArt(c, year: slot.yearLabel),
            if (n > 0) Align(alignment: Alignment.topRight, child: Badge(backgroundColor: _green, textColor: Colors.white, label: Text('$n'))),
            if (mint.isNotEmpty) Align(alignment: Alignment.topLeft, child: Badge(backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest, textColor: Theme.of(context).colorScheme.onSurface, label: Text(mint))),
          ])),
          const SizedBox(height: 6),
          Text('${flag(c.cc)} ${countryName(c.cc)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: text.labelMedium?.copyWith(height: 1.25)),
          // Always the height of two lines, so the coins of a row stay level.
          SizedBox(height: MediaQuery.textScalerOf(context).scale(11) * 2.4 + 1, child: Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: text.labelSmall?.copyWith(height: 1.2, color: Theme.of(context).colorScheme.onSurfaceVariant))),
        ])),
      ),
    ));
  }
}

Widget _bar(double v, {double height = 4}) => LinearProgressIndicator(value: v, minHeight: height, borderRadius: BorderRadius.circular(height));

/// How my collection is laid out: progress by country or by year, or my own coins by what they sell for or how few there are.
enum _View { country, year, value, rarity }

class CollectionView extends StatefulWidget {
  const CollectionView(this.store, this.go, {super.key});
  final Store store;
  final void Function(Show show, Scope scope, {String? country, int? year}) go;
  @override
  State<CollectionView> createState() => _CollectionViewState();
}

class _CollectionViewState extends State<CollectionView> {
  Scope picked = Scope.commemorative;
  _View view = _View.country;
  @override
  Widget build(BuildContext context) {
    final owned = widget.store.owned, colors = Theme.of(context).colorScheme;
    final scope = _scope, list = widget.store.slots.where((s) => s.inScope(scope)).toList(), total = Progress.of(list, owned);
    final repeated = list.where((s) => s.shown(Show.repeated, owned)).length;
    final groups = <String, List<Slot>>{};
    for (final s in list) { (groups[s.coin.cc] ??= []).add(s); }
    final countries = [for (final g in groups.entries) (g.key, Progress.of(g.value, owned))]
      ..sort((a, b) { final d = b.$2.fraction.compareTo(a.$2.fraction); return d != 0 ? d : fold(countryName(a.$1)).compareTo(fold(countryName(b.$1))); });
    final ofYear = <int, List<Slot>>{};
    for (final s in list) { (ofYear[s.years.last] ??= []).add(s); }
    final years = [for (final g in ofYear.entries) (g.key, Progress.of(g.value, owned))]..sort((a, b) => b.$1 - a.$1);
    final text = Theme.of(context).textTheme;
    Widget line(Widget mark, String? name, Progress p, VoidCallback open) => InkWell(onTap: open, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), child: Row(spacing: 14, children: [
      mark,
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [if (name != null) Text(name, style: text.titleSmall), _bar(p.fraction)])),
      Text('${p.have}/${p.total}', style: text.bodySmall),
    ])));
    void series({String? cc, int? year}) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SeriesPage(widget.store, cc: cc, year: year)));
    // White on blue in either theme, as the one thing to see first.
    Widget jump(String label, Show show) => Material(color: const Color(0x29FFFFFF), shape: const StadiumBorder(), clipBehavior: Clip.antiAlias, child: InkWell(onTap: () => widget.go(show, scope),
      child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 40), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Center(widthFactor: 1, heightFactor: 1, child: Text(label, style: text.titleSmall?.copyWith(color: Colors.white)))))));
    return ListView(padding: _page(context), children: [
      PageTitle(t('Mi colección', 'Collection')),
      if (widget.store.visible == Scope.all) ...[
        Segments(options: [for (final s in Scope.values) (s, scopeName(s), scopeName(s))], value: scope, onChanged: (s) => setState(() => picked = s)),
        const SizedBox(height: 12),
      ],
      Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(borderRadius: BorderRadius.circular(round + 4),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3570CE), Color(0xFF17346B)])), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('${number(total.have)} / ${number(total.total)}', style: text.displaySmall?.copyWith(color: Colors.white)))),
          Text('${(total.fraction * 100).floor()} %', style: text.titleMedium?.copyWith(color: const Color(0xD9FFFFFF))),
        ]),
        const SizedBox(height: 14), LinearProgressIndicator(value: total.fraction, minHeight: 8, borderRadius: BorderRadius.circular(8), color: Colors.white, backgroundColor: const Color(0x33FFFFFF)), const SizedBox(height: 16),
        if (scope == Scope.ordinary) Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(t('${number(widget.store.yearSets.where((s) => s.complete(owned)).length)} series completas', '${number(widget.store.yearSets.where((s) => s.complete(owned)).length)} series complete'), style: text.titleSmall?.copyWith(color: Colors.white))),
        Wrap(spacing: 8, runSpacing: 8, children: [
          jump(t('Me faltan ${number(total.total - total.have)}', 'Missing ${number(total.total - total.have)}'), Show.missing),
          jump(t('Repetidas ${number(repeated)}', 'Repeated ${number(repeated)}'), Show.repeated),
        ]),
      ])),
      const SizedBox(height: gapS),
      Box(onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => StatsPage(widget.store))), child: Row(spacing: 12, children: [
        Container(width: 44, height: 44, decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(14)), child: Icon(Icons.insights_rounded, color: colors.primary)),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('Analíticas', 'Analytics'), style: text.titleMedium),
          Text(owned.isEmpty ? t('Cuánto vale tu colección y cómo crece', 'What your collection is worth and how it grows')
            : t('Facial ${euros(facialOf(widget.store.items.values))} · Potencial ${euros(widget.store.worth.total)}', 'Face ${euros(facialOf(widget.store.items.values))} · Potential ${euros(widget.store.worth.total)}'), style: Theme.of(context).textTheme.bodySmall),
        ])),
        Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant),
      ])),
      const SizedBox(height: 20),
      Segments(options: [for (final (v, name) in [
        (_View.country, t('Por país', 'By country')), (_View.year, t('Por año', 'By year')), (_View.value, t('Por valor', 'By value')), (_View.rarity, t('Por rareza', 'By rarity')),
      ]) (v, name, name)], value: view, onChanged: (v) => setState(() => view = v)),
      const SizedBox(height: 12),
      ...switch (view) {
        _View.country => [Group(inset: 56, children: [for (final (cc, p) in countries) line(Text(flag(cc), style: const TextStyle(fontSize: 24)), countryName(cc), p, scope == Scope.ordinary ? () => series(cc: cc) : () => widget.go(Show.all, scope, country: cc))])],
        _View.year => [Group(children: [for (final (y, p) in years) line(Text('$y', style: text.titleMedium), null, p, scope == Scope.ordinary ? () => series(year: y) : () => widget.go(Show.all, scope, year: y))])],
        _View.value => _byValue(),
        _View.rarity => _byRarity(),
      },
    ]);
  }

  /// What the settings show, or what is picked here when they show everything.
  Scope get _scope => widget.store.visible == Scope.all ? picked : widget.store.visible;

  /// Each coin I hold in this scope, two alike being two.
  List<(Item, Piece)> get _mine => [for (final i in widget.store.items.values) if (widget.store.pieceOf(i.piece) case final p? when Slot(p.key, [p]).inScope(_scope)) (i, p)];

  Widget _none() => Padding(padding: const EdgeInsets.all(24), child: Text(t('Aún no tienes monedas aquí.', 'You have no coins here yet.'), textAlign: TextAlign.center));

  /// Alike ones together when only quantities are kept; each on its own when they have details.
  List<(Item, Piece, int)> get _rows {
    final s = widget.store, found = <String, (Item, Piece, int)>{};
    for (final (i, p) in _mine) {
      final v = s.valued(i);
      found.update(s.profiles ? i.id : '${i.piece} ${v.grade}', (x) => (x.$1, x.$2, x.$3 + 1), ifAbsent: () => (v, p, 1));
    }
    return found.values.toList();
  }

  Widget _coin(Item i, Piece p, int count, String value, String note) => InkWell(
    onTap: () => openItem(context, widget.store, i),
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: Row(spacing: 12, children: [
      SizedBox(width: 44, child: i.photos.isEmpty ? CoinArt(p.coin) : CoinPhoto(widget.store.photo(i.photos.first))),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${flag(p.coin.cc)} ${widget.store.profiles ? widget.store.nameOf(i) : p.code}${count > 1 ? '  ×$count' : ''}', style: Theme.of(context).textTheme.titleSmall),
        Text(p.coin.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
        Text(note, style: Theme.of(context).textTheme.bodySmall),
      ])),
      Text(value, style: Theme.of(context).textTheme.titleMedium),
    ])));

  /// The dearest first. Those whose value is not known go last: they are not cheap, only unpriced.
  List<Widget> _byValue() {
    final s = widget.store, known = <(Item, Piece, int, double)>[], unknown = <(Item, Piece, int)>[];
    for (final (i, p, n) in _rows) {
      final price = s.prices[i.piece];
      if (price?.worth(i.grade) == null) { unknown.add((i, p, n)); } else { known.add((i, p, n, n * potentialOf(price!.byGrade, i.grade, faceOf(i.piece)))); }
    }
    known.sort((a, b) => b.$4.compareTo(a.$4));
    if (known.isEmpty && unknown.isEmpty) return [_none()];
    final missing = unknown.fold(0, (a, x) => a + x.$3);
    return [
      if (known.isNotEmpty) Group(inset: 72, children: [for (final (i, p, n, v) in known) _coin(i, p, n, euros(v), grades[i.grade] ?? '')]),
      if (unknown.isNotEmpty) ...[
        Padding(padding: const EdgeInsets.fromLTRB(4, 16, 0, 4), child: Row(children: [
          Expanded(child: Text(t('Sin valor todavía  ·  $missing', 'Not valued yet  ·  $missing'), style: Theme.of(context).textTheme.titleMedium)),
          TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => GapsPage(s))), child: Text(t('Completar', 'Complete'))),
        ])),
        Group(inset: 72, children: [for (final (i, p, n) in unknown) _coin(i, p, n, '—', gapsOf(i, s.prices[i.piece]).map(gapName).join(' · '))]),
      ],
    ];
  }

  /// The fewest made first, under the name of their class.
  List<Widget> _byRarity() {
    final l = [for (final (i, p, n) in _rows) (i, p, Slot(p.key, [p]).mintage, n)]
      ..sort((a, b) => a.$3 == null || b.$3 == null ? (a.$3 == null ? 1 : 0) - (b.$3 == null ? 1 : 0) : a.$3!.compareTo(b.$3!));
    if (l.isEmpty) return [_none()];
    return [for (final r in [...Rarity.values, null]) if (l.where((x) => rarity(x.$3) == r).toList() case final group when group.isNotEmpty) ...[
      Padding(padding: const EdgeInsets.fromLTRB(4, 8, 0, 4), child: Row(spacing: 8, children: [
        if (r != null) _dot(r),
        Expanded(child: Text('${r == null ? t('Sin tirada conocida', 'Mintage unknown') : rarityName(r)}  ·  ${group.fold(0, (a, x) => a + x.$4)}', style: Theme.of(context).textTheme.titleMedium)),
        if (r != null) IconButton(tooltip: t('Qué significa la rareza', 'What rarity means'), icon: const Icon(Icons.info_outline), onPressed: () => showRarityInfo(context, r)),
      ])),
      Group(inset: 72, children: [for (final (i, p, m, n) in group) _coin(i, p, n, '', m == null ? (p.coin.setsOnly ? t('Solo en carteras', 'Sets only') : t('Sin dato', 'Unknown')) : t('${number(m)} fabricadas', '${number(m)} made'))]),
    ]];
  }
}

/// To the details of a coin or, when only quantities are kept, to where its quantity is.
void openItem(BuildContext context, Store store, Item i) {
  final slot = store.profiles ? null : store.slotOf(i.piece);
  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => slot == null ? ItemPage(store, i.id) : DetailPage(store, slot, null)));
}

class DetailPage extends StatelessWidget {
  const DetailPage(this.store, this.slot, this.friend, {super.key});
  final Store store;
  final Slot slot;
  final Friend? friend;


  Future<void> _sales(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try { opened = await launchUrl(salesOf(slot), mode: LaunchMode.externalApplication); } catch (_) { opened = false; }
    if (!opened) messenger.showSnackBar(SnackBar(content: Text(t('No se ha podido abrir eBay', 'eBay could not be opened'))));
  }

  @override
  Widget build(BuildContext context) {
    final c = slot.coin, text = Theme.of(context).textTheme, mintage = slot.mintage;
    final five = c.mints.isNotEmpty && c.commemorative;
    final mints = {for (final p in slot.pieces) if (p.mint.isNotEmpty) p.mint};
    Widget fact(String a, String b) => Padding(padding: const EdgeInsets.symmetric(vertical: 9), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: Text(a, style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant))), Expanded(child: Text(b, textAlign: TextAlign.end, style: text.titleSmall))]));
    return Scaffold(
      appBar: AppBar(title: Text('${flag(c.cc)} ${countryName(c.cc)} · ${slot.yearLabel}')),
      body: SafeArea(child: ListenableBuilder(listenable: store, builder: (_, _) => ListView(padding: const EdgeInsets.all(16), children: [
        Center(child: Container(width: 264, decoration: const BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x330D1421), blurRadius: 40, offset: Offset(0, 18))]), child: CoinArt(c, year: slot.yearLabel))),
        const SizedBox(height: 28),
        Text(c.title, textAlign: TextAlign.center, style: text.headlineSmall),
        const SizedBox(height: 20),
        Box(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Column(children: [
          if (c.issued != null) fact(t('Emisión', 'Issued'), c.issued!),
          if (slot.years.length == 1) ...[
            fact(five ? t('Tirada (5 cecas)', 'Mintage (5 mints)') : t('Tirada', 'Mintage'), mintage != null ? number(mintage) + (c.setsOnly ? t(', solo en carteras', ', sets only') : '') : c.setsOnly ? t('Solo en carteras', 'Sets only') : t('Sin dato', 'Unknown')),
            if (rarity(mintage) case final r?) InkWell(onTap: () => showRarityInfo(context, r), child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(spacing: 12, children: [
              Expanded(child: Row(spacing: 6, children: [
                Flexible(child: Text(t('Rareza por tirada', 'Rarity by mintage'), style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant))),
                Icon(Icons.info_outline_rounded, size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant, semanticLabel: t('Qué significa', 'What it means')),
              ])),
              Expanded(child: Align(alignment: Alignment.centerRight, heightFactor: 1, child: RarityChip(r))),
            ]))),
          ] else fact(t('Años con este diseño', 'Years of this design'), '${slot.years.length}'),
          if (mints.isNotEmpty) fact(mints.length == 1 ? t('Ceca', 'Mint') : t('Cecas', 'Mints'), mints.map(mintName).join(', ')),
        ])),
        const SizedBox(height: gapS),
        for (final p in slot.pieces) if (slot.pieces.length == 1 || store.itemsOf(p.key).isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: gapS), child: PriceBox(store, p, key: ValueKey(p.key))),
        OutlinedButton.icon(onPressed: () => _sales(context), icon: const Icon(Icons.open_in_new_rounded, size: 18), label: Text(t('Ver por cuánto se vende en eBay', 'See what it sells for on eBay'))),
        const SizedBox(height: 8),
        Text(t('Abre las ventas ya cerradas. eBay puede pedirte iniciar sesión.', 'Opens completed sales. eBay may ask you to sign in.'), textAlign: TextAlign.center, style: text.bodySmall),
        const SizedBox(height: gapL),
        SectionTitle(friend == null ? t('En mi colección', 'In my collection') : t('Lo que tiene ${friend!.name}', 'What ${friend!.name} has')),
        for (final p in slot.pieces) Padding(padding: const EdgeInsets.only(bottom: gapS), child: _piece(context, p)),
        if (c.commemorative && c.description != null) ...[const SizedBox(height: 18), SectionTitle(t('El diseño real', 'The real design')), Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(c.description!, style: text.bodyMedium?.copyWith(height: 1.55)))],
        const SizedBox(height: 16),
        Text((c.commemorative ? t('Fuente: Banco Central Europeo. ', 'Source: European Central Bank. ') : t('Tiradas: Wikipedia (CC BY-SA). ', 'Mintages: Wikipedia (CC BY-SA). ')) + (hasPicture(c) ? t('Imagen: BCE, recortada y con el tono igualado.', 'Picture: ECB, cropped and colour-matched.') : t('La imagen es una ilustración propia.', 'The picture is our own illustration.')), style: text.bodySmall),
      ]))),
    );
  }

  /// A coin whose details were written before does not go without asking.
  Future<void> _removeOne(BuildContext context, String piece) async {
    final i = store.lastOf(piece);
    if (i == null) return;
    if (!i.blank) {
      final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: Text(t('¿Quitar ${store.nameOf(i)}?', 'Remove ${store.nameOf(i)}?')),
        content: Text(t('Tiene una ficha con datos${i.summary.isEmpty ? '' : ' (${i.summary})'}, que se borrará con sus fotos.', 'It has details${i.summary.isEmpty ? '' : ' (${i.summary})'}, which are deleted with its photos.')),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('Cancelar', 'Cancel'))), TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('Quitar', 'Remove')))]));
      if (yes != true) return;
    }
    await store.deleteItem(i.id);
  }

  Widget _piece(BuildContext context, Piece p) {
    final mine = store.itemsOf(p.key), theirs = friend?.pieces[p.key] ?? 0;
    return Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p.mint.isEmpty ? '${p.coin.year}' : '${p.coin.year} · ${t('Ceca', 'Mint')} ${p.mint}', style: const TextStyle(fontWeight: FontWeight.w600)),
          if (friend?.grades[p.key] case final g? when g.isNotEmpty) Text([for (final x in g) grades[x] ?? x].join(', '), style: Theme.of(context).textTheme.bodySmall),
          if (slot.pieces.length > 1 && p.mintage != null) Text(t('${number(p.mintage!)} piezas', '${number(p.mintage!)} coins'), style: Theme.of(context).textTheme.bodySmall),
        ])),
        if (friend != null) Text(theirs == 0 ? t('Le falta', 'Missing') : '×$theirs', style: const TextStyle(fontWeight: FontWeight.bold))
        else if (store.profiles) FilledButton.icon(onPressed: () => store.addItem(p.key), icon: const Icon(Icons.add), label: Text(t('Añadir', 'Add')))
        else ...[
          IconButton.filledTonal(tooltip: t('Quitar una', 'Remove one'), onPressed: mine.isEmpty ? null : () => _removeOne(context, p.key), icon: const Icon(Icons.remove)),
          Container(constraints: const BoxConstraints(minWidth: 40), alignment: Alignment.center, child: Text('${mine.length}', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold))),
          IconButton.filled(tooltip: t('Añadir una', 'Add one'), onPressed: () => store.addItem(p.key), icon: const Icon(Icons.add)),
        ],
      ]),
      if (friend == null && store.profiles) for (final i in mine) Padding(padding: const EdgeInsets.only(top: 8), child: Material(
        color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(14), clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: SizedBox(width: 44, child: i.photos.isEmpty ? CoinArt(p.coin) : CoinPhoto(store.photo(i.photos.first))),
          title: Text(store.nameOf(i), style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(i.summary.isEmpty ? t('Toca para completar su ficha', 'Tap to fill in its details') : i.summary),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => openItem(context, store, i)))),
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

  @override
  void initState() {
    super.initState();
    if (widget.store.wantsPrice(widget.piece)) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _load(auto: true); });
  }

  /// By hand, a price that is not due yet asks first.
  Future<void> _press() async {
    final s = widget.store, price = s.prices[widget.piece.key];
    // The first time, how to get the key says more than that it is missing.
    if (s.numistaKey.isEmpty) return _numista(context, s);
    if (price != null && !s.isStale(widget.piece)) {
      final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
        icon: const Icon(Icons.schedule), title: Text(t('Este precio es reciente', 'This price is recent')),
        content: Text(t('Se pidió el ${_day(price.at)}, ${agoOf(price.age)}. Tienes puesto renovarlos cada ${daysOf(s.refreshDays)}.\n\n¿Seguro que quieres gastar otra petición? Llevas ${number(s.requests)} de ${number(Numista.allowance)} este mes.',
          'It was asked for on ${_day(price.at)}, ${agoOf(price.age)}. You renew them every ${daysOf(s.refreshDays)}.\n\nAre you sure you want to use another request? You have used ${number(s.requests)} of ${number(Numista.allowance)} this month.')),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('Cancelar', 'Cancel'))), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('Pedir otra vez', 'Ask again')))]));
      if (yes != true || !mounted) return;
    }
    await _load();
  }

  static String _day(DateTime d) => DateFormat.yMMMd(isEnglish ? 'en' : 'es').format(d);

  /// Unasked, it does not interrupt with a question: it says there is one.
  Future<void> _load({bool auto = false}) async {
    setState(() { busy = true; trouble = null; });
    String? problem;
    try {
      await widget.store.loadPrice(widget.piece, !auto ? _choose : (_) async {
        problem = t('Hay varias parecidas en Numista: pulsa «Ver precio» para elegir la tuya.', 'Numista has several alike: press "Show price" to choose yours.');
        return null;
      });
    } on PriceException catch (e) { problem = e.message; }
    if (mounted) setState(() { busy = false; trouble = problem; });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store, p = widget.piece, price = s.prices[p.key], small = Theme.of(context).textTheme.bodySmall;
    final each = [for (final i in s.itemsOf(p.key)) ?price?.worth(s.valued(i).grade)], mine = each.isEmpty ? null : each.reduce((a, b) => a + b);
    return Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(t('Valor estimado', 'Estimated value') + (p.mint.isEmpty ? '' : ' · ${p.mint}'), style: Theme.of(context).textTheme.titleMedium)),
        if (mine != null) Text(euros(mine), style: Theme.of(context).textTheme.titleLarge),
      ]),
      if (price != null) ...[
        if (price.byGrade.isEmpty) Text(t('Numista aún no tiene precio para esta moneda.', 'Numista has no price for this coin yet.')),
        for (final g in price.shown) if (price.byGrade[g] case final v?) Padding(padding: const EdgeInsets.only(top: 8), child: Row(children: [Expanded(child: Text(_grade(g), style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant))), Text(euros(v), style: Theme.of(context).textTheme.titleSmall)])),
        const SizedBox(height: 12),
        Text('${t('Fuente: Numista', 'Source: Numista')} · N#${price.typeId} · ${price.title}', style: small),
        Text(t('Pedido el ${_day(price.at)}, ${agoOf(price.age)}', 'Asked for on ${_day(price.at)}, ${agoOf(price.age)}'), style: small),
      ],
      if (trouble != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(trouble!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      const SizedBox(height: 12),
      Wrap(spacing: 4, runSpacing: 4, children: [
        FilledButton.tonalIcon(onPressed: busy ? null : _press, icon: busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.euro_rounded, size: 18), label: Text(price == null ? t('Ver precio', 'Show price') : t('Actualizar precio', 'Refresh price'))),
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

  bool busy = false;

  /// Runs something that needs the network, one at a time, and says so when there is none.
  Future<void> online(Future<void> Function() body) async {
    if (busy) return;
    setState(() => busy = true);
    try { await body(); } on LiveException { say(t('No se ha podido conectar. Inténtalo otra vez.', 'Could not connect. Try again.')); } finally { if (mounted) setState(() => busy = false); }
  }

  Future<bool> ask(String title, String text, String yes) async => await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: Text(title), content: Text(text), actions: [
    TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('Cancelar', 'Cancel'))), TextButton(onPressed: () => Navigator.pop(c, true), child: Text(yes))])) ?? false;

  Future<void> start() async {
    if (await ask(t('¿Compartir tu colección?', 'Share your collection?'), t(
      'Se subirán tu nombre, las monedas que tienes y su estado, cifrados con tu ID. Las verá cualquiera que tenga ese ID. No se suben tus fotos, tus notas ni de dónde vino cada moneda.',
      'Your name, the coins you have and their condition are uploaded, encrypted with your ID. Anyone with that ID can see them. Your photos, your notes and where each coin came from are not uploaded.'), t('Compartir', 'Share'))) { await online(s.startSharing); }
  }

  Future<void> stop() async {
    if (await ask(t('¿Dejar de compartir?', 'Stop sharing?'), t('Tu colección se borra de internet y este ID deja de funcionar para siempre. Tus amigos conservan la última copia que vieron.',
      'Your collection is deleted from the internet and this ID stops working for good. Your friends keep the last copy they saw.'), t('Dejar de compartir', 'Stop sharing'))) {
      await online(() async {
        if (!await s.stopSharing()) say(t('Este móvil ya no puede borrar la copia de internet. No se actualizará más, pero quien tenga el ID aún puede verla.', 'This phone can no longer delete the copy online. It will not be updated, but whoever has the ID can still see it.'));
      });
    }
  }

  Future<void> add() async {
    final field = TextEditingController();
    final text = await showDialog<String>(context: context, builder: (c) => AlertDialog(title: Text(t('ID de tu amigo', "Your friend's ID")),
      content: TextField(controller: field, autofocus: true, autocorrect: false, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(hintText: 'XXXXX-XXXXX-XXXXX-XXXXX')),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(t('Cancelar', 'Cancel'))), TextButton(onPressed: () => Navigator.pop(c, field.text), child: Text(t('Añadir', 'Add')))]));
    if (text == null) return;
    final id = ShareId.parse(text);
    if (id == null) return say(t('Ese ID no está completo o tiene algún error', 'That ID is incomplete or mistyped'));
    if ('$id' == '${s.myId}') return say(t('Ese es tu propio ID', 'That is your own ID'));
    await online(() async {
      final who = await s.follow(id);
      say(who == null ? t('Nadie comparte una colección con ese ID', 'Nobody is sharing a collection with that ID') : t('Ya sigues la colección de $who', "You now follow $who's collection"));
    });
  }

  Future<void> refresh() => online(() async {
    final gone = await s.refresh();
    if (gone.isNotEmpty) say(t('Ya no comparte: ${gone.join(', ')}. Ves su última copia.', 'No longer sharing: ${gone.join(', ')}. You see their last copy.'));
  });

  @override
  Widget build(BuildContext context) => RefreshIndicator(onRefresh: refresh, child: ListView(padding: _page(context), physics: const AlwaysScrollableScrollPhysics(), children: [
    PageTitle(t('Amigos', 'Friends')),
    if (busy) const Padding(padding: EdgeInsets.only(bottom: 12), child: LinearProgressIndicator()),
    SectionTitle(t('Compartir mi colección', 'Share my collection')),
    TextField(controller: name, maxLength: 40, onChanged: s.setName, decoration: InputDecoration(counterText: '', labelText: t('Tu nombre, como lo verá tu amigo', 'Your name, as your friend will see it'))),
    const SizedBox(height: 12),
    if (s.myId == null) ...[
      FilledButton.icon(onPressed: s.name.isEmpty || busy ? null : start, icon: const Icon(Icons.share), label: Text(t('Crear mi ID para compartir', 'Create my ID to share'))),
      Note(t('Quien tenga tu ID verá siempre tu colección al día, sin poder cambiarla.', 'Whoever has your ID always sees your collection up to date, and cannot change it.')),
    ] else Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
      Text(t('Mi ID', 'My ID'), style: Theme.of(context).textTheme.bodySmall),
      SelectableText('${s.myId}', style: Theme.of(context).textTheme.titleLarge),
      Text(s.unsent ? t('Hay cambios sin subir: se enviarán en cuanto haya conexión.', 'Some changes are not uploaded yet: they go as soon as there is a connection.') : t('Tus amigos ven tu colección al día.', 'Your friends see your collection up to date.'), style: Theme.of(context).textTheme.bodySmall),
      Wrap(spacing: 8, children: [
        FilledButton.icon(onPressed: () => SharePlus.instance.share(ShareParams(text: t('Mira mi colección de monedas de euro en Euromania. Mi ID: ${s.myId}', 'See my euro coin collection in Euromania. My ID: ${s.myId}'), sharePositionOrigin: const Rect.fromLTWH(0, 0, 200, 200))), icon: const Icon(Icons.share), label: Text(t('Enviar mi ID', 'Send my ID'))),
        TextButton.icon(onPressed: () async { await Clipboard.setData(ClipboardData(text: '${s.myId}')); say(t('ID copiado', 'ID copied')); }, icon: const Icon(Icons.copy), label: Text(t('Copiar', 'Copy'))),
        TextButton(onPressed: busy ? null : stop, child: Text(t('Dejar de compartir', 'Stop sharing'))),
      ]),
    ])),
    const SizedBox(height: gapL),
    SectionTitle(t('Colecciones de amigos', "Friends' collections")),
    FilledButton.tonalIcon(onPressed: busy ? null : add, icon: const Icon(Icons.person_add_alt_1_rounded, size: 20), label: Text(t('Añadir amigo por su ID', 'Add a friend by ID'))),
    Note(s.friends.isEmpty ? t('Pide a tu amigo su ID y verás aquí sus monedas.', "Ask your friend for their ID and you'll see their coins here.") : t('Desliza hacia abajo para actualizar.', 'Pull down to refresh.')),
    for (final f in s.friends) Padding(padding: const EdgeInsets.only(top: gapS), child: _friend(f)),
    const SizedBox(height: gapL),
    Text(t('Sin conexión también puedes pasar la colección de hoy en un archivo.', 'Without a connection you can also pass today\'s collection as a file.'), style: Theme.of(context).textTheme.bodySmall),
    Wrap(spacing: 8, children: [TextButton(onPressed: s.name.isEmpty ? null : send, child: Text(t('Enviar archivo', 'Send a file'))), TextButton(onPressed: receive, child: Text(t('Abrir archivo', 'Open a file')))]),
  ]));

  Widget _friend(Friend f) {
    final p = Progress.of(s.slots, f.pieces), small = Theme.of(context).textTheme.bodySmall;
    // What each one could give the other: a spare here that is a gap there.
    final give = s.slots.where((x) => x.shown(Show.repeated, s.owned) && x.count(f.pieces) == 0).length;
    final get = s.slots.where((x) => x.shown(Show.repeated, f.pieces) && x.count(s.owned) == 0).length;
    final date = DateFormat.yMMMd(isEnglish ? 'en' : 'es').format(DateTime.fromMillisecondsSinceEpoch(f.sentAt));
    return Box(
      onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => FriendPage(s, f))),
      child: Row(children: [
        Container(width: 44, height: 44, margin: const EdgeInsets.only(right: 14), alignment: Alignment.center, decoration: BoxDecoration(color: Theme.of(context).colorScheme.primaryContainer, shape: BoxShape.circle),
          child: ExcludeSemantics(child: Text(f.name.isEmpty ? '?' : f.name.characters.first.toUpperCase(), textScaler: TextScaler.noScaling, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Theme.of(context).colorScheme.onPrimaryContainer)))),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(f.code == null ? '${f.name} · ${t('archivo', 'file')}' : f.name, style: Theme.of(context).textTheme.titleMedium),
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
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Row(spacing: 12, children: [Expanded(child: _bar(p.fraction)), Text('${number(p.have)} / ${number(p.total)}', style: Theme.of(context).textTheme.bodySmall)])),
        Expanded(child: Explorer(widget.store, filters, friend: widget.friend)),
      ])),
    );
  }
}

class SettingsView extends StatelessWidget {
  const SettingsView(this.store, {super.key});
  final Store store;

  Future<void> _pictures(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context); void say(String s) => messenger.showSnackBar(SnackBar(content: Text(s)));
    try {
      final f = await openFile(); if (f == null) return;
      if (await f.length() > 200000000) { say(t('Ese archivo es demasiado grande', 'That file is too large')); return; }
      say(t('Cargando fotos…', 'Loading pictures…'));
      final n = await store.loadPictures(await f.readAsBytes()); messenger.clearSnackBars();
      say(n == 0 ? t('Ese archivo no tiene fotos de Euromania', 'That file has no Euromania pictures') : t('${number(n)} fotos cargadas', '${number(n)} pictures loaded'));
    } catch (_) { say(t('No se ha podido abrir el archivo', 'The file could not be opened')); }
  }

  List<Widget> _update(BuildContext context) {
    final due = store.due, small = Theme.of(context).textTheme.bodySmall;
    return [
      const SizedBox(height: 8),
      if (store.updating) ...[
        Text(t('Actualizando ${store.updated} de ${store.toUpdate}…', 'Updating ${store.updated} of ${store.toUpdate}…')), const SizedBox(height: 6),
        _bar(store.toUpdate == 0 ? 0 : store.updated / store.toUpdate),
        Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: store.stopUpdate, child: Text(t('Parar', 'Stop')))),
      ] else ...[
        Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: due.isEmpty ? null : () => _updateAll(context), icon: const Icon(Icons.sync), label: Text(t('Actualizar los precios de mi colección', 'Update the prices of my collection')))),
        const SizedBox(height: 4),
        Text(due.isEmpty ? t('Los precios de tu colección están al día.', 'The prices of your collection are up to date.')
          : store.updatePending ? t('Quedan ${due.length}: siguen solos cuando abras la app otro día.', '${due.length} left: they go on by themselves when you open the app another day.')
          : t('${due.length} sin precio o con uno de ${daysOf(store.refreshDays)} o más.', '${due.length} without a price or with one ${daysOf(store.refreshDays)} old or more.'), style: small),
      ],
      if (store.unplaced.isNotEmpty) Text(t('${store.unplaced.length} no se han podido identificar solas: ábrelas y pulsa «Ver precio».', '${store.unplaced.length} could not be identified: open them and press "Show price".'), style: small),
    ];
  }

  /// Asks twice: it spends an allowance that does not come back until next month.
  Future<void> _updateAll(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context), due = store.due, cost = store.cost(due), days = (cost / Store.perDay).ceil();
    Future<bool> ask(IconData icon, String title, String text, String yes) async => context.mounted && (await showDialog<bool>(context: context, builder: (c) => AlertDialog(icon: Icon(icon), title: Text(title), content: Text(text), actions: [
      TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('Cancelar', 'Cancel'))), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes))])) ?? false);
    final first = await ask(Icons.warning_amber, due.length == 1 ? t('¿Actualizar 1 moneda?', 'Update 1 coin?') : t('¿Actualizar ${due.length} monedas?', 'Update ${due.length} coins?'),
      t('Gastará unas ${number(cost)} peticiones. Este mes llevas ${number(store.requests)} de ${number(Numista.allowance)}.', 'It will use about ${number(cost)} requests. This month you have used ${number(store.requests)} of ${number(Numista.allowance)}.')
        + (days > 1 ? t('\n\nSe reparten en unos $days días, ${Store.perDay} al día como mucho.', '\n\nThey are spread over about $days days, at most ${Store.perDay} a day.') : ''), t('Continuar', 'Continue'));
    if (!first || !await ask(Icons.help_outline, t('¿Seguro?', 'Are you sure?'), t('Las peticiones gastadas no se recuperan hasta el mes que viene.', 'Requests used do not come back until next month.'), t('Sí, actualizar', 'Yes, update'))) return;
    final problem = await store.updateCollection();
    if (problem != null) messenger.showSnackBar(SnackBar(content: Text(problem.message)));
  }

  Future<void> _days(BuildContext context) async {
    final field = TextEditingController(text: '${store.refreshDays}')..selection = TextSelection(baseOffset: 0, extentOffset: '${store.refreshDays}'.length);
    int? read() { final n = int.tryParse(field.text); return n != null && n >= 1 && n <= Store.maxRefreshDays ? n : null; }
    final v = await showDialog<int>(context: context, builder: (c) => StatefulBuilder(builder: (c, redraw) => AlertDialog(
      title: Text(t('Días hasta renovar un precio', 'Days until a price is renewed')),
      content: TextField(controller: field, autofocus: true, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], onChanged: (_) => redraw(() {}),
        decoration: InputDecoration(suffixText: t('días', 'days'), helperText: t('De 1 a ${Store.maxRefreshDays}. Con menos días se gastan más peticiones.', 'From 1 to ${Store.maxRefreshDays}. Fewer days use more requests.'), helperMaxLines: 3)),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(t('Cancelar', 'Cancel'))), TextButton(onPressed: read() == null ? null : () => Navigator.pop(c, read()), child: Text(t('Guardar', 'Save')))])));
    if (v != null) await store.setRefreshDays(v);
  }


  @override
  Widget build(BuildContext context) => ListView(padding: _page(context), children: [
    PageTitle(t('Ajustes', 'Settings')),
    // In both languages and first, to be found by whoever does not read the one it is in.
    SectionTitle(t('Idioma · Language', 'Language · Idioma')),
    ValueListenableBuilder(valueListenable: language, builder: (_, picked, _) => Segments<String?>(value: picked, onChanged: store.setLanguage,
      options: [(null, t('El del móvil', "Phone's"), t('El idioma del móvil', "The phone's language")), ('es', 'Español', 'Español'), ('en', 'English', 'English')])),
    const SizedBox(height: gapL),
    SectionTitle(t('Qué cuenta como una moneda', 'What counts as one coin')),
    RadioGroup<CountBy>(groupValue: store.countBy, onChanged: (v) { if (v != null) store.setCountBy(v); }, child: Group(children: [
      RadioListTile(value: CountBy.design, title: Text(t('Por diseño', 'By design')), subtitle: Text(t('Con una basta, sea del año o la ceca que sea.', 'One is enough, whatever its year or mint.'))),
      RadioListTile(value: CountBy.yearAndMint, title: Text(t('Por diseño, año y ceca', 'By design, year and mint')), subtitle: Text(t('Cada año y cada ceca alemana es un hueco distinto.', 'Every year and every German mint is its own gap.'))),
    ])),
    Note(t('Puedes cambiarlo cuando quieras: no se pierde ninguna moneda.', 'Change it whenever you like: no coin is lost.')),
    const SizedBox(height: gapL),
    SectionTitle(t('Cómo guardar mis monedas', 'How to keep my coins')),
    RadioGroup<bool>(groupValue: store.profiles, onChanged: (v) { if (v != null) store.setProfiles(v); }, child: Group(children: [
      RadioListTile(value: true, title: Text(t('Una ficha por moneda', 'Details for each coin')), subtitle: Text(t('Cada una con su ID, como «2006 ES #1», su estado, fotos y procedencia.', 'Each with its ID, like "2006 ES #1", its condition, photos and origin.'))),
      RadioListTile(value: false, title: Text(t('Solo la cantidad', 'Only the quantity')), subtitle: Text(t('Botones de más y menos. Para su valor se cuentan como circuladas.', 'Plus and minus buttons. They are valued as circulated.'))),
    ])),
    Note(t('Puedes cambiarlo cuando quieras: las fichas que ya tengas se conservan.', 'Change it whenever you like: the details you already have are kept.')),
    const SizedBox(height: gapL),
    SectionTitle(t('Qué colecciono', 'What I collect')),
    WhatICollect(store, value: store.visible),
    Note(t('Las demás se esconden en Explorar, Mi colección y Amigos. Si tienes alguna no se borra, y sigue contando en Analíticas.', 'The rest are hidden in Explore, Collection and Friends. Any you have are not deleted, and still count in Analytics.')),
    const SizedBox(height: gapL),
    SectionTitle(t('Precios', 'Prices'), trailing: IconButton(tooltip: t('Qué es Numista y cómo conseguir la clave', 'What Numista is and how to get the key'), icon: const Icon(Icons.info_outline), onPressed: () => _numista(context, store))),
    Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(store.numistaKey.isEmpty ? t('Para ver cuánto vale cada moneda hace falta una clave gratuita de Numista. Te explicamos cómo sacarla.', 'Seeing what each coin is worth takes a free Numista key. Here is how to get it.')
      : t('La clave de Numista está guardada en este móvil.', 'The Numista key is saved on this phone.')),
    const SizedBox(height: 8),
    Wrap(spacing: 8, runSpacing: 8, children: [
      if (store.numistaKey.isEmpty) FilledButton.icon(onPressed: () => _numista(context, store), icon: const Icon(Icons.auto_stories), label: Text(t('Cómo conseguir la clave', 'How to get the key'))),
      OutlinedButton.icon(onPressed: () => askNumistaKey(context, store), icon: const Icon(Icons.key), label: Text(store.numistaKey.isEmpty ? t('Ya la tengo', 'I have it') : t('Cambiar o quitar la clave', 'Change or remove the key'))),
    ]),
    if (store.numistaKey.isNotEmpty) ...[
      const SizedBox(height: 12),
      Text(t('Peticiones a Numista este mes: ${number(store.requests)} de ${number(Numista.allowance)}', 'Requests to Numista this month: ${number(store.requests)} of ${number(Numista.allowance)}'), style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 8), _bar((store.requests / Numista.allowance).clamp(0, 1).toDouble()), const SizedBox(height: 4),
      Text(t('Cuenta las de este móvil y vuelve a cero cada mes.', 'Counts those from this phone and starts again each month.'), style: Theme.of(context).textTheme.bodySmall),
    ],
    if (store.numistaKey.isNotEmpty) ListTile(contentPadding: EdgeInsets.zero, onTap: () => _days(context), trailing: const Icon(Icons.edit),
      title: Text(t('Renovar los precios cada ${daysOf(store.refreshDays)}', 'Renew prices every ${daysOf(store.refreshDays)}')),
      subtitle: Text(t('Un precio más reciente no se vuelve a pedir sin avisarte.', 'A newer price is not asked for again without telling you.'))),
    SwitchListTile(contentPadding: EdgeInsets.zero, value: store.autoPrice, onChanged: store.numistaKey.isEmpty ? null : store.setAutoPrice,
      title: Text(t('Pedir el precio al abrir una moneda', 'Get the price when opening a coin')),
      subtitle: Text(t('Sin pulsar «Ver precio». Si ya lo tienes, lo renueva cuando toca. Una moneda nueva gasta unas 3 peticiones; renovarla, 1.', 'Without pressing "Show price". If you already have it, it is renewed when due. A new coin uses about 3 requests; renewing it, 1.'))),
    if (store.numistaKey.isNotEmpty) ..._update(context),
    ])),
    const SizedBox(height: gapL),
    SectionTitle(t('Fotos de las monedas', 'Pictures of the coins')),
    Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Builder(builder: (_) {
        final all = {for (final c in store.coins) c.picture: c}.values, have = all.where(hasPicture).length;
        return Text(t('${number(have)} de ${number(all.length)} diseños con foto. Los demás salen dibujados.', '${number(have)} of ${number(all.length)} designs with a picture. The rest are drawn.'));
      }),
      const SizedBox(height: 12),
      OutlinedButton.icon(onPressed: () => _pictures(context), icon: const Icon(Icons.add_photo_alternate_outlined, size: 20), label: Text(t('Cargar fotos de un archivo', 'Load pictures from a file'))),
    ])),
    const SizedBox(height: gapL),
    UpdateSettings(updates),
    SectionTitle(t('Datos e imágenes', 'Data and pictures')),
    Text(t(
      'Conmemorativas: Banco Central Europeo, que ofrece esta información gratis en ecb.europa.eu. Algunos títulos en español son traducción nuestra.\n\nMonedas corrientes: tiradas de Wikipedia (CC BY-SA 4.0). Faltan los años más recientes de algunos países, y donde pone «solo en carteras» no salió a la calle.\n\nImágenes: Banco Central Europeo, recortadas y con el tono igualado. El diseño de cada cara nacional es de su país emisor. Donde falta la imagen hay una ilustración propia. El gráfico ampliado usa TradingView Lightweight Charts™, © 2025 TradingView, Inc. (tradingview.com). Euromania no tiene relación con el BCE ni con ningún emisor.\n\nCatálogo de diciembre de 2026.',
      'Commemoratives: European Central Bank, which offers this information free of charge at ecb.europa.eu. A few Spanish titles are our translation.\n\nOrdinary coins: mintages from Wikipedia (CC BY-SA 4.0). The latest years are missing for a few countries, and "sets only" means it was not put into circulation.\n\nPictures: European Central Bank, cropped and colour-matched. The design of each national side belongs to its issuing country. Where there is no picture, the illustration is ours. The expanded chart uses TradingView Lightweight Charts™, © 2025 TradingView, Inc. (tradingview.com). Euromania is not affiliated with the ECB or any issuer.\n\nCatalogue of December 2026.')),
    const SizedBox(height: 16),
    OutlinedButton(onPressed: () => showLicensePage(context: context, applicationName: 'Euromania'), child: Text(t('Licencias de software', 'Software licences'))),
  ]);
}
