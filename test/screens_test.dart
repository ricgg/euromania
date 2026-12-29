import 'dart:io';

import 'package:euromania/domain.dart';
import 'package:euromania/screens.dart';
import 'package:euromania/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The real catalogue, with nothing written to disk.
class MemoryStore extends Store {
  MemoryStore(this.countBy) { coins = parseCatalogue(File('assets/catalogue.json').readAsStringSync()); slots = slotsOf(coins, countBy); }
  @override
  CountBy countBy;
  @override
  String get name => '';
  @override
  Future<void> setCountBy(CountBy v) async { countBy = v; slots = slotsOf(coins, v); notifyListeners(); }
  @override
  Future<void> add(String piece, int n) async {
    rows[piece] = Owned((row(piece).quantity + n).clamp(0, 999));
    owned = {for (final r in rows.entries) if (r.value.quantity > 0) r.key: r.value.quantity};
    notifyListeners();
  }
}

void main() {
  Future<MemoryStore> pump(WidgetTester tester, {double scale = 1}) async {
    // A narrow phone; an overflow fails the test by itself.
    tester.view..physicalSize = const Size(360, 740)..devicePixelRatio = 1;
    languageForTests = 'es';
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset); addTearDown(tester.platformDispatcher.clearAllTestValues);
    final s = MemoryStore(CountBy.yearAndMint);
    await tester.pumpWidget(MaterialApp(home: Home(s)));
    return s;
  }

  testWidgets('a coin found by search can be added and removed', (tester) async {
    final s = await pump(tester);
    await tester.enterText(find.byType(TextField).first, 'chipre 2024 adhesion');
    await tester.pump();
    await tester.tap(find.textContaining('20 años desde la adhesión').first);
    await tester.pumpAndSettle();
    expect(find.text('7.000'), findsOneWidget); expect(find.text('Muy rara'), findsOneWidget);
    await tester.scrollUntilVisible(find.byTooltip('Añadir una'), 200, scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(find.byTooltip('Añadir una')); await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Añadir una')); await tester.pumpAndSettle();
    expect(s.owned.values, [1]);
    await tester.ensureVisible(find.byTooltip('Quitar una')); await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Quitar una')); await tester.pumpAndSettle();
    expect(s.owned, isEmpty);
    await tester.pageBack(); await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse, reason: 'the keyboard must not cover the tabs');
  });

  testWidgets('every tab fits a narrow phone, also with large text', (tester) async {
    for (final scale in [1.0, 1.6]) {
      await pump(tester, scale: scale);
      for (final tab in ['Mi colección', 'Amigos', 'Ajustes', 'Explorar']) { await tester.tap(find.text(tab).last); await tester.pumpAndSettle(); }
    }
  });

  testWidgets('rarity can be filtered, sorted and explained', (tester) async {
    await pump(tester);
    Future<void> press(Finder f) async { await tester.ensureVisible(f); await tester.pumpAndSettle(); await tester.tap(f); await tester.pumpAndSettle(); }
    await press(find.text('Rareza')); await press(find.textContaining('Muy rara  ·'));
    await press(find.text('Orden: año')); await press(find.text('Más raras primero'));
    expect(find.textContaining('Más raras primero  ·'), findsOneWidget);
    await press(find.byTooltip('Qué significa la rareza'));
    expect(find.text('Hasta 25.000'), findsOneWidget); expect(find.text('Más de 2.000.000'), findsOneWidget);
  });

  testWidgets('the collection goes by country or by year, down to its coins', (tester) async {
    final s = await pump(tester);
    await s.add(s.coins.firstWhere((c) => c.id.startsWith('c-2024-cy')).id, 1);
    await tester.tap(find.text('Mi colección')); await tester.pumpAndSettle();
    expect(find.text('Chipre'), findsOneWidget); expect(find.text('1/9'), findsOneWidget);
    await tester.tap(find.text('Por año')); await tester.pumpAndSettle();
    expect(find.text('Chipre'), findsNothing);
    final of2024 = s.slots.where((x) => x.coin.commemorative && x.years.last == 2024).length;
    expect(find.text('1/$of2024'), findsOneWidget);
    await tester.ensureVisible(find.text('1/$of2024')); await tester.pumpAndSettle();
    await tester.tap(find.text('1/$of2024')); await tester.pumpAndSettle();
    expect(find.textContaining('2024  ·  $of2024'), findsOneWidget); expect(find.text('Borrar filtros'), findsOneWidget);
  });

  testWidgets('one button clears every filter', (tester) async {
    await pump(tester);
    Future<void> press(Finder f) async { await tester.ensureVisible(f); await tester.pumpAndSettle(); await tester.tap(f); await tester.pumpAndSettle(); }
    expect(find.text('Borrar filtros'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'chipre'); await tester.pumpAndSettle();
    await press(find.text('Rareza')); await press(find.textContaining('Muy rara  ·'));
    await press(find.text('Borrar filtros'));
    expect(find.text('Borrar filtros'), findsNothing); expect(find.text('chipre'), findsNothing); expect(find.textContaining('2026  ·'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'zzzz'); await tester.pumpAndSettle();
    await press(find.text('Ver todas las monedas'));
    expect(find.textContaining('2026  ·'), findsOneWidget);
  });

  testWidgets('the way of counting changes the total and keeps the coins', (tester) async {
    final s = await pump(tester);
    final before = s.slots.length;
    await s.add(s.slots.first.key, 1);
    await tester.tap(find.text('Ajustes')); await tester.pumpAndSettle();
    await tester.tap(find.text('Por diseño')); await tester.pumpAndSettle();
    expect(s.slots.length, lessThan(before)); expect(Progress.of(s.slots, s.owned).have, 1);
  });
}
