import 'package:material_ui/material_ui.dart';

import 'coin_art.dart';
import 'domain.dart';
import 'item_page.dart';
import 'items.dart';
import 'screens.dart';
import 'stats.dart';
import 'store.dart';

/// My coins that count only as their 2 euros, what each one lacks, and the way to it.
class GapsPage extends StatefulWidget {
  const GapsPage(this.store, {super.key});
  final Store store;
  @override
  State<GapsPage> createState() => _GapsPageState();
}

class _GapsPageState extends State<GapsPage> {
  Gap? only;

  static String _name(Gap g) => switch (g) {
    Gap.price => t('Sin precio', 'No price'), Gap.grade => t('Sin estado', 'No condition'), Gap.unpriced => t('Numista no da precio para su estado', 'Numista has no price for its condition') };

  void _open(Widget page) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Por completar', 'To complete'))),
    body: SafeArea(child: ListenableBuilder(listenable: widget.store, builder: (context, _) {
      final s = widget.store, all = {for (final i in s.items.values) if (gapsOf(i, s.prices[i.piece]) case final g when g.isNotEmpty) i: g};
      if (all.isEmpty) return Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(t('¡Todo listo! Todas tus monedas tienen precio y estado.', 'All done! Every coin has a price and a condition.'), textAlign: TextAlign.center)));
      final present = [for (final g in Gap.values) if (all.values.any((x) => x.contains(g))) g];
      // The last one of a kind may just have been completed.
      final now = present.contains(only) ? only : null, list = [for (final e in all.entries) if (now == null || e.value.contains(now)) e];
      int count(Gap g) => all.values.where((x) => x.contains(g)).length;
      return ListView.builder(padding: const EdgeInsets.all(16), itemCount: list.length + 1, itemBuilder: (context, n) {
        if (n == 0) {
          return Wrap(spacing: 8, children: [
            for (final (g, name) in [(null, t('Todas (${all.length})', 'All (${all.length})')), for (final g in present) if (g != Gap.unpriced) (g, '${_name(g)} (${count(g)})')])
              ChoiceChip(label: Text(name), selected: now == g, showCheckmark: false, onSelected: (_) => setState(() => only = g)),
          ]);
        }
        return _card(list[n - 1].key, list[n - 1].value);
      });
    })),
  );

  Widget _card(Item i, Set<Gap> gaps) {
    final s = widget.store, piece = s.pieceOf(i.piece);
    if (piece == null) return const SizedBox();
    final c = piece.coin, slot = s.slots.where((x) => x.pieces.any((p) => p.key == i.piece)).firstOrNull, colors = Theme.of(context).colorScheme;
    return Padding(padding: const EdgeInsets.only(top: 8), child: Material(color: colors.surfaceContainer, borderRadius: BorderRadius.circular(16), clipBehavior: Clip.antiAlias, child: Padding(padding: const EdgeInsets.all(12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
      SizedBox(width: 56, child: CoinArt(c)),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${flag(c.cc)} ${countryName(c.cc)} ${c.year}${piece.mint.isEmpty ? '' : ' ${piece.mint}'}', style: const TextStyle(fontWeight: FontWeight.bold)),
        Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        Text(gaps.map(_name).join(' · '), style: Theme.of(context).textTheme.bodySmall),
        Wrap(spacing: 8, children: [
          if (gaps.contains(Gap.grade)) FilledButton.tonal(onPressed: () => _open(ItemPage(s, i.id)), child: Text(t('Poner estado', 'Set condition'))),
          if (gaps.contains(Gap.price) && slot != null) FilledButton.tonal(onPressed: () => _open(DetailPage(s, slot, null)), child: Text(t('Pedir precio', 'Get price'))),
          if (gaps.contains(Gap.unpriced)) TextButton(onPressed: () => _open(ItemPage(s, i.id)), child: Text(t('Ver ficha', 'View details'))),
        ]),
      ])),
    ]))));
  }
}
