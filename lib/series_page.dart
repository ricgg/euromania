import 'package:material_ui/material_ui.dart';

import 'coin_art.dart';
import 'domain.dart';
import 'items.dart';
import 'screens.dart';
import 'store.dart';
import 'style.dart';

/// The series of a country, year by year, or those of a year, country by country. Touching a coin that is missing adds it.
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

  void _added(BuildContext context, String what, List<Item> added) => ScaffoldMessenger.of(context)..clearSnackBars()..showSnackBar(SnackBar(content: Text(what), duration: const Duration(seconds: 4),
    action: SnackBarAction(label: t('Deshacer', 'Undo'), onPressed: () async { for (final i in added) { await store.deleteItem(i.id); } })));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(cc != null ? '${flag(cc!)} ${countryName(cc!)}' : t('Series de $year', 'Series of $year'))),
    body: SafeArea(child: ListenableBuilder(listenable: store, builder: (context, _) {
      final sets = _sets, whole = sets.where((s) => s.complete(store.owned)).length, text = Theme.of(context).textTheme;
      return ListView.builder(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), itemCount: sets.length + 1, itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
            Text(t('$whole de ${sets.length} series completas', '$whole of ${sets.length} series complete'), style: text.titleMedium),
            Text(t('Toca una moneda que te falte para añadirla. Si ya la tienes, se abre su ficha.', 'Touch a coin you are missing to add it. If you have it, its page opens.'), style: text.bodySmall),
          ]));
        }
        return Padding(padding: const EdgeInsets.only(bottom: gapS), child: _set(context, sets[i - 1]));
      });
    })),
  );

  Widget _set(BuildContext context, YearSet s) {
    final text = Theme.of(context).textTheme, colors = Theme.of(context).colorScheme, have = s.have(store.owned), done = s.complete(store.owned);
    final name = [if (cc != null) '${s.year}' else '${flag(s.cc)} ${countryName(s.cc)}', if (s.mint.isNotEmpty) mintName(s.mint)].join(' · ');
    return Box(padding: const EdgeInsets.fromLTRB(14, 8, 8, 14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(name, style: text.titleMedium)),
        if (done) Padding(padding: const EdgeInsets.all(12), child: Icon(Icons.check_circle_rounded, color: colors.primary, semanticLabel: t('Completa', 'Complete')))
        else ...[
          Text('$have/${s.pieces.length}', style: text.bodySmall),
          IconButton(tooltip: t('Añadir las que faltan', 'Add the missing ones'), icon: const Icon(Icons.playlist_add_rounded), onPressed: () async {
            final added = await store.addAll([for (final p in s.pieces) if ((store.owned[p.key] ?? 0) == 0) p.key]);
            if (context.mounted) _added(context, added.length == 1 ? t('1 moneda añadida', '1 coin added') : t('${added.length} monedas añadidas', '${added.length} coins added'), added);
          }),
        ],
      ]),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final p in s.pieces) Expanded(child: _coin(context, p)),
        // An incomplete series keeps its coins the size of the others.
        for (var i = s.pieces.length; i < seriesFaces.length; i++) const Spacer(),
      ]),
    ]));
  }

  // In millimetres, so that they look as they do in the hand.
  static const _width = {200: 25.75, 100: 23.25, 50: 24.25, 20: 22.25, 10: 19.75, 5: 21.25, 2: 18.75, 1: 16.25};

  Widget _coin(BuildContext context, Piece p) {
    final n = store.owned[p.key] ?? 0, colors = Theme.of(context).colorScheme, face = p.coin.face;
    return Semantics(button: true, excludeSemantics: true, label: '${faceName(face)}, ${p.coin.year}: ${n == 0 ? t('falta', 'missing') : t('tengo $n', 'I have $n')}', onTap: () => _tap(context, p, n),
      child: InkWell(borderRadius: BorderRadius.circular(12), onTap: () => _tap(context, p, n), child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
        AspectRatio(aspectRatio: 1, child: Stack(alignment: Alignment.center, children: [
          FractionallySizedBox(widthFactor: 0.94 * _width[face]! / 25.75, child: AnimatedOpacity(opacity: n == 0 ? 0.28 : 1, duration: const Duration(milliseconds: 200), child: CoinArt(p.coin))),
          if (n > 1) Align(alignment: Alignment.topRight, child: Badge(backgroundColor: colors.primary, textColor: colors.onPrimary, label: Text('$n'))),
        ])),
        FittedBox(fit: BoxFit.scaleDown, child: Text(faceShort(face), maxLines: 1, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: n == 0 ? colors.onSurfaceVariant : colors.onSurface, fontWeight: n == 0 ? null : FontWeight.w700))),
      ]))));
  }

  Future<void> _tap(BuildContext context, Piece p, int n) async {
    if (n > 0) {
      if (store.slotOf(p.key) case final slot?) await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DetailPage(store, slot, null)));
      return;
    }
    final i = await store.addItem(p.key);
    if (context.mounted) _added(context, t('${faceName(p.coin.face)} de ${p.coin.year}, añadida', '${faceName(p.coin.face)} of ${p.coin.year} added'), [i]);
  }
}
