import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'backup_view.dart';
import 'coin_art.dart';
import 'domain.dart';
import 'items.dart';
import 'numista_page.dart';
import 'own.dart';
import 'photos.dart';
import 'prices.dart';
import 'store.dart';
import 'style.dart';

String coinsOf(int n) => n == 1 ? t('1 moneda', '1 coin') : t('${number(n)} monedas', '${number(n)} coins');

/// The main photo of a coin or, without one, a blank of its metal.
class OwnFace extends StatelessWidget {
  const OwnFace(this.store, this.coin, {super.key});
  final Store store;
  final OwnCoin? coin;
  @override
  Widget build(BuildContext context) {
    if (coin?.photos.firstOrNull case final p?) return CoinPhoto(store.photo(p));
    final (light, dark) = switch (coin?.metal) {
      'gold' => (const Color(0xFFF1D27A), const Color(0xFFB98A24)), 'copper' => (const Color(0xFFE0A27C), const Color(0xFF9A5B36)), _ => (const Color(0xFFE4E8ED), const Color(0xFF9AA5B1)) };
    return AspectRatio(aspectRatio: 1, child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [light, dark])),
      child: FractionallySizedBox(widthFactor: 0.5, heightFactor: 0.5, child: FittedBox(child: Icon(Icons.photo_camera_outlined, color: Colors.black.withValues(alpha: 0.45))))));
  }
}

/// My own collections, under the euro one.
class OwnCollections extends StatelessWidget {
  const OwnCollections(this.store, {super.key});
  final Store store;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme, colors = Theme.of(context).colorScheme;
    Future<void> create() async {
      final navigator = Navigator.of(context), name = await askName(context, t('Nueva colección', 'New collection'), t('Crear', 'Create'), ideas: true);
      if (name == null) return;
      final c = await store.createCollection(name);
      await navigator.push(MaterialPageRoute<void>(builder: (_) => OwnCollectionPage(store, c.id)));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(t('Mis otras colecciones', 'My other collections')),
      Group(inset: 72, children: [
        for (final c in store.ownCollections) () {
          final coins = store.coinsOf(c.id), have = coins.fold(0, (n, x) => n + x.count), worth = coins.fold(0.0, (n, x) => n + x.worth);
          return InkWell(onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => OwnCollectionPage(store, c.id))), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: Row(spacing: 12, children: [
            SizedBox(width: 44, child: OwnFace(store, coins.where((x) => x.photos.isNotEmpty).firstOrNull ?? coins.firstOrNull)),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(c.name, style: text.titleSmall), Text([coinsOf(have), if (worth > 0) euros(worth)].join(' · '), style: text.bodySmall)])),
            Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant),
          ])));
        }(),
        InkWell(onTap: create, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: Row(spacing: 12, children: [
          Container(width: 44, height: 44, decoration: BoxDecoration(color: colors.primaryContainer, shape: BoxShape.circle), child: Icon(Icons.add_rounded, color: colors.primary)),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t('Crear una colección', 'Create a collection'), style: text.titleSmall?.copyWith(color: colors.primary)),
            if (store.ownCollections.isEmpty) Text(t('Pesetas, plata, otros países… con tus propias monedas y fotos', 'Pesetas, silver, other countries… with your own coins and photos'), style: text.bodySmall)])),
        ]))),
      ]),
    ]);
  }
}

Future<String?> askName(BuildContext context, String title, String action, {String now = '', bool ideas = false}) => showDialog<String>(context: context, builder: (_) => _NameDialog(title, action, now, ideas));

class _NameDialog extends StatefulWidget {
  const _NameDialog(this.title, this.action, this.now, this.ideas);
  final String title, action, now;
  final bool ideas;
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final name = TextEditingController(text: widget.now);
  @override
  void dispose() { name.dispose(); super.dispose(); }
  void done() { final v = name.text.trim(); if (v.isNotEmpty) Navigator.pop(context, v); }
  @override
  Widget build(BuildContext context) => AlertDialog(scrollable: true, title: Text(widget.title), content: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, spacing: 12, children: [
    TextField(controller: name, autofocus: true, maxLength: 60, textCapitalization: TextCapitalization.sentences, onSubmitted: (_) => done(), decoration: InputDecoration(labelText: t('Nombre', 'Name'), counterText: '', fillColor: Theme.of(context).colorScheme.surfaceContainerHighest)),
    if (widget.ideas) Wrap(spacing: 8, runSpacing: 4, children: [for (final x in [t('Pesetas', 'Pesetas'), t('Monedas de plata', 'Silver coins'), t('Otros países', 'Other countries')])
      ActionChip(label: Text(x), onPressed: () => name.value = TextEditingValue(text: x, selection: TextSelection.collapsed(offset: x.length)))]),
  ]), actions: [
    TextButton(onPressed: () => Navigator.pop(context), child: Text(t('Cancelar', 'Cancel'))),
    ListenableBuilder(listenable: name, builder: (_, _) => TextButton(onPressed: name.text.trim().isEmpty ? null : done, child: Text(widget.action))),
  ]);
}

enum _Shown { all, have, missing }

/// One of my own collections: its coins, to look through, add to and change.
class OwnCollectionPage extends StatefulWidget {
  const OwnCollectionPage(this.store, this.id, {super.key});
  final Store store;
  final String id;
  @override
  State<OwnCollectionPage> createState() => _OwnCollectionPageState();
}

class _OwnCollectionPageState extends State<OwnCollectionPage> {
  Store get s => widget.store;
  final search = TextEditingController();
  var order = OwnOrder.added;
  var shown = _Shown.all;

  @override
  void dispose() { search.dispose(); super.dispose(); }

  void open([OwnCoin? coin]) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => OwnCoinPage(s, widget.id, coin: coin)));

  Future<void> rename(OwnCollection c) async {
    final name = await askName(context, t('Cambiar el nombre', 'Rename'), t('Guardar', 'Save'), now: c.name);
    if (name != null) await s.saveCollection(c.renamed(name));
  }

  Future<void> remove(OwnCollection c) async {
    final navigator = Navigator.of(context), n = s.coinsOf(c.id).length;
    if (!await confirm(context, n == 0 ? t('¿Borrar «${c.name}»?', 'Delete “${c.name}”?') : t('¿Borrar «${c.name}»? Se borran también ${n == 1 ? 'su moneda' : 'sus $n monedas'} y sus fotos.', 'Delete “${c.name}”? Its ${coinsOf(n)} and photos are deleted too.'))) return;
    navigator.pop();
    await s.deleteCollection(c.id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([s, search]), builder: (context, _) {
    final c = s.ownCollections.where((x) => x.id == widget.id).firstOrNull;
    if (c == null) return const Scaffold();
    final text = Theme.of(context).textTheme, all = s.coinsOf(c.id), missing = all.where((x) => x.count == 0).length, view = missing == 0 ? _Shown.all : shown;
    final list = sorted(all.where((x) => switch (view) { _Shown.all => true, _Shown.have => x.count > 0, _Shown.missing => x.count == 0 } && x.matches(search.text.trim())), order);
    final worth = all.fold(0.0, (n, x) => n + x.worth);
    return Scaffold(
      appBar: AppBar(title: Text(c.name), actions: [
        if (all.length > 1) PopupMenuButton<OwnOrder>(tooltip: t('Ordenar', 'Sort'), icon: const Icon(Icons.swap_vert_rounded), initialValue: order, onSelected: (v) => setState(() => order = v), itemBuilder: (_) => [
          for (final (v, name) in [(OwnOrder.added, t('Últimas añadidas', 'Last added')), (OwnOrder.year, t('Por año', 'By year')), (OwnOrder.name, t('Por nombre', 'By name')), (OwnOrder.value, t('Por valor', 'By value'))]) PopupMenuItem(value: v, child: Text(name))]),
        PopupMenuButton<VoidCallback>(tooltip: t('Más', 'More'), onSelected: (f) => f(), itemBuilder: (_) => [
          PopupMenuItem(value: () => saveBackup(context, s, collection: c.id, title: c.name), child: Text(t('Guardar en un archivo', 'Save to a file'))),
          PopupMenuItem(value: () => rename(c), child: Text(t('Cambiar el nombre', 'Rename'))), PopupMenuItem(value: () => remove(c), child: Text(t('Borrar la colección', 'Delete the collection')))]),
      ]),
      floatingActionButton: FloatingActionButton.extended(onPressed: open, icon: const Icon(Icons.add_rounded), label: Text(t('Añadir moneda', 'Add coin'))),
      body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
        if (all.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24), child: Column(spacing: 16, children: [
          SizedBox(width: 96, child: OwnFace(s, null)), Text(t('Aún no hay monedas. Añade la primera con su foto y los datos que quieras.', 'No coins yet. Add the first one with its photo and whatever details you want.'), textAlign: TextAlign.center)]))
        else ...[
          Padding(padding: const EdgeInsets.only(left: 4, bottom: 12), child: Text([coinsOf(all.fold(0, (n, x) => n + x.count)), if (missing > 0) t('$missing por conseguir', '$missing to get'), if (worth > 0) euros(worth)].join(' · '), style: text.bodyMedium)),
          if (missing > 0) ...[
            Segments(options: [for (final (v, name) in [(_Shown.all, t('Todas', 'All')), (_Shown.have, t('Tengo', 'Have')), (_Shown.missing, t('Me faltan', 'Missing'))]) (v, name, name)], value: view, onChanged: (v) => setState(() => shown = v)),
            const SizedBox(height: 12)],
          if (all.length > 5) ...[
            TextField(controller: search, textInputAction: TextInputAction.search, decoration: InputDecoration(hintText: t('Buscar en esta colección', 'Search this collection'), prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: search.text.isEmpty ? null : IconButton(tooltip: t('Borrar', 'Clear'), onPressed: search.clear, icon: const Icon(Icons.close_rounded)))),
            const SizedBox(height: 12)],
          if (list.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text(t('No hay ninguna moneda así.', 'No coin matches.'), textAlign: TextAlign.center))
          else Group(inset: 88, children: [for (final x in list) InkWell(onTap: () => open(x), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: Row(spacing: 12, children: [
            SizedBox(width: 60, child: Opacity(opacity: x.count == 0 ? 0.4 : 1, child: OwnFace(s, x))),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${x.name}${x.count > 1 ? '  ×${x.count}' : ''}', style: text.titleSmall),
              if (x.summary.isNotEmpty) Text(x.summary, style: text.bodySmall), if (x.count == 0) Text(t('Me falta', 'Missing'), style: text.bodySmall)])),
            if (x.value != null) Text(euros(x.count == 0 ? x.value! : x.worth), style: text.titleSmall),
          ])))]),
        ],
      ])),
    );
  });
}

/// To describe a coin, new or not. Nothing is kept until it is saved.
class OwnCoinPage extends StatefulWidget {
  const OwnCoinPage(this.store, this.collection, {super.key, this.coin});
  final Store store;
  final String collection;
  final OwnCoin? coin;
  @override
  State<OwnCoinPage> createState() => _OwnCoinPageState();
}

class _OwnCoinPageState extends State<OwnCoinPage> {
  Store get s => widget.store;
  OwnCoin? get old => widget.coin;
  late final Map<String, TextEditingController> fields = {for (final e in {
    'name': old?.name, 'country': old?.country, 'year': old?.year, 'mint': old?.mint, 'weight': old?.weight, 'fineness': old?.fineness, 'from': old?.from, 'when': old?.when, 'place': old?.place, 'note': old?.note,
    'numista': old?.numista?.toString(),
    'value': old?.value == null ? '' : old!.value!.toStringAsFixed(2).replaceFirst('.', isEnglish ? '.' : ','),
  }.entries) e.key: TextEditingController(text: e.value ?? '')};
  late var metal = old?.metal ?? '', grade = old?.grade ?? '', count = old?.count ?? 1, collection = widget.collection;

  /// Those already kept by their name, and the new ones by where they are now.
  late var photos = [for (final p in old?.photos ?? const <String>[]) (kept: true, at: p)];
  late final String before = _state;
  bool tried = false, saving = false;

  String get _state => [for (final f in fields.values) f.text.trim(), metal, grade, '$count', collection, for (final p in photos) p.at].join('\u0000');
  String of(String k) => fields[k]!.text.trim();
  File file(({bool kept, String at}) p) => p.kept ? s.photo(p.at) : File(p.at);

  @override
  void initState() {
    super.initState(); before;
    if (old != null && s.wantsOwn(old!)) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) loadPrice(); });
  }
  @override
  void dispose() { for (final f in fields.values) { f.dispose(); } super.dispose(); }

  Future<void> addPhotos() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final more = await pickPhotos(context, s);
      if (mounted) setState(() => photos = [...photos, for (final p in more) (kept: false, at: p)]);
    } catch (_) { photoFailed(messenger); }
  }

  int? get _numista => parseNumista(of('numista'));
  bool get _badNumista => of('numista').isNotEmpty && (_numista == null || yearIn(of('year')) == null);

  /// Whether the number and year are still those saved, which are the ones that can be asked for.
  bool get _same => old?.numista != null && _numista == old!.numista && yearIn(of('year')) == old!.yearNumber;
  Price? get _price => _same ? s.prices[Store.ownKey(old!.id)] : null;

  bool asking = false;
  String? trouble;

  Future<void> loadPrice() async {
    setState(() { asking = true; trouble = null; });
    String? problem;
    try { await s.loadOwn(old!.id); } on PriceException catch (e) { problem = e.message; }
    if (mounted) setState(() { asking = false; trouble = problem; });
  }

  /// By hand, as with the euros: a price that is not due yet asks first.
  Future<void> pressPrice() async {
    if (s.numistaKey.isEmpty) { await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => NumistaPage(s))); return; }
    final price = _price;
    if (price != null && !s.isOwnStale(old!) && (!await askAgain(context, s, price) || !mounted)) return;
    await loadPrice();
  }

  bool get _badValue => of('value').isNotEmpty && parseAmount(of('value')) == null;

  Future<void> save() async {
    if (saving) return;
    setState(() => tried = true);
    final messenger = ScaffoldMessenger.of(context), navigator = Navigator.of(context);
    if (of('name').isEmpty || _badValue || _badNumista) {
      messenger..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(of('name').isEmpty ? t('Ponle un nombre a la moneda', 'Give the coin a name') : _badNumista ? t('Revisa el número de Numista y el año', 'Check the Numista number and the year') : t('Revisa el valor: solo números, por ejemplo 12,50', 'Check the value: only numbers, such as 12.50'))));
      return;
    }
    setState(() => saving = true);
    try {
      await s.saveCoin(OwnCoin(old?.id ?? newId(), collection, old?.added ?? DateTime.now().millisecondsSinceEpoch, of('name'), country: of('country'), year: of('year'), mint: of('mint'), metal: metal, weight: of('weight'), fineness: of('fineness'),
        grade: grade, from: of('from'), when: of('when'), place: of('place'), note: of('note'), count: count, value: parseAmount(of('value')), numista: _numista), photos);
      navigator.pop();
    } catch (_) {
      if (mounted) setState(() => saving = false);
      messenger.showSnackBar(SnackBar(content: Text(t('No se ha podido guardar la moneda', 'The coin could not be saved'))));
    }
  }

  Future<void> remove() async {
    final navigator = Navigator.of(context);
    if (!await confirm(context, t('¿Borrar esta moneda? Se borran también sus datos y sus fotos.', 'Delete this coin? Its details and photos are deleted too.'))) return;
    navigator.pop();
    await s.deleteCoin(old!.id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget title(String text) => Padding(padding: const EdgeInsets.fromLTRB(4, 26, 4, 10), child: Text(text, style: theme.textTheme.titleMedium));
    Widget field(String k, String label, {String? hint, int lines = 1, TextInputType? keyboard, String? error}) => TextField(controller: fields[k], minLines: lines, maxLines: lines == 1 ? 1 : 8, keyboardType: keyboard, textCapitalization: TextCapitalization.sentences,
      onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: label, hintText: hint, errorText: error));
    Widget pair(Widget a, Widget b) => Padding(padding: const EdgeInsets.only(top: 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [Expanded(child: a), Expanded(child: b)]));
    Widget below(Widget w) => Padding(padding: const EdgeInsets.only(top: 12), child: w);
    Widget chips(Map<String, String> all, String now, ValueChanged<String> set) => Wrap(spacing: 8, runSpacing: 4, children: [
      for (final e in all.entries) ChoiceChip(label: Text(e.value), selected: now == e.key, showCheckmark: false, onSelected: (on) => setState(() => set(on ? e.key : '')))]);
    const decimal = TextInputType.numberWithOptions(decimal: true);
    return PopScope(canPop: saving || _state == before, onPopInvokedWithResult: (left, _) async {
      if (left) return;
      final navigator = Navigator.of(context);
      if (await confirm(context, t('¿Salir sin guardar los cambios?', 'Leave without saving the changes?'), yes: t('Salir', 'Leave'))) navigator.pop();
    }, child: Scaffold(
      appBar: AppBar(title: Text(old == null ? t('Nueva moneda', 'New coin') : t('Editar moneda', 'Edit coin')), actions: [
        if (old != null) IconButton(tooltip: t('Borrar moneda', 'Delete coin'), onPressed: remove, icon: const Icon(Icons.delete_outline)),
      ]),
      bottomNavigationBar: SafeArea(child: Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + MediaQuery.viewInsetsOf(context).bottom), child: FilledButton(onPressed: saving ? null : save, child: Text(t('Guardar', 'Save'))))),
      body: SafeArea(bottom: false, child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PhotoRow(files: [for (final p in photos) file(p)], onAdd: addPhotos, onOpen: (i) { final p = photos[i]; openPhoto(context, file(p), onDelete: () async => setState(() => photos = [for (final x in photos) if (x != p) x]),
          onCover: i == 0 ? null : () => setState(() => photos = [p, for (final x in photos) if (x != p) x])); }),
        if (photos.length > 1) Note(t('La primera es la principal. Toca otra para ponerla en su lugar.', 'The first is the main one. Tap another to put it first.')),
        const SizedBox(height: 16),
        field('name', t('Nombre o valor', 'Name or face value'), hint: t('Por ejemplo, 100 pesetas', 'Such as 100 pesetas'), error: tried && of('name').isEmpty ? t('Hace falta un nombre', 'A name is needed') : null),
        pair(field('country', t('País', 'Country')), field('year', t('Año', 'Year'))),
        title(t('¿Cuántas tengo?', 'How many do I have?')),
        Row(spacing: 12, children: [
          IconButton.filledTonal(tooltip: t('Una menos', 'One fewer'), onPressed: count == 0 ? null : () => setState(() => count--), icon: const Icon(Icons.remove_rounded)),
          Text('$count', style: theme.textTheme.titleLarge),
          IconButton.filledTonal(tooltip: t('Una más', 'One more'), onPressed: count >= 9999 ? null : () => setState(() => count++), icon: const Icon(Icons.add_rounded)),
          Expanded(child: Text(count == 0 ? t('Me falta: la estoy buscando', 'Missing: I am looking for it') : '', style: theme.textTheme.bodySmall)),
        ]),
        if (_price?.worth(grade) case final v?) below(InputDecorator(decoration: InputDecoration(labelText: t('Valor de cada una, en euros', 'Value of each, in euros')), child: Text(euros(v), style: theme.textTheme.bodyLarge)))
        else below(field('value', t('Valor de cada una, en euros', 'Value of each, in euros'), keyboard: decimal, error: tried && _badValue ? t('Solo números, por ejemplo 12,50', 'Only numbers, such as 12.50') : null)),
        below(field('numista', t('Número de Numista', 'Numista number'), hint: t('306975 o el enlace', '306975 or the link'), error: tried && _badNumista ? (_numista == null ? t('Pega el número o el enlace de la moneda', 'Paste the number or the link of the coin') : t('Falta el año de la moneda', 'The year of the coin is missing')) : null)),
        Note(_price != null ? t('Precio de Numista, pedido el ${dayText(_price!.at)}, ${agoOf(_price!.age)}.', 'Numista price, asked for on ${dayText(_price!.at)}, ${agoOf(_price!.age)}.')
          : t('Con él, el valor sale de Numista, como en los euros.', 'With it, the value comes from Numista, as with the euros.')),
        if (trouble != null) Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 0), child: Text(trouble!, style: TextStyle(color: theme.colorScheme.error))),
        if (_same) below(Align(alignment: Alignment.centerLeft, child: FilledButton.tonalIcon(onPressed: asking ? null : pressPrice, icon: asking ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.euro_rounded, size: 18),
          label: Text(_price == null ? t('Ver precio', 'Show price') : t('Actualizar precio', 'Refresh price'))))),
        if (_price != null && _price!.worth(grade) == null) Note(t('Numista no da un valor para este estado: elige «Circulada», «Sin circular» o «BU», o escríbelo tú.', 'Numista gives no value for this condition: choose “Circulated”, “Uncirculated” or “BU”, or write it yourself.')),
        title(t('Estado', 'Condition')), chips(grades, grade, (v) => grade = v),
        title(t('Metal', 'Metal')), chips(metals, metal, (v) => metal = v),
        pair(field('weight', t('Peso (g)', 'Weight (g)'), keyboard: decimal), field('fineness', t('Ley (milésimas)', 'Fineness (‰)'), keyboard: decimal)),
        below(field('mint', t('Ceca', 'Mint'))),
        title(t('Cómo la conseguí', 'How I got it')), field('from', t('¿Quién me la dio o vendió?', 'Who gave or sold it to me?')),
        below(field('when', t('¿Cuándo? Año o fecha', 'When? Year or date'))), below(field('place', t('¿Dónde?', 'Where?'))), below(field('note', t('Notas', 'Notes'), lines: 3)),
        if (s.ownCollections.length > 1) ...[title(t('Colección', 'Collection')), chips({for (final c in s.ownCollections) c.id: c.name}, collection, (v) { if (v.isNotEmpty) collection = v; })],
        Note(t('Solo hace falta el nombre. Se guarda en este móvil y no se comparte con tus amigos.', 'Only the name is needed. It is kept on this phone and not shared with your friends.')),
      ]))),
    ));
  }
}
