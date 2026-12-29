import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import 'coin_art.dart';
import 'domain.dart';
import 'store.dart';

const _green = Color(0xFF1F7A4D);

class Filters {
  String query = '';
  Scope scope = Scope.all;
  Show show = Show.all;
  String? country;
}

String scopeName(Scope s) => switch (s) { Scope.all => t('Todas', 'All'), Scope.commemorative => t('Conmemorativas', 'Commemorative'), Scope.ordinary => t('Corrientes', 'Ordinary') };
String showName(Show s, {bool friend = false}) => switch (s) { Show.all => t('Todas', 'All'), Show.owned => friend ? t('Tiene', 'Owned') : t('Tengo', 'Owned'), Show.missing => friend ? t('Le faltan', 'Missing') : t('Me faltan', 'Missing'), Show.repeated => t('Repetidas', 'Repeated') };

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

  void go(String? country, Show show, Scope scope) => setState(() {
    filters..query = ''..country = country..show = show..scope = scope;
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
    final list = s.slots.where((x) => (f.country == null || x.coin.cc == f.country) && x.inScope(f.scope) && x.shown(f.show, owned) && x.matches(f.query)).toList();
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
    final text = MediaQuery.textScalerOf(context);
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 4), child: SearchBar(
        controller: search, hintText: t('País, año o tema', 'Country, year or subject'), leading: const Icon(Icons.search), elevation: const WidgetStatePropertyAll(0),
        onChanged: (v) => change(() => f.query = v),
        trailing: [if (f.query.isNotEmpty) IconButton(tooltip: t('Borrar', 'Clear'), icon: const Icon(Icons.close), onPressed: () { search.clear(); change(() => f.query = ''); })],
      )),
      Align(alignment: Alignment.centerLeft, child: SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), child: Row(spacing: 8, children: [
        choice<String?>(f.country == null ? t('País', 'Country') : '${flag(f.country!)} ${countryName(f.country!)}', f.country != null,
          [(null, t('Todos los países', 'All countries')), for (final c in countries) (c, '${flag(c)}  ${countryName(c)}')], (v) => f.country = v),
        choice<Show>(f.show == Show.all ? (friend ? t('Tiene / Faltan', 'Owned / Missing') : t('Tengo / Faltan', 'Owned / Missing')) : showName(f.show, friend: friend), f.show != Show.all, [for (final v in Show.values) (v, showName(v, friend: friend))], (v) => f.show = v),
        choice<Scope>(f.scope == Scope.all ? t('Tipo', 'Type') : scopeName(f.scope), f.scope != Scope.all, [for (final v in Scope.values) (v, scopeName(v))], (v) => f.scope = v),
      ]))),
      Expanded(child: list.isEmpty
        ? Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(t('Ninguna moneda con estos filtros', 'No coins match these filters'), textAlign: TextAlign.center)))
        : LayoutBuilder(builder: (_, box) {
            const gap = 8.0, side = 12.0;
            final columns = ((box.maxWidth - 2 * side + gap) / (112 + gap)).floor().clamp(2, 12);
            final cell = (box.maxWidth - 2 * side - gap * (columns - 1)) / columns;
            return CustomScrollView(controller: scroll, keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, slivers: [
              for (final y in years) ...[
                SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), child: Text('$y  ·  ${number(byYear[y]!.length)}', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)))),
                SliverPadding(padding: const EdgeInsets.symmetric(horizontal: side), sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, mainAxisSpacing: gap, crossAxisSpacing: gap, mainAxisExtent: cell + 8 + text.scale(54)),
                  itemCount: byYear[y]!.length, itemBuilder: (_, i) => _Card(s, byYear[y]![i], owned, widget.friend))),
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
  final void Function(String? country, Show show, Scope scope) go;
  @override
  State<CollectionView> createState() => _CollectionViewState();
}

class _CollectionViewState extends State<CollectionView> {
  Scope scope = Scope.commemorative;
  @override
  Widget build(BuildContext context) {
    final owned = widget.store.owned, colors = Theme.of(context).colorScheme;
    final list = widget.store.slots.where((s) => s.inScope(scope)).toList(), total = Progress.of(list, owned);
    final repeated = list.where((s) => s.shown(Show.repeated, owned)).length;
    final groups = <String, List<Slot>>{};
    for (final s in list) { (groups[s.coin.cc] ??= []).add(s); }
    final countries = [for (final g in groups.entries) (g.key, Progress.of(g.value, owned))]
      ..sort((a, b) { final d = b.$2.fraction.compareTo(a.$2.fraction); return d != 0 ? d : fold(countryName(a.$1)).compareTo(fold(countryName(b.$1))); });
    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 8, children: [for (final s in Scope.values) ChoiceChip(label: Text(scopeName(s)), selected: scope == s, showCheckmark: false, onSelected: (_) => setState(() => scope = s))]),
      const SizedBox(height: 8),
      _Box(color: colors.primaryContainer, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${number(total.have)} / ${number(total.total)}', style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 12), _bar(total.fraction, height: 8), const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          ActionChip(label: Text(t('Me faltan ${number(total.total - total.have)}', 'Missing ${number(total.total - total.have)}')), onPressed: () => widget.go(null, Show.missing, scope)),
          ActionChip(label: Text(t('Repetidas ${number(repeated)}', 'Repeated ${number(repeated)}')), onPressed: () => widget.go(null, Show.repeated, scope)),
        ]),
      ])),
      for (final (cc, p) in countries) Padding(padding: const EdgeInsets.only(top: 8), child: _Box(onTap: () => widget.go(cc, Show.all, scope), child: Row(spacing: 12, children: [
        Text(flag(cc), style: const TextStyle(fontSize: 24)),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [Text(countryName(cc), style: const TextStyle(fontWeight: FontWeight.w600)), _bar(p.fraction)])),
        Text('${p.have}/${p.total}'),
      ]))),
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
    final c = slot.coin, text = Theme.of(context).textTheme, one = slot.pieces.length == 1 ? slot.pieces.first : null;
    // For one mint of a German commemorative only the total of the five is known.
    final own = one != null ? one.mintage : c.mintage;
    final mintage = own ?? (c.commemorative ? c.mintage : null);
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
            fact(five ? t('Tirada (5 cecas)', 'Mintage (5 mints)') : t('Tirada', 'Mintage'), mintage != null ? number(mintage) : c.setsOnly ? t('Solo en carteras', 'Sets only') : t('Sin dato', 'Unknown')),
            if (rarity(mintage) case final r?) fact(t('Rareza por tirada', 'Rarity by mintage'), rarityName(r)),
          ] else fact(t('Años con este diseño', 'Years of this design'), '${slot.years.length}'),
          if (mints.isNotEmpty) fact(mints.length == 1 ? t('Ceca', 'Mint') : t('Cecas', 'Mints'), mints.map(_mint).join(', ')),
        ])),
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
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
    _title(context, t('Qué cuenta como una moneda', 'What counts as one coin')), const SizedBox(height: 4),
    RadioGroup<CountBy>(groupValue: store.countBy, onChanged: (v) { if (v != null) store.setCountBy(v); }, child: Column(children: [
      RadioListTile(value: CountBy.design, title: Text(t('Por diseño', 'By design')), subtitle: Text(t('Con una basta, sea del año o la ceca que sea.', 'One is enough, whatever its year or mint.'))),
      RadioListTile(value: CountBy.yearAndMint, title: Text(t('Por diseño, año y ceca', 'By design, year and mint')), subtitle: Text(t('Cada año y cada ceca alemana es un hueco distinto.', 'Every year and every German mint is its own gap.'))),
    ])),
    Text(t('Puedes cambiarlo cuando quieras: no se pierde ninguna moneda.', 'Change it whenever you like: no coin is lost.'), style: Theme.of(context).textTheme.bodySmall),
    const Divider(height: 32),
    _title(context, t('Datos e imágenes', 'Data and pictures')), const SizedBox(height: 8),
    Text(t(
      'Conmemorativas: Banco Central Europeo, que ofrece esta información gratis en ecb.europa.eu. Algunos títulos en español son traducción nuestra.\n\nMonedas corrientes: tiradas de Wikipedia (CC BY-SA 4.0). En varios países faltan los años más recientes.\n\nImágenes: Banco Central Europeo, recortadas y con el tono igualado. El diseño de cada cara nacional es de su país emisor. Donde falta la imagen hay una ilustración propia. Euromania no tiene relación con el BCE ni con ningún emisor.\n\nCatálogo de diciembre de 2026.',
      'Commemoratives: European Central Bank, which offers this information free of charge at ecb.europa.eu. A few Spanish titles are our translation.\n\nOrdinary coins: mintages from Wikipedia (CC BY-SA 4.0). The latest years are missing for several countries.\n\nPictures: European Central Bank, cropped and colour-matched. The design of each national side belongs to its issuing country. Where there is no picture, the illustration is ours. Euromania is not affiliated with the ECB or any issuer.\n\nCatalogue of December 2026.')),
    const SizedBox(height: 16),
    OutlinedButton(onPressed: () => showLicensePage(context: context, applicationName: 'Euromania'), child: Text(t('Licencias de software', 'Software licences'))),
  ]);
}
