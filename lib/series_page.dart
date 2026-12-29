import 'package:material_ui/material_ui.dart';

import 'coin_art.dart';
import 'domain.dart';
import 'screens.dart';
import 'store.dart';
import 'style.dart';

/// The series of a country, year by year, or those of a year, country by country. Touching one opens it.
class SeriesPage extends StatelessWidget {
  const SeriesPage(this.store, {super.key, this.cc, this.year}) : assert((cc == null) != (year == null));
  final Store store;
  final String? cc;
  final int? year;

  List<YearSet> get _sets {
    final l = [for (final s in store.yearSets) if (s.cc == cc || s.year == year) s];
    if (cc == null) l.sort((a, b) { final d = fold(countryName(a.cc)).compareTo(fold(countryName(b.cc))); return d != 0 ? d : a.mint.compareTo(b.mint); });
    return l;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(cc != null ? '${flag(cc!)} ${countryName(cc!)}' : t('Series de $year', 'Series of $year'))),
    body: SafeArea(child: ListenableBuilder(listenable: store, builder: (context, _) {
      final sets = _sets, whole = sets.where((s) => s.complete(store.owned)).length, text = Theme.of(context).textTheme;
      return ListView.builder(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), itemCount: sets.length + 1, itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
            Text(t('$whole de ${sets.length} series completas', '$whole of ${sets.length} series complete'), style: text.titleMedium),
            Text(t('Toca una serie para ver sus monedas, añadirlas o quitarlas.', 'Touch a series to see its coins, add them or remove them.'), style: text.bodySmall),
          ]));
        }
        return Padding(padding: const EdgeInsets.only(bottom: gapS), child: _set(context, sets[i - 1]));
      });
    })),
  );

  Widget _set(BuildContext context, YearSet s) {
    final text = Theme.of(context).textTheme, have = s.have(store.owned), done = s.complete(store.owned);
    final name = [if (cc != null) '${s.year}' else '${flag(s.cc)} ${countryName(s.cc)}', if (s.mint.isNotEmpty) mintName(s.mint)].join(' · ');
    return Box(padding: const EdgeInsets.fromLTRB(14, 8, 8, 14), onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => YearSetPage(store, s))), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(name, style: text.titleMedium)),
        if (done) Padding(padding: const EdgeInsets.all(12), child: Icon(Icons.check_circle_rounded, color: Theme.of(context).colorScheme.primary, semanticLabel: t('Completa', 'Complete')))
        else ...[
          Text('$have/${s.pieces.length}', style: text.bodySmall),
          IconButton(tooltip: t('Añadir las que faltan', 'Add the missing ones'), icon: const Icon(Icons.playlist_add_rounded), onPressed: () => _fill(context, store, s)),
        ],
      ]),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final p in s.pieces) Expanded(child: _coin(context, p)),
        // An incomplete series keeps its coins the size of the others.
        for (var i = s.pieces.length; i < seriesFaces.length; i++) const Spacer(),
      ]),
    ]));
  }

  Widget _coin(BuildContext context, Piece p) {
    final n = store.owned[p.key] ?? 0, colors = Theme.of(context).colorScheme, face = p.coin.face;
    return Semantics(excludeSemantics: true, label: '${faceName(face)}: ${n == 0 ? t('falta', 'missing') : t('tengo $n', 'I have $n')}', child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
      _Sized(p.coin, owned: n > 0, badge: n > 1 ? n : null),
      FittedBox(fit: BoxFit.scaleDown, child: Text(faceShort(face), maxLines: 1, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: n == 0 ? colors.onSurfaceVariant : colors.onSurface, fontWeight: n == 0 ? null : FontWeight.w700))),
    ])));
  }
}

// In millimetres, so that they look as they do in the hand.
const _width = {200: 25.75, 100: 23.25, 50: 24.25, 20: 22.25, 10: 19.75, 5: 21.25, 2: 18.75, 1: 16.25};

/// A coin at its size next to the others, faint when it is missing.
class _Sized extends StatelessWidget {
  const _Sized(this.coin, {required this.owned, this.badge});
  final Coin coin;
  final bool owned;
  final int? badge;
  @override
  Widget build(BuildContext context) => AspectRatio(aspectRatio: 1, child: Stack(alignment: Alignment.center, children: [
    FractionallySizedBox(widthFactor: 0.94 * _width[coin.face]! / 25.75, child: AnimatedOpacity(opacity: owned ? 1 : 0.28, duration: const Duration(milliseconds: 200), child: CoinArt(coin))),
    if (badge != null) Align(alignment: Alignment.topRight, child: Badge(backgroundColor: Theme.of(context).colorScheme.primary, textColor: Theme.of(context).colorScheme.onPrimary, label: Text('$badge'))),
  ]));
}

Future<void> _fill(BuildContext context, Store store, YearSet s) async {
  final messenger = ScaffoldMessenger.of(context), added = await store.addAll([for (final p in s.pieces) if ((store.owned[p.key] ?? 0) == 0) p.key]);
  messenger..clearSnackBars()..showSnackBar(SnackBar(content: Text(added.length == 1 ? t('1 moneda añadida', '1 coin added') : t('${added.length} monedas añadidas', '${added.length} coins added')), duration: const Duration(seconds: 4), persist: false,
    action: SnackBarAction(label: t('Deshacer', 'Undo'), onPressed: () async { for (final i in added) { await store.deleteItem(i.id); } })));
}

/// One series: its coins, how many there are of each, and buttons to put in and take out.
class YearSetPage extends StatelessWidget {
  const YearSetPage(this.store, this.set, {super.key});
  final Store store;
  final YearSet set;

  Future<void> _empty(BuildContext context) async {
    final n = set.pieces.fold(0, (a, p) => a + (store.owned[p.key] ?? 0));
    final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: Text(t('¿Vaciar esta serie?', 'Empty this series?')),
      content: Text(n == 1 ? t('Se quita 1 moneda, con sus datos y sus fotos.', '1 coin goes, with its details and photos.') : t('Se quitan $n monedas, con sus datos y sus fotos.', '$n coins go, with their details and photos.')),
      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('Cancelar', 'Cancel'))), TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('Vaciar', 'Empty')))]));
    if (yes != true) return;
    for (final p in set.pieces) { for (final i in store.itemsOf(p.key)) { await store.deleteItem(i.id); } }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${flag(set.cc)} ${countryName(set.cc)} · ${set.year}')),
    body: SafeArea(child: ListenableBuilder(listenable: store, builder: (context, _) {
      final text = Theme.of(context).textTheme, have = set.have(store.owned), total = set.pieces.length, coins = set.pieces.fold(0, (a, p) => a + (store.owned[p.key] ?? 0));
      return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (set.mint.isNotEmpty) Text(t('Ceca ${mintName(set.mint)}', 'Mint ${mintName(set.mint)}'), style: text.bodySmall),
          Text(have == total ? t('Serie completa', 'Series complete') : t('Tienes $have de $total', 'You have $have of $total'), style: text.titleLarge),
          const SizedBox(height: 10), LinearProgressIndicator(value: have / total, minHeight: 8, borderRadius: BorderRadius.circular(8)), const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (have < total) FilledButton.icon(onPressed: () => _fill(context, store, set), icon: const Icon(Icons.playlist_add_rounded), label: Text(have == 0 ? t('Añadir la serie entera', 'Add the whole series') : t('Añadir las que faltan', 'Add the missing ones'))),
            if (coins > 0) OutlinedButton(onPressed: () => _empty(context), child: Text(t('Vaciar', 'Empty'))),
          ]),
        ])),
        const SizedBox(height: gapS),
        Group(inset: 84, children: [for (final p in set.pieces) _row(context, p)]),
        Note(t('Toca una moneda para ver su foto grande, su tirada y su ficha.', 'Touch a coin to see its large picture, its mintage and its details.')),
      ]);
    })),
  );

  Widget _row(BuildContext context, Piece p) {
    final n = store.owned[p.key] ?? 0, text = Theme.of(context).textTheme, face = faceName(p.coin.face), mintage = p.mintage;
    return InkWell(onTap: () { if (store.slotOf(p.key) case final slot?) Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DetailPage(store, slot, null))); },
      child: Padding(padding: const EdgeInsets.fromLTRB(12, 10, 8, 10), child: Row(children: [
        SizedBox(width: 60, child: _Sized(p.coin, owned: n > 0)), const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(face, style: text.titleSmall),
          Text(mintage != null ? t('${number(mintage)} fabricadas', '${number(mintage)} made') : p.coin.setsOnly ? t('Solo en carteras', 'Sets only') : t('Tirada sin dato', 'Mintage unknown'), style: text.bodySmall),
        ])),
        IconButton.filledTonal(tooltip: t('Quitar una de $face', 'Remove one of $face'), onPressed: n == 0 ? null : () => removeOne(context, store, p.key), icon: const Icon(Icons.remove_rounded)),
        Container(constraints: const BoxConstraints(minWidth: 32), alignment: Alignment.center, child: Text('$n', style: text.titleMedium)),
        // The theme's ink would be black on blue.
        IconButton.filled(style: IconButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onPrimary), tooltip: t('Añadir una de $face', 'Add one of $face'), onPressed: () => store.addItem(p.key), icon: const Icon(Icons.add_rounded)),
      ])));
  }
}
