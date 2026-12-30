import 'package:material_ui/material_ui.dart';

import 'coin_art.dart';
import 'domain.dart';
import 'items.dart';
import 'photos.dart';
import 'store.dart';

/// The details of one coin of the collection. Everything is optional and kept as it is typed.
class ItemPage extends StatefulWidget {
  const ItemPage(this.store, this.id, {super.key});
  final Store store;
  final String id;
  @override
  State<ItemPage> createState() => _ItemPageState();
}

class _ItemPageState extends State<ItemPage> {
  Store get s => widget.store;
  late final Item first = s.items[widget.id]!;
  late final from = TextEditingController(text: first.from), place = TextEditingController(text: first.place), when = TextEditingController(text: first.when), note = TextEditingController(text: first.note);

  /// The years and mints this coin could be: the ones that share its design.
  late final List<Piece> options = () {
    final coin = s.coins.firstWhere((c) => piecesOf([c]).any((p) => p.key == first.piece));
    return piecesOf(s.coins.where((c) => coin.commemorative ? c.id == coin.id : c.kind == 'reg' && c.cc == coin.cc && c.series == coin.series && c.face == coin.face));
  }();

  @override
  void dispose() { for (final c in [from, place, when, note]) { c.dispose(); } super.dispose(); }

  /// On the latest version, never on the one this page opened with.
  void edit(Item Function(Item) change) { final i = s.items[widget.id]; if (i != null) s.save(change(i)); }

  Future<void> addPhotos() async {
    final messenger = ScaffoldMessenger.of(context);
    try { await s.addPhotos(widget.id, await pickPhotos(context, s)); } catch (_) { photoFailed(messenger); }
  }

  Future<void> remove() async {
    final navigator = Navigator.of(context);
    if (!await confirm(context, t('¿Quitar esta moneda de tu colección? Se borran también sus datos y sus fotos.', 'Remove this coin from your collection? Its details and photos are deleted too.'))) return;
    navigator.pop();
    await s.deleteItem(widget.id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: s, builder: (context, _) {
    final i = s.items[widget.id];
    if (i == null) return const Scaffold();
    final coin = options.firstWhere((p) => p.key == i.piece).coin;
    Widget title(String text) => Padding(padding: const EdgeInsets.fromLTRB(4, 26, 4, 10), child: Text(text, style: Theme.of(context).textTheme.titleMedium));
    Widget chips(Map<String, String> all, String now, Item Function(Item, String) set) => Wrap(spacing: 8, runSpacing: 4, children: [
      for (final e in all.entries) ChoiceChip(label: Text(e.value), selected: now == e.key, showCheckmark: false, onSelected: (on) => edit((x) => set(x, on ? e.key : '')))]);
    Widget field(TextEditingController c, String label, Item Function(Item, String) set, {int lines = 1}) => Padding(padding: const EdgeInsets.only(top: 12), child: TextField(
      controller: c, minLines: lines, maxLines: lines == 1 ? 1 : 8, textCapitalization: TextCapitalization.sentences, onChanged: (v) => edit((x) => set(x, v.trim())),
      decoration: InputDecoration(labelText: label)));
    return Scaffold(
      appBar: AppBar(title: Text(s.nameOf(i)), actions: [IconButton(tooltip: t('Quitar de mi colección', 'Remove from my collection'), onPressed: remove, icon: const Icon(Icons.delete_outline))]),
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(spacing: 16, children: [
          SizedBox(width: 88, child: CoinArt(coin)),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${flag(coin.cc)} ${countryName(coin.cc)} · ${coin.year}', style: Theme.of(context).textTheme.titleMedium), const SizedBox(height: 2), Text(coin.title, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant))])),
        ]),
        if (options.length > 1) ...[
          title(coin.mints.isEmpty ? t('Año', 'Year') : coin.commemorative ? t('Ceca', 'Mint') : t('Año y ceca', 'Year and mint')),
          DropdownButtonFormField<String>(initialValue: i.piece, isExpanded: true, 
            items: [for (final p in options) DropdownMenuItem(value: p.key, child: Text([if (!coin.commemorative) '${p.coin.year}', if (p.mint.isNotEmpty) mintName(p.mint)].join(' · ')))],
            onChanged: (v) { if (v != null) s.changePiece(widget.id, v); }),
        ],
        title(t('Estado', 'Condition')), chips(grades, i.grade, (x, v) => x.copyWith(grade: v)),
        title(t('Mis fotos', 'My photos')),
        PhotoRow(files: [for (final p in i.photos) s.photo(p)], onAdd: addPhotos, onOpen: (n) => openPhoto(context, s.photo(i.photos[n]), onDelete: () => s.removePhoto(widget.id, i.photos[n]))),
        title(t('Cómo la conseguí', 'How I got it')), chips(hows, i.how, (x, v) => x.copyWith(how: v)),
        field(from, t('¿Quién me la dio o vendió?', 'Who gave or sold it to me?'), (x, v) => x.copyWith(from: v)),
        field(when, t('¿Cuándo? Año o fecha', 'When? Year or date'), (x, v) => x.copyWith(when: v)),
        field(place, t('¿Dónde?', 'Where?'), (x, v) => x.copyWith(place: v)),
        field(note, t('Notas', 'Notes'), (x, v) => x.copyWith(note: v), lines: 3),
        const SizedBox(height: 12),
        Text(t('Todo es opcional y se guarda solo, en este móvil. Si compartes tu colección, tu amigo solo ve el estado: ni las fotos, ni de dónde vino, ni las notas.', 'Everything is optional and saves itself, on this phone. If you share your collection, your friend sees only the condition: not the photos, where it came from or the notes.'), style: Theme.of(context).textTheme.bodySmall),
      ])),
    );
  });
}
