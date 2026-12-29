import 'package:material_ui/material_ui.dart';

import 'domain.dart';
import 'store.dart';
import 'style.dart';

/// What each choice of coins means. The words say what somebody collects, not how the app filters.
List<(Scope, String, String)> get _choices => [
  (Scope.commemorative, t('Solo conmemorativas de 2 €', 'Only €2 commemoratives'), t('Las especiales que saca cada país.', 'The special ones each country brings out.')),
  (Scope.ordinary, t('Solo series', 'Only series'), t('Las ocho monedas de cada país y año, de 1 céntimo a 2 €.', 'The eight coins of each country and year, from 1 cent to €2.')),
  (Scope.all, t('Todo', 'Everything'), t('Las conmemorativas y las series.', 'Commemoratives and series.')),
];

class WhatICollect extends StatelessWidget {
  const WhatICollect(this.store, {super.key, this.value, this.onPicked});
  final Store store;
  final Scope? value;
  final ValueChanged<Scope>? onPicked;
  @override
  Widget build(BuildContext context) => RadioGroup<Scope>(groupValue: value, onChanged: (v) { if (v != null) { store.setVisible(v); onPicked?.call(v); } }, child: Group(children: [
    for (final (s, name, what) in _choices) RadioListTile(value: s, title: Text(name), subtitle: Text(what)),
  ]));
}

/// Asked once, the first time.
Future<void> askWhatICollect(BuildContext context, Store store) => showModalBottomSheet<void>(context: context, isDismissible: false, enableDrag: false, isScrollControlled: true, builder: (c) => PopScope(canPop: false,
  child: SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 24, 16, 16), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
    SectionTitle(t('¿Qué coleccionas?', 'What do you collect?')),
    WhatICollect(store, onPicked: (_) => Navigator.pop(c)),
    Note(t('Puedes cambiarlo cuando quieras en Ajustes.', 'You can change it whenever you like in Settings.')),
  ])))));
