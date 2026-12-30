import 'dart:async';
import 'dart:io';

import 'package:euromania/coin_crop.dart';
import 'package:euromania/crop_page.dart';
import 'package:euromania/domain.dart';
import 'package:euromania/europe_map.dart';
import 'package:euromania/filters.dart';
import 'package:euromania/item_page.dart';
import 'package:euromania/items.dart';
import 'package:euromania/main.dart';
import 'package:euromania/nav_pill.dart';
import 'package:euromania/own.dart';
import 'package:euromania/own_pages.dart';
import 'package:euromania/prices.dart';
import 'package:euromania/screens.dart';
import 'package:euromania/series_page.dart';
import 'package:euromania/stats_page.dart';
import 'package:euromania/store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

/// The real catalogue, with nothing written to disk.
class MemoryStore extends Store {
  MemoryStore(this.countBy) { europe = Europe.parse(File('assets/europe.json').readAsStringSync()); coins = parseCatalogue(File('assets/catalogue.json').readAsStringSync()); slots = slotsOf(coins, countBy); }
  @override
  CountBy countBy;
  @override
  String get name => '';
  @override
  bool get unsent => false;
  @override
  Scope visible = Scope.all;
  @override
  Future<void> setVisible(Scope v) async { visible = v; chosen = true; slots = [for (final s in slotsOf(coins, countBy)) if (s.inScope(v)) s]; notifyListeners(); }
  final _numbers = <String, int>{};
  @override
  int takeNumber(String piece) => _numbers.update(pieceOf(piece)!.code, (n) => n + 1, ifAbsent: () => 1);
  @override
  bool profiles = true;
  @override
  Future<void> setProfiles(bool v) async { profiles = v; notifyListeners(); }
  @override
  bool chosen = true;
  @override
  Future<void> setLanguage(String? v) async => language.value = v;
  Trouble? answer;
  final tried = <String>[];
  @override
  Future<Trouble?> tryKey(String key) async { tried.add(key); return answer; }
  @override
  Future<void> setNumistaKey(String v) async { numistaKey = v; notifyListeners(); }
  @override
  int refreshDays = 15;
  @override
  Future<void> setRefreshDays(int v) async { refreshDays = v; notifyListeners(); }
  @override
  int requests = 0;
  @override
  int requestsToday = 0;
  @override
  bool updatePending = false;
  @override
  Future<void> setUpdatePending(bool v) async => updatePending = v;
  @override
  bool autoPrice = false;
  final asked = <String>[];
  @override
  Future<void> loadPrice(Piece p, Future<Candidate?> Function(List<Candidate>) choose) async {
    asked.add(p.key); requests++; requestsToday++;
    if (p.key == missing) throw PriceException(Trouble.notFound);
    if (several && await choose([Candidate(1, 'a'), Candidate(2, 'b')]) == null) return;
    prices[p.key] = Price(1, 'a', {'unc': 5}, DateTime.now()); notifyListeners();
  }
  final askedOwn = <String>[];
  double unc = 40;
  Trouble? trouble;
  @override
  Future<Price> askOwn(OwnCoin c) async {
    askedOwn.add(c.name); requests++; requestsToday++;
    if (trouble != null) throw PriceException(trouble!);
    return Price(c.numista!, '', {'xf': 20, 'unc': unc}, DateTime.now(), issueId: 1);
  }
  @override
  Future<void> writePrice(String key, Price price) async {}
  @override
  Future<void> erasePrice(String key) async {}
  bool several = false;
  String? missing;
  @override
  Future<void> setCountBy(CountBy v) async { countBy = v; slots = slotsOf(coins, v); notifyListeners(); }
  @override
  Future<void> write(Item i) async {}
  @override
  Future<void> erase(Item i) async {}
  @override
  Future<void> put(String table, Map<String, Object?> row) async {}
  @override
  Future<void> drop(String table, String id) async {}
  @override
  bool cropPhotos = true;
  @override
  Future<void> setCropPhotos(bool v) async { cropPhotos = v; notifyListeners(); }
  final deleted = <String>[];
  @override
  Future<String> keepPhoto(String path) async => 'kept $path';
  @override
  Future<void> deletePhoto(String file) async => deleted.add(file);
  @override
  File photo(String file) => File('none/$file');
}

void main() {
  setUpAll(initializeDateFormatting);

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

  testWidgets('a collection of my own can be made, filled, changed and deleted', (tester) async {
    final s = await pump(tester, scale: 1.3);
    Future<void> press(Finder f) async { await tester.ensureVisible(f); await tester.pumpAndSettle(); await tester.tap(f); await tester.pumpAndSettle(); }
    Finder field(String label) => find.widgetWithText(TextField, label);
    Future<void> write(String label, String text) async { await tester.ensureVisible(field(label)); await tester.enterText(field(label), text); await tester.pumpAndSettle(); }
    await tester.tap(find.text('Mi colección').last); await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Crear una colección'), 200, scrollable: find.byType(Scrollable).last);
    await press(find.text('Crear una colección')); await press(find.text('Pesetas')); await press(find.text('Crear'));
    expect(find.text('Pesetas'), findsOneWidget);
    // Nothing without a name, nor with a value that is not one.
    await press(find.text('Añadir moneda')); await press(find.text('Guardar')); expect(find.text('Hace falta un nombre'), findsOneWidget); expect(s.ownCoins, isEmpty);
    await write('Nombre o valor', '100 pesetas'); await write('País', 'España'); await write('Año', '1966'); await write('Valor de cada una, en euros', 'mucho');
    await press(find.text('Guardar')); expect(s.ownCoins, isEmpty);
    await write('Valor de cada una, en euros', '12,50'); await press(find.byTooltip('Una más')); await press(find.text('Plata')); await press(find.text('Guardar'));
    expect(find.text('100 pesetas  ×2'), findsOneWidget); expect(find.text('España · 1966 · Plata'), findsOneWidget); expect(s.ownCoins.values.single.worth, 25);
    // Leaving with changes asks first.
    await press(find.text('100 pesetas  ×2')); await write('Año', '1967'); await tester.pageBack(); await tester.pumpAndSettle();
    expect(find.text('¿Salir sin guardar los cambios?'), findsOneWidget); await press(find.text('Salir')); expect(s.ownCoins.values.single.year, '1966');
    // One to look for.
    await press(find.text('Añadir moneda')); await write('Nombre o valor', '5 duros'); await press(find.byTooltip('Una menos')); await press(find.text('Guardar'));
    expect(find.text('Me falta'), findsOneWidget); await press(find.text('Tengo')); expect(find.text('5 duros'), findsNothing);
    // The euro album does not know about them.
    expect(s.owned, isEmpty); expect(s.worth.total, 0);
    // Photos: kept in order, and the ones left out are deleted.
    final c = s.ownCoins.values.first;
    await s.saveCoin(c, [(kept: false, at: 'a'), (kept: false, at: 'b')]); await s.saveCoin(s.ownCoins[c.id]!, [(kept: true, at: 'kept b')]);
    expect(s.ownCoins[c.id]!.photos, ['kept b']); expect(s.deleted, ['kept a']);
    await tester.pumpAndSettle();
    await press(find.byTooltip('Más')); await press(find.text('Borrar la colección')); await press(find.text('Borrar'));
    expect(s.ownCollections, isEmpty); expect(s.ownCoins, isEmpty); expect(s.deleted, ['kept a', 'kept b']);
    expect(find.text('Crear una colección'), findsOneWidget);
  });

  testWidgets('a coin of my own takes its value from Numista as the euros do: on opening it, when due', (tester) async {
    final s = await pump(tester, scale: 1.3)..numistaKey = 'k';
    Future<void> press(Finder f) async { await tester.ensureVisible(f); await tester.pumpAndSettle(); await tester.tap(f); await tester.pumpAndSettle(); }
    Future<void> write(String label, String text) async { final f = find.widgetWithText(TextField, label); await tester.ensureVisible(f); await tester.enterText(f, text); await tester.pumpAndSettle(); }
    Future<void> open() async { unawaited(Navigator.push(tester.element(find.byType(Home)), MaterialPageRoute<void>(builder: (_) => OwnCoinPage(s, 'c', coin: s.ownCoins.values.firstOrNull)))); await tester.pumpAndSettle(); }
    Future<void> leave() async { await tester.pageBack(); await tester.pumpAndSettle(); }
    OwnCoin coin() => s.ownCoins.values.single;
    void asked(int days) => s.prices[s.prices.keys.single] = Price(306975, '', {'xf': 20, 'unc': 40}, DateTime.now().subtract(Duration(days: days)), issueId: 1);
    await open(); await write('Nombre o valor', '30 euros'); await write('Número de Numista', 'nada');
    await press(find.text('Guardar')); expect(s.ownCoins, isEmpty);
    // It needs the year to know which one it is.
    await write('Número de Numista', 'https://en.numista.com/306975'); await press(find.text('Guardar')); expect(s.ownCoins, isEmpty);
    await write('Año', '2021'); await press(find.text('Sin circular')); await press(find.text('Guardar'));
    expect(coin().numista, 306975); expect(s.askedOwn, isEmpty, reason: 'saving asks nothing');
    // Switched off, only the button asks.
    await open(); expect(s.askedOwn, isEmpty); await press(find.text('Ver precio')); expect(s.askedOwn.length, 1); expect(coin().value, 40);
    // The value is Numista's, and follows the condition without asking again. Nothing to save because of the price.
    expect(find.widgetWithText(TextField, 'Valor de cada una, en euros'), findsNothing); expect(find.textContaining('Precio de Numista'), findsOneWidget); await leave(); expect(find.byType(OwnCoinPage), findsNothing);
    await open(); await press(find.text('Circulada')); await press(find.text('Guardar')); expect(coin().value, 20); expect(s.askedOwn.length, 1);
    await open(); await press(find.text('Sin circular')); await press(find.text('Guardar')); expect(coin().value, 40);
    // Switched on, opening it asks when it is due, and once.
    s..autoPrice = true..unc = 55;
    asked(14); await open(); expect(s.askedOwn.length, 1, reason: '14 days is not old'); await leave();
    asked(15); await open(); expect(s.askedOwn.length, 2); expect(coin().value, 55); expect(find.text(euros(55)), findsOneWidget); await leave();
    asked(15); await open(); expect(s.askedOwn.length, 2, reason: 'once each time the app runs'); await leave();
    // A recent one asks before spending a request.
    asked(4); await open(); await press(find.text('Actualizar precio')); expect(find.textContaining('cada 15 días'), findsWidgets); await press(find.text('Cancelar')); expect(s.askedOwn.length, 2);
    await press(find.text('Actualizar precio')); await press(find.text('Pedir otra vez')); expect(s.askedOwn.length, 3); expect(coin().value, 55);
    // What goes wrong is said, and the last value stays.
    s.trouble = Trouble.offline; await press(find.text('Actualizar precio')); await press(find.text('Pedir otra vez')); expect(find.textContaining('No hay conexión con Numista'), findsOneWidget); expect(coin().value, 55); await leave();
    // Another number is another price; without one, the value is mine again.
    await open(); await write('Número de Numista', '7'); expect(find.text('Actualizar precio'), findsNothing); await press(find.text('Guardar')); expect(s.prices, isEmpty);
    await open(); await write('Número de Numista', ''); await write('Valor de cada una, en euros', '9'); await press(find.text('Guardar')); expect((coin().numista, coin().value), (null, 9));
    await s.deleteCoin(coin().id); expect(s.prices, isEmpty);
  });

  testWidgets('the settings offer the backup and the privacy policy', (tester) async {
    await pump(tester, scale: 1.6);
    await tester.tap(find.text('Ajustes').last); await tester.pumpAndSettle();
    for (final x in ['Guardar una copia', 'Importar una copia', 'Privacidad']) { await tester.scrollUntilVisible(find.text(x), 200, scrollable: find.byType(Scrollable).last); }
    await tester.ensureVisible(find.text('Privacidad')); await tester.pumpAndSettle(); await tester.tap(find.text('Privacidad')); await tester.pumpAndSettle();
    expect(find.text('En resumen'), findsOneWidget);
  });

  testWidgets('the crop can be put right, skipped or left, and switched off', (tester) async {
    final s = await pump(tester, scale: 1.3);
    Circle? cut; String? kept = 'nothing yet';
    Future<void> open(Circle? coin) async {
      final at = tester.element(find.byType(Home));
      unawaited(Navigator.push<String>(at, MaterialPageRoute(builder: (_) => CropPage('none.jpg', find: (_) async => (width: 1000, height: 1000, coin: coin), cut: (job) async { cut = job.$3; return true; }))).then((v) => kept = v));
      await tester.pumpAndSettle();
    }
    await open(const Circle(400, 500, 200)); await tester.drag(find.byType(Image).last, const Offset(60, 0), warnIfMissed: false); await tester.pumpAndSettle();
    await tester.tap(find.text('Recortar')); await tester.pumpAndSettle();
    expect(cut!.x, greaterThan(440)); expect(cut!.r, 200); expect(kept, startsWith('none.jpg.'));
    await open(null); expect(find.textContaining('No veo bien el borde'), findsOneWidget); await tester.tap(find.text('Dejar como está')); await tester.pumpAndSettle(); expect(kept, 'none.jpg');
    await open(null); await tester.pageBack(); await tester.pumpAndSettle(); expect(kept, isNull);
    unawaited(Navigator.push(tester.element(find.byType(Home)), MaterialPageRoute<void>(builder: (_) => OwnCoinPage(s, 'c')))); await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Añadir fotos')); await tester.pumpAndSettle(); await tester.tap(find.text('Recortar y mejorar')); await tester.pumpAndSettle(); expect(s.cropPhotos, isFalse);
  });

  testWidgets('a coin found by search can be added and removed', (tester) async {
    final s = await pump(tester);
    await tester.enterText(find.byType(TextField).first, 'chipre 2024 adhesion');
    await tester.pump();
    await tester.tap(find.textContaining('20 años desde la adhesión').first);
    await tester.pumpAndSettle();
    expect(find.text('7.000'), findsOneWidget); expect(find.text('Muy rara'), findsOneWidget);
    Future<void> press(Finder f) async { await tester.ensureVisible(f); await tester.pumpAndSettle(); await tester.tap(f); await tester.pumpAndSettle(); }
    await tester.scrollUntilVisible(find.text('Añadir'), 200, scrollable: find.byType(Scrollable).last);
    await press(find.text('Añadir')); expect(s.owned.values, [1]);
    await press(find.text('2024 CY #1'));
    await press(find.text('Sin circular')); await press(find.text('Regalo'));
    await tester.ensureVisible(find.widgetWithText(TextField, '¿Quién me la dio o vendió?')); await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '¿Quién me la dio o vendió?'), 'Mi abuela');
    await tester.enterText(find.widgetWithText(TextField, '¿Cuándo? Año o fecha'), '2025'); await tester.pumpAndSettle();
    await tester.pageBack(); await tester.pumpAndSettle();
    expect(find.text('Sin circular · Regalo · Mi abuela · 2025'), findsOneWidget);
    await press(find.text('2024 CY #1')); await press(find.byTooltip('Quitar de mi colección')); await press(find.text('Borrar'));
    expect(s.owned, isEmpty);
    await tester.pageBack(); await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse, reason: 'the keyboard must not cover the tabs');
  });

  testWidgets('by design, the details say which mint it is, on a narrow phone with large text', (tester) async {
    final s = await pump(tester, scale: 1.6);
    await s.setCountBy(CountBy.design);
    final coin = s.coins.firstWhere((c) => c.cc == 'DE' && c.commemorative), i = await s.addItem(Piece(coin, 'A').key);
    await tester.pumpWidget(MaterialApp(home: ItemPage(s, i.id))); await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('A Berlín')); await tester.pumpAndSettle();
    await tester.tap(find.text('A Berlín')); await tester.pumpAndSettle();
    await tester.tap(find.text('G Karlsruhe').last); await tester.pumpAndSettle();
    expect(s.owned, {Piece(coin, 'G').key: 1});
    await tester.scrollUntilVisible(find.widgetWithText(TextField, 'Notas'), 200, scrollable: find.byType(Scrollable).first);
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
    await press(find.byTooltip('Filtros')); final page = find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text('Muy rara'), 200, scrollable: page); await press(find.text('Muy rara')); await press(find.byTooltip('Qué significa la rareza'));
    expect(find.text('Hasta 25.000'), findsOneWidget); expect(find.text('Más de 2.000.000'), findsOneWidget);
    await tester.tapAt(const Offset(180, 10)); await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Más raras primero'), 200, scrollable: page); await press(find.text('Más raras primero')); await press(find.textContaining(RegExp(r'^Ver .* monedas$')));
    expect(find.byType(BottomSheet), findsNothing); expect(find.byType(PickedChip), findsNWidgets(2)); expect(find.byTooltip('Filtros: 1 puestos'), findsOneWidget);
    await press(find.widgetWithText(PickedChip, 'Muy rara')); expect(find.byTooltip('Filtros'), findsOneWidget);
  });

  testWidgets('the collection goes by country or by year, down to its coins', (tester) async {
    final s = await pump(tester);
    await s.addItem(s.coins.firstWhere((c) => c.id.startsWith('c-2024-cy')).id);
    await tester.tap(find.text('Mi colección').last); await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Chipre'), 100, scrollable: find.byType(Scrollable).last);
    expect(find.text('Chipre'), findsOneWidget); expect(find.text('1/9'), findsOneWidget);
    await tester.ensureVisible(find.text('Por año')); await tester.pumpAndSettle(); await tester.tap(find.text('Por año')); await tester.pumpAndSettle();
    expect(find.text('Chipre'), findsNothing);
    final of2024 = s.slots.where((x) => x.coin.commemorative && x.years.last == 2024).length;
    await tester.scrollUntilVisible(find.text('1/$of2024'), 100, scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(find.text('1/$of2024')); await tester.pumpAndSettle();
    await tester.tap(find.text('1/$of2024')); await tester.pumpAndSettle();
    expect(find.text('$of2024 monedas'), findsOneWidget); expect(find.text('Borrar filtros'), findsOneWidget);
  });

  testWidgets('the price is asked for on opening only when wanted, once, and without questions', (tester) async {
    final s = await pump(tester);
    s.numistaKey = 'k';
    final slots = s.slots.where((x) => x.coin.commemorative && x.coin.mints.isEmpty).toList();
    Future<void> open(Slot x) async { await tester.pumpWidget(MaterialApp(home: DetailPage(s, x, null, key: UniqueKey()))); await tester.pumpAndSettle(); }
    await open(slots[0]); expect(s.asked, isEmpty);
    s.autoPrice = true;
    await open(slots[0]); expect(s.asked, [slots[0].key]);
    await open(slots[0]); expect(s.asked.length, 1);
    s.prices[slots[2].key] = Price(1, 'a', {'unc': 5}, DateTime.now().subtract(const Duration(days: 14)));
    s.prices[slots[3].key] = Price(1, 'a', {'unc': 5}, DateTime.now().subtract(const Duration(days: 15)));
    await open(slots[2]); expect(s.asked.length, 1, reason: '14 days is not old');
    await open(slots[3]); expect(s.asked.removeLast(), slots[3].key, reason: '15 days is');
    s.several = true;
    await open(slots[1]); expect(s.asked.length, 2);
    expect(find.byType(SimpleDialog), findsNothing);
    await tester.scrollUntilVisible(find.textContaining('Hay varias parecidas'), 100, scrollable: find.byType(Scrollable).first);
  });

  testWidgets('updating the collection asks twice, takes only what is due and leaves the rest for another day', (tester) async {
    final s = await pump(tester);
    s.numistaKey = 'k';
    final p = piecesOf(s.coins).where((x) => x.coin.commemorative && x.mint.isEmpty).take(120).toList();
    for (final x in p) { await s.addItem(x.key); }
    s.prices[p[0].key] = Price(1, 'a', {}, DateTime.now()); s.missing = p[1].key;
    expect(s.due.length, 119); expect(s.cost(s.due), 357);
    await tester.tap(find.text('Ajustes')); await tester.pumpAndSettle();
    final button = find.text('Actualizar los precios de mi colección');
    Future<void> press(Finder f) async { await tester.ensureVisible(f); await tester.pumpAndSettle(); await tester.tap(f); await tester.pumpAndSettle(); }
    await tester.scrollUntilVisible(button, 100, scrollable: find.byType(Scrollable).last);
    await press(button); expect(find.textContaining('357'), findsOneWidget); expect(find.textContaining('4 días'), findsOneWidget);
    await press(find.text('Continuar')); await press(find.text('Cancelar')); expect(s.asked, isEmpty);
    await press(button); await press(find.text('Continuar')); await press(find.text('Sí, actualizar'));
    expect(s.asked.length, 100); expect(s.asked, isNot(contains(p[0].key))); expect(s.unplaced, {p[1].key}); expect(s.due.length, 19); expect(s.updatePending, isTrue);
    s.requestsToday = 0; await s.updateCollection();
    expect(s.asked.length, 119); expect(s.due, isEmpty); expect(s.updatePending, isFalse);
    s.requests = 1800; s.requestsToday = 0; s.prices.clear(); await s.updateCollection(); expect(s.asked.length, 119, reason: 'the month is nearly spent');
  });

  testWidgets('the analytics fit a narrow phone with any amount of coins, and answer to touch', (tester) async {
    final now = DateTime(2027, 6, 15, 12);
    for (final (n, scale) in [(0, 1.0), (1, 1.0), (300, 1.0), (300, 1.6)]) {
      final s = await pump(tester, scale: scale), p = piecesOf(s.coins).toList();
      for (var i = 0; i < n; i++) {
        final at = now.subtract(Duration(days: i * 3));
        s.items['$i'] = Item('$i', p[i].key, at.millisecondsSinceEpoch, grade: 'UNC');
        s.prices[p[i].key] = Price(1, 'x', {'unc': 2.0 + i}, at); s.priceLog[p[i].key] = [(at, {'unc': 2.0 + i})];
      }
      await tester.pumpWidget(MaterialApp(home: StatsPage(s, now: now, key: UniqueKey()))); await tester.pumpAndSettle();
      if (n == 0) { expect(find.textContaining('Añade monedas'), findsOneWidget); continue; }
      for (final span in n == 1 ? ['7D'] : ['1M', 'Máx', '1A']) { await tester.ensureVisible(find.text(span)); await tester.pumpAndSettle(); await tester.tap(find.text(span)); await tester.pumpAndSettle(); }
      expect(find.byTooltip('Ampliar el gráfico'), findsOneWidget);
      expect(find.textContaining(' · ${n == 1 ? '1 moneda' : '$n monedas'}'), findsWidgets);
      final chart = find.byWidgetPredicate((w) => w is CustomPaint && w.size.height == 190);
      await tester.ensureVisible(chart); await tester.pumpAndSettle();
      final finger = await tester.startGesture(tester.getTopLeft(chart) + const Offset(40, 60)); await tester.pump(const Duration(seconds: 1));
      if (n > 1) expect(find.textContaining('2026 · '), findsWidgets);
      await finger.up(); await tester.pumpAndSettle();
      expect(find.textContaining('15 jun 2027 · '), findsWidgets);
      await tester.scrollUntilVisible(find.textContaining('Son estimaciones'), 300, scrollable: find.byType(Scrollable).first);
    }
  });

  testWidgets('a huge value fits, with the potential one below the facial one', (tester) async {
    final s = await pump(tester, scale: 1.6), p = piecesOf(s.coins).first, now = DateTime.now();
    s.items = {'1': Item('1', p.key, now.millisecondsSinceEpoch, grade: 'UNC')};
    s.prices = {p.key: Price(1, 'x', {'unc': 12345678.9}, now)}; s.priceLog = {p.key: [(now, {'unc': 12345678.9})]};
    await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: StatsPage(s))); await tester.pumpAndSettle();
    final big = tester.getRect(find.text('12.345.678,90\u00a0€').first);
    expect(big.left, greaterThanOrEqualTo(0)); expect(big.right, lessThanOrEqualTo(360));
    expect(tester.getTopLeft(find.text('Valor potencial')).dy, greaterThan(tester.getBottomLeft(find.text('2,00\u00a0€').first).dy));
  });

  testWidgets('from the analytics to the coins that lack something, until none does', (tester) async {
    for (final scale in [1.6, 1.0]) {
      final s = await pump(tester, scale: scale), p = piecesOf(s.coins).where((x) => x.coin.commemorative && x.mint.isEmpty).toList();
      final price = Price(1, 'x', {'unc': 9}, DateTime.now()), at = DateTime.now().millisecondsSinceEpoch;
      s.items = {'full': Item('full', p[0].key, at, grade: 'UNC'), 'noGrade': Item('noGrade', p[1].key, at), 'noPrice': Item('noPrice', p[2].key, at, grade: 'UNC'), 'proof': Item('proof', p[3].key, at, grade: 'PP')};
      s.prices = {p[0].key: price, p[1].key: price, p[3].key: price};
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: StatsPage(s))); await tester.pumpAndSettle();
      final notice = find.text('3 monedas sin precio o sin estado');
      await tester.scrollUntilVisible(notice, 100, scrollable: find.byType(Scrollable).first); await tester.ensureVisible(notice); await tester.pumpAndSettle();
      await tester.tap(notice); await tester.pumpAndSettle();
      expect(find.text('Todas (3)'), findsOneWidget);
      await tester.tap(find.text('Sin precio (1)')); await tester.pumpAndSettle();
      expect(find.text('Pedir precio'), findsOneWidget); expect(find.text('Poner estado'), findsNothing);
      await tester.tap(find.text('Sin estado (1)')); await tester.pumpAndSettle();
      await tester.tap(find.text('Poner estado')); await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Sin circular')); await tester.pumpAndSettle(); await tester.tap(find.text('Sin circular')); await tester.pumpAndSettle();
      await tester.pageBack(); await tester.pumpAndSettle();
      expect(find.text('Todas (2)'), findsOneWidget);
      s.items.removeWhere((k, _) => k == 'noPrice' || k == 'proof'); await s.save(s.items['full']!); await tester.pumpAndSettle();
      expect(find.textContaining('¡Todo listo!'), findsOneWidget);
    }
  });

  testWidgets('my collection goes from the dearest, and from the rarest', (tester) async {
    for (final scale in [1.6, 1.0]) {
      final s = await pump(tester, scale: scale);
      Coin coin(String start) => s.coins.firstWhere((c) => c.id.startsWith(start));
      final rare = coin('c-2024-cy'), german = coin('c-2023-de'), spain = coin('c-2010-es'), now = DateTime.now();
      s.items = {
        'cheap': Item('cheap', spain.id, 1, grade: 'UNC'), 'dear': Item('dear', rare.id, 2, grade: 'UNC'),
        'none': Item('none', Piece(german, 'J').key, 3), 'worn': Item('worn', rare.id, 4, grade: 'C'),
      };
      s.prices = {spain.id: Price(1, 'x', {'unc': 3}, now), rare.id: Price(2, 'y', {'unc': 800, 'xf': 700}, now), Piece(german, 'J').key: Price(3, 'z', {'unc': 5}, now)};
      await s.save(s.items['cheap']!);
      await tester.tap(find.text('Mi colección').last); await tester.pumpAndSettle();
      Future<List<double>> tops(List<String> texts) async => [for (final x in texts) tester.getTopLeft(find.text(x)).dy];
      tester.view.physicalSize = const Size(360, 4000); await tester.pumpAndSettle();
      await tester.tap(find.text('Por valor')); await tester.pumpAndSettle();
      final value = await tops(['800,00\u00a0€', '700,00\u00a0€', '3,00\u00a0€', '—']); expect(value, [...value]..sort());
      expect(find.text('Sin estado'), findsOneWidget);
      await tester.tap(find.text('Por rareza')); await tester.pumpAndSettle();
      final by = await tops(['Muy rara  ·  2', 'Común  ·  2']); expect(by, [...by]..sort());
      expect(find.text('7.000 fabricadas'), findsNWidgets(2));
    }
  });

  testWidgets('the days are the collector\'s to choose, and a recent price asks before spending a request', (tester) async {
    final s = await pump(tester), slot = s.slots.firstWhere((x) => x.coin.commemorative && x.coin.mints.isEmpty);
    s.numistaKey = 'k'; await s.save(Item('1', slot.key, 1)); s.prices[slot.key] = Price(1, 'a', {'unc': 5}, DateTime.now().subtract(const Duration(days: 4)));
    expect(s.due, isEmpty);
    Future<void> press(Finder f) async { await tester.ensureVisible(f); await tester.pumpAndSettle(); await tester.tap(f); await tester.pumpAndSettle(); }
    Future<void> open() async { await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: DetailPage(s, slot, null))); await tester.pumpAndSettle(); await tester.scrollUntilVisible(find.text('Actualizar precio'), 100, scrollable: find.byType(Scrollable).first); }
    await open(); expect(find.textContaining('hace 4 días'), findsOneWidget);
    await press(find.text('Actualizar precio')); expect(find.textContaining('cada 15 días'), findsOneWidget);
    await press(find.text('Cancelar')); expect(s.asked, isEmpty);
    await press(find.text('Actualizar precio')); await press(find.text('Pedir otra vez')); expect(s.asked.length, 1);
    s.prices[slot.key] = Price(1, 'a', {'unc': 5}, DateTime.now().subtract(const Duration(days: 4)));

    await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: Home(s))); await tester.pumpAndSettle();
    await tester.tap(find.text('Ajustes')); await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Renovar los precios cada 15 días'), 100, scrollable: find.byType(Scrollable).last);
    await press(find.text('Renovar los precios cada 15 días'));
    for (final bad in ['', '0', '366']) { await tester.enterText(find.byType(TextField).last, bad); await tester.pumpAndSettle(); await tester.tap(find.text('Guardar')); await tester.pumpAndSettle(); expect(s.refreshDays, 15); }
    await tester.enterText(find.byType(TextField).last, '4'); await tester.pumpAndSettle(); await press(find.text('Guardar'));
    expect(find.text('Renovar los precios cada 4 días'), findsOneWidget); expect(s.due.length, 1);
    await open(); await press(find.text('Actualizar precio')); expect(s.asked.length, 2, reason: 'it is due, so no question');
  });

  testWidgets('showing one kind hides the other and its filter everywhere, and loses no coin', (tester) async {
    final s = await pump(tester), all = s.slots.length;
    final ordinary = s.slots.firstWhere((x) => !x.coin.commemorative && x.coin.cc == 'ES');
    await s.addItem(ordinary.key); await tester.pumpAndSettle();
    Future<void> tab(String name) async { await tester.tap(find.text(name).last); await tester.pumpAndSettle(); }
    Future<void> press(Finder f) async { await tester.ensureVisible(f); await tester.pumpAndSettle(); await tester.tap(f); await tester.pumpAndSettle(); }
    await press(find.byTooltip('Filtros')); await press(find.text('Series')); await press(find.textContaining(RegExp(r'^Ver .* monedas$'))); expect(find.widgetWithText(PickedChip, 'Series'), findsOneWidget); expect(find.text('Borrar filtros'), findsOneWidget);
    await tab('Ajustes'); await tester.scrollUntilVisible(find.text('Solo conmemorativas de 2 €'), 100, scrollable: find.byType(Scrollable).last); await press(find.text('Solo conmemorativas de 2 €'));
    expect(s.slots.length, lessThan(all)); expect(s.slots.every((x) => x.coin.commemorative), isTrue); expect(s.items.length, 1); expect(s.slotOf(ordinary.key), isNotNull);
    await tab('Explorar'); await press(find.byTooltip('Filtros')); expect(find.text('Tipo'), findsNothing); await press(find.byTooltip('Cerrar')); expect(find.text('Series'), findsNothing); expect(find.text('Borrar filtros'), findsNothing); expect(find.text('2026'), findsOneWidget);
    await tab('Mi colección'); expect(find.text('Series'), findsNothing); expect(find.text('0 / ${number(s.slots.length)}'), findsOneWidget);
    await s.setVisible(Scope.all); await tester.pumpAndSettle(); expect(s.slots.length, all); expect(find.text('Series'), findsOneWidget);
  });

  testWidgets('the map says how many coins there are of the country that is touched', (tester) async {
    for (final scale in [1.6, 1.0]) {
      final s = await pump(tester, scale: scale), p = piecesOf(s.coins).toList();
      s.items = {for (final (i, cc) in ['ES', 'ES', 'MC'].indexed) '$i': Item('$i', p.where((x) => x.coin.cc == cc).elementAt(i).key, 1)};
      await s.save(s.items['0']!);
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: StatsPage(s))); await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byType(EuropeMap), 300, scrollable: find.byType(Scrollable).first); await tester.pumpAndSettle();
      expect(find.text('2 de 25 países'), findsOneWidget);
      final map = find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == '_MapPainter');
      await tester.ensureVisible(map); await tester.pumpAndSettle();
      Future<void> touch(double x, double y) async { final r = tester.getRect(map); await tester.tapAt(r.topLeft + Offset(x, y) * (r.width / 1000)); await tester.pumpAndSettle(); }
      await touch(170, 820); expect(find.textContaining('España · 2 monedas'), findsOneWidget);
      await touch(400, 745); expect(find.textContaining('Mónaco · 1 moneda'), findsOneWidget);
      await touch(450, 560); expect(find.textContaining('Alemania · ninguna moneda'), findsOneWidget);
      await touch(400, 200); expect(find.text('2 de 25 países'), findsOneWidget, reason: 'the sea');
    }
  });

  testWidgets('the bar shrinks on the way down, comes back on the way up or at a touch, and hides nothing', (tester) async {
    final s = await pump(tester);
    Size size() => tester.getSize(find.descendant(of: find.byType(NavPill), matching: find.byType(BackdropFilter)));
    expect(size(), const Size(328, 64));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400)); await tester.pumpAndSettle(); expect(size(), const Size(240, 48));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 60)); await tester.pumpAndSettle(); expect(size(), const Size(328, 64));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400)); await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined)); await tester.pumpAndSettle(); expect(size(), const Size(328, 64)); expect(find.text('Qué cuenta como una moneda'), findsOneWidget);
    // The last thing of a page can be scrolled clear of it.
    await tester.scrollUntilVisible(find.text('Licencias de software'), 300, scrollable: find.byType(Scrollable).last); await tester.drag(find.byType(Scrollable).last, const Offset(0, -600)); await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.text('Licencias de software')).dy, lessThan(740 - 12 - 48)); expect(s.slots, isNotEmpty);
  });

  test('a scroll flips the bar only once it has gone far enough one way', () {
    var p = const PillState().scrolled(100, 106); expect(p.compact, isFalse);
    p = p.scrolled(106, 111); expect(p.compact, isTrue);
    p = p.scrolled(111, 105); expect(p.compact, isTrue); p = p.scrolled(105, 100); expect(p.compact, isFalse);
    expect(const PillState(compact: true, travel: 50).scrolled(40, 20).compact, isFalse, reason: 'near the top it is always open');
  });

  testWidgets('from a coin without a key to the guide, and a key is tried before it is kept', (tester) async {
    for (final scale in [1.6, 1.0]) {
      final s = await pump(tester, scale: scale), slot = s.slots.first;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async => c.method == 'Clipboard.getData' ? {'text': ' abc123 '} : null);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      Future<void> press(Finder f) async { await tester.ensureVisible(f); await tester.pumpAndSettle(); await tester.tap(f); await tester.pump(const Duration(milliseconds: 600)); await tester.pumpAndSettle(); }
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: DetailPage(s, slot, null))); await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Ver precio'), 100, scrollable: find.byType(Scrollable).first); await press(find.text('Ver precio'));
      expect(find.text('Precios con Numista'), findsOneWidget); expect(s.asked, isEmpty);
      for (final (trouble, kept) in [(Trouble.badKey, ''), (Trouble.offline, 'abc123')]) {
        s.answer = trouble;
        await tester.scrollUntilVisible(find.text('Pegar mi clave'), 100, scrollable: find.byType(Scrollable).first); await press(find.text('Pegar mi clave'));
        await press(find.text('Pegar')); await press(find.text('Guardar'));
        expect(s.tried.last, 'abc123'); expect(s.numistaKey, kept);
      }
      await tester.scrollUntilVisible(find.textContaining('¿Y si no quiero'), 200, scrollable: find.byType(Scrollable).first);
    }
  });

  testWidgets('each coin keeps its own ID, shared by the designs of a year, country and mint', (tester) async {
    final s = await pump(tester), german = s.coins.where((c) => c.cc == 'DE' && c.year == 2023 && c.commemorative).toList();
    String key(Coin c, String mint) => Piece(c, mint).key;
    final a = await s.addItem(key(german[0], 'J')), b = await s.addItem(key(german[1], 'J')), c = await s.addItem(key(german[0], 'A'));
    expect([a, b, c].map(s.nameOf), ['2023 DE J #1', '2023 DE J #2', '2023 DE A #1']);
    await s.deleteItem(b.id); expect(s.nameOf(await s.addItem(key(german[0], 'J'))), '2023 DE J #3', reason: 'a number is not given twice');
    await s.save(s.items[a.id]!.copyWith(grade: 'BU')); expect(s.nameOf(s.items[a.id]!), '2023 DE J #1');
    await s.changePiece(a.id, key(german[0], 'G')); expect(s.nameOf(s.items[a.id]!), '2023 DE G #1'); expect(s.items[a.id]!.grade, 'BU');
  });

  testWidgets('with only quantities there are buttons in place of details, and none already written is lost unasked', (tester) async {
    for (final scale in [1.6, 1.0]) {
      final s = await pump(tester, scale: scale), slot = s.slots.firstWhere((x) => x.coin.id.startsWith('c-2024-cy'));
      await s.save((await s.addItem(slot.key)).copyWith(grade: 'BU', from: 'Ana'));
      s.prices[slot.key] = Price(1, 'x', {'xf': 700, 'unc': 800}, DateTime.now());
      Future<void> press(Finder f) async { await tester.ensureVisible(f); await tester.pumpAndSettle(); await tester.tap(f); await tester.pumpAndSettle(); }
      await tester.tap(find.byIcon(Icons.settings_outlined)); await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Solo la cantidad'), 100, scrollable: find.byType(Scrollable).last); await press(find.text('Solo la cantidad')); expect(s.profiles, isFalse);
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: DetailPage(s, slot, null))); await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byTooltip('Añadir una'), 100, scrollable: find.byType(Scrollable).first);
      expect(find.text('2024 CY #1'), findsNothing);
      await press(find.byTooltip('Añadir una')); await press(find.byTooltip('Añadir una')); expect(s.owned[slot.key], 3);
      expect(s.worth, (total: 2200.0, without: 0), reason: 'one BU, and two taken as circulated');
      await press(find.byTooltip('Quitar una')); await press(find.byTooltip('Quitar una')); expect(s.items.values.single.from, 'Ana', reason: 'the blank ones go first');
      await press(find.byTooltip('Quitar una')); expect(find.text('¿Quitar 2024 CY #1?'), findsOneWidget); await press(find.text('Cancelar')); expect(s.items.length, 1);
      await s.setProfiles(true); await tester.pumpAndSettle(); expect(find.text('BU · Ana'), findsOneWidget);
    }
  });

  testWidgets('one button clears every filter', (tester) async {
    await pump(tester);
    Future<void> press(Finder f) async { await tester.ensureVisible(f); await tester.pumpAndSettle(); await tester.tap(f); await tester.pumpAndSettle(); }
    expect(find.text('Borrar filtros'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'chipre'); await tester.pumpAndSettle();
    await press(find.byTooltip('Filtros')); for (final y in ['2024', '2023']) { await press(find.descendant(of: find.byType(BottomSheet), matching: find.text(y))); } expect(find.textContaining('Ver '), findsOneWidget); await press(find.textContaining('Ver ')); expect(find.widgetWithText(PickedChip, '2023'), findsOneWidget);
    await press(find.text('Borrar filtros'));
    expect(tester.testTextInput.isVisible, isFalse, reason: 'the keyboard must not cover the tabs');
    expect(find.text('Borrar filtros'), findsNothing); expect(find.text('chipre'), findsNothing); expect(find.text('2026'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'zzzz'); await tester.pumpAndSettle();
    await press(find.text('Ver todas las monedas'));
    expect(find.text('2026'), findsOneWidget);
  });

  testWidgets('the way of counting changes the total and keeps the coins', (tester) async {
    final s = await pump(tester);
    final before = s.slots.length;
    await s.addItem(s.slots.first.key);
    await tester.tap(find.text('Ajustes')); await tester.pumpAndSettle();
    await tester.tap(find.text('Por diseño')); await tester.pumpAndSettle();
    expect(s.slots.length, lessThan(before)); expect(Progress.of(s.slots, s.owned).have, 1);
  });

  testWidgets('the rarity chip ends where the other facts do', (tester) async {
    tester.view..physicalSize = const Size(360, 740)..devicePixelRatio = 1; addTearDown(tester.view.reset); languageForTests = 'es';
    final s = MemoryStore(CountBy.yearAndMint);
    final slot = s.slots.firstWhere((x) => x.coin.id.startsWith('c-2007-mc'));
    await tester.pumpWidget(MaterialApp(home: DetailPage(s, slot, null))); await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byType(RarityChip), 100, scrollable: find.byType(Scrollable).first); await tester.pumpAndSettle();
    expect(tester.getTopRight(find.byType(RarityChip)).dx, closeTo(tester.getTopRight(find.text('20.000')).dx, 0.5));
    await tester.tap(find.byType(RarityChip)); await tester.pumpAndSettle();
    expect(find.byType(RarityChip), findsNWidgets(6));
  });

  testWidgets('the language can be picked, and changes at once everywhere', (tester) async {
    tester.view..physicalSize = const Size(360, 740)..devicePixelRatio = 1; addTearDown(tester.view.reset);
    languageForTests = null; addTearDown(() { language.value = null; languageForTests = 'es'; });
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')]; addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(Euromania(MemoryStore(CountBy.yearAndMint))); await tester.pumpAndSettle();
    await tester.tap(find.text('Settings')); await tester.pumpAndSettle();
    expect(find.text('Language · Idioma'), findsOneWidget);
    await tester.tap(find.text('Español')); await tester.pumpAndSettle();
    expect(find.text('Idioma · Language'), findsOneWidget); expect(find.text('Settings'), findsNothing); expect(find.text('Ajustes'), findsNWidgets(2));
    for (final tab in ['Mi colección', 'Amigos', 'Explorar']) { await tester.tap(find.text(tab).last); await tester.pumpAndSettle(); expect(find.text(tab), findsNWidgets(2)); }
    expect(find.text('Germany'), findsNothing); expect(find.textContaining('Alemania'), findsWidgets);
    expect(MaterialLocalizations.of(tester.element(find.byType(Home))).cancelButtonLabel, 'Cancelar');
    await tester.tap(find.text('Ajustes')); await tester.pumpAndSettle(); await tester.tap(find.text('El del móvil')); await tester.pumpAndSettle();
    expect(find.text('Settings'), findsNWidgets(2));
  });

  testWidgets('the notice of the added coins goes away by itself', (tester) async {
    final s = await pump(tester); await s.setVisible(Scope.ordinary); await tester.pumpAndSettle();
    await tester.tap(find.text('Mi colección').last); await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('España'), 200, scrollable: find.byType(Scrollable).last); await tester.pumpAndSettle(); await tester.tap(find.text('España')); await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Añadir las que faltan').first); await tester.pumpAndSettle(); expect(find.text('Deshacer'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); await tester.pumpAndSettle(); expect(find.text('Deshacer'), findsNothing); expect(s.owned, hasLength(8));
  });

  testWidgets('a series opens with its coins, to put in and take out one by one or all at once', (tester) async {
    final s = await pump(tester, scale: 1.3); await s.setVisible(Scope.ordinary); await tester.pumpAndSettle();
    await tester.tap(find.text('Mi colección').last); await tester.pumpAndSettle();
    expect(find.text('0 series completas'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('España'), 200, scrollable: find.byType(Scrollable).last); await tester.pumpAndSettle(); await tester.tap(find.text('España')); await tester.pumpAndSettle();
    expect(find.byType(SeriesPage), findsOneWidget); expect(find.text('0/8'), findsWidgets);
    await tester.tap(find.byTooltip('Añadir las que faltan').first); await tester.pumpAndSettle();
    expect(s.owned, hasLength(8)); expect(find.text('8 monedas añadidas'), findsOneWidget); await tester.tap(find.text('Deshacer')); await tester.pumpAndSettle(); expect(s.owned, isEmpty);
    // The whole card opens the series, coins and all, and adds nothing.
    await tester.tap(find.text('50 c').first); await tester.pumpAndSettle();
    expect(find.byType(YearSetPage), findsOneWidget); expect(s.owned, isEmpty); expect(find.text('Tienes 0 de 8'), findsOneWidget);
    Future<void> press(Finder f) async { await tester.scrollUntilVisible(f, 100, scrollable: find.byType(Scrollable).last); await tester.ensureVisible(f); await tester.pumpAndSettle(); await tester.tap(f); await tester.pumpAndSettle(); }
    await press(find.byTooltip('Añadir una de 50 céntimos')); await press(find.byTooltip('Añadir una de 50 céntimos')); expect(s.owned, {'r-es-2025-50c': 2});
    await press(find.byTooltip('Quitar una de 50 céntimos')); expect(s.owned, {'r-es-2025-50c': 1});
    final plus = find.descendant(of: find.byTooltip('Añadir una de 50 céntimos'), matching: find.byIcon(Icons.add_rounded));
    expect(IconTheme.of(tester.element(plus)).color, Theme.of(tester.element(plus)).colorScheme.onPrimary);
    // One with details asks first.
    await s.save(s.items.values.single.copyWith(from: 'Ana')); await press(find.byTooltip('Quitar una de 50 céntimos')); expect(find.text('Quitar'), findsOneWidget); await tester.tap(find.text('Cancelar')); await tester.pumpAndSettle(); expect(s.owned, hasLength(1));
    await press(find.text('50 céntimos')); expect(find.byType(DetailPage), findsOneWidget); await tester.pageBack(); await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).last, const Offset(0, 900)); await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir las que faltan')); await tester.pumpAndSettle(); expect(find.text('Serie completa'), findsOneWidget); expect(s.owned, hasLength(8));
    await tester.tap(find.text('Vaciar')); await tester.pumpAndSettle(); await tester.tap(find.text('Vaciar').last); await tester.pumpAndSettle(); expect(s.owned, isEmpty);
  });

  testWidgets('what somebody collects is asked once', (tester) async {
    tester.view..physicalSize = const Size(360, 740)..devicePixelRatio = 1; addTearDown(tester.view.reset); languageForTests = 'es';
    final s = MemoryStore(CountBy.yearAndMint)..chosen = false;
    await tester.pumpWidget(MaterialApp(home: Home(s))); await tester.pumpAndSettle();
    expect(find.text('¿Qué coleccionas?'), findsOneWidget); await tester.tap(find.text('Solo series')); await tester.pumpAndSettle();
    expect(find.text('¿Qué coleccionas?'), findsNothing); expect(s.visible, Scope.ordinary); expect(s.slots.any((x) => x.coin.commemorative), isFalse);
    await tester.tap(find.byTooltip('Filtros')); await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('1 c'), 200, scrollable: find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first); await tester.pumpAndSettle(); await tester.tap(find.text('1 c')); await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Ver ')); await tester.pumpAndSettle(); expect(find.text('1 céntimo'), findsWidgets);
    expect(find.text('2 euros, corriente'), findsNothing); expect(find.text('Borrar filtros'), findsOneWidget);
  });
}
