import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'coin_art.dart';
import 'domain.dart';
import 'items.dart';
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
    final camera = await showModalBottomSheet<bool>(context: context, showDragHandle: true, builder: (c) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      ListTile(leading: const Icon(Icons.photo_camera), title: Text(t('Hacer una foto', 'Take a photo')), onTap: () => Navigator.pop(c, true)),
      ListTile(leading: const Icon(Icons.photo_library), title: Text(t('Elegir de la galería', 'Choose from the gallery')), onTap: () => Navigator.pop(c, false)),
    ])));
    if (camera == null) return;
    try {
      final pick = ImagePicker();
      final x = camera ? [?await pick.pickImage(source: ImageSource.camera, maxWidth: 1600, maxHeight: 1600, imageQuality: 88)] : await pick.pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 88);
      await s.addPhotos(widget.id, [for (final f in x) f.path]);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(t('No se ha podido guardar la foto', 'The photo could not be saved'))));
    }
  }

  void open(String photo) => showDialog<void>(context: context, builder: (c) => Dialog.fullscreen(backgroundColor: Colors.black, child: SafeArea(child: Stack(children: [
    Positioned.fill(child: InteractiveViewer(maxScale: 6, child: Image.file(s.photo(photo)))),
    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      IconButton.filledTonal(tooltip: t('Cerrar', 'Close'), onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close)),
      IconButton.filledTonal(tooltip: t('Borrar foto', 'Delete photo'), onPressed: () async {
        if (await confirm(t('¿Borrar esta foto?', 'Delete this photo?')) && c.mounted) { Navigator.pop(c); await s.removePhoto(widget.id, photo); }
      }, icon: const Icon(Icons.delete_outline)),
    ]),
  ]))));

  Future<bool> confirm(String question) async => await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: Text(question), actions: [
    TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('Cancelar', 'Cancel'))),
    TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('Borrar', 'Delete'))),
  ])) ?? false;

  Future<void> remove() async {
    final navigator = Navigator.of(context);
    if (!await confirm(t('¿Quitar esta moneda de tu colección? Se borran también sus datos y sus fotos.', 'Remove this coin from your collection? Its details and photos are deleted too.'))) return;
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
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in i.photos) Semantics(button: true, label: t('Ver foto', 'View photo'), child: InkWell(onTap: () => open(p), child: ClipRRect(borderRadius: BorderRadius.circular(18),
            child: Image.file(s.photo(p), width: 96, height: 96, fit: BoxFit.cover, cacheWidth: 300, errorBuilder: (_, _, _) => const SizedBox.square(dimension: 96, child: Icon(Icons.broken_image)))))),
          SizedBox.square(dimension: 96, child: OutlinedButton(style: OutlinedButton.styleFrom(padding: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
            onPressed: addPhotos, child: Icon(Icons.add_a_photo_outlined, semanticLabel: t('Añadir fotos', 'Add photos')))),
        ]),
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
