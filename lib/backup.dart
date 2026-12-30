import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'domain.dart';
import 'items.dart';
import 'own.dart';

/// What a backup file brought.
typedef Restored = ({int coins, int own, int collections, int photos});

/// The file is not a backup, or comes from a later version of the app.
class BackupException implements Exception { const BackupException({this.newer = false}); final bool newer; }

const _format = 1, _data = 'euromania.json';

/// The tables that go in a backup, with their columns: nothing else is read from a file.
const _tables = {
  'own_collection': ['id', 'name', 'added'], 'own_coin': ['id', 'collection', 'added', 'data'],
  'item': ['id', 'piece', 'added', 'grade', 'how', 'giver', 'place', 'acquired', 'note', 'photos', 'number'],
  'friend': ['id', 'name', 'sentAt', 'pieces', 'code', 'grades'], 'price': ['piece', 'typeId', 'title', 'prices', 'at', 'issueId'], 'price_log': ['piece', 'day', 'at', 'prices'],
};

/// The settings worth keeping. Not the Numista key nor the right to change what is shared: a file may end up anywhere.
const _settings = {'language', 'countBy', 'visible', 'profiles', 'name', 'cropPhotos', 'refreshDays', 'autoPrice', 'chartDrawings'};

String _numberKey(String code) => 'number $code';
final _photoName = RegExp(r'^[A-Za-z0-9_-]{1,80}\.[A-Za-z0-9]{2,5}$');

/// Everything the collector has put in, with their photos, in one zip; or only one of their own collections.
Future<void> writeBackup(Database db, Directory photos, SharedPreferences prefs, File out, {String? collection}) async {
  final tables = <String, List<Map<String, Object?>>>{};
  for (final MapEntry(key: name, value: columns) in _tables.entries) {
    if (collection != null && !name.startsWith('own_')) continue;
    tables[name] = await db.query(name, columns: columns, where: collection == null ? null : name == 'own_coin' ? 'collection = ?' : 'id = ?', whereArgs: collection == null ? null : [collection]);
  }
  final settings = {if (collection == null) for (final k in prefs.getKeys()) if (_settings.contains(k) || k.startsWith('number ')) k: prefs.get(k)};
  final names = {for (final r in tables['item'] ?? const <Map<String, Object?>>[]) ...Item.fromRow(r).photos, for (final r in tables['own_coin']!) ...OwnCoin.fromRow(r).photos};
  final zip = ZipFileEncoder()..create(out.path);
  try {
    zip.addArchiveFile(ArchiveFile.string(_data, jsonEncode({'euromania': _format, 'made': DateTime.now().toIso8601String(), 'tables': tables, 'settings': settings})));
    for (final n in names) { final f = File('${photos.path}/$n'); if (await f.exists()) await zip.addFile(f, 'photos/$n', ZipFileEncoder.store); }
  } finally { await zip.close(); }
}

/// Adds what the phone lacks. What it already has stays as it is, so the same file can be taken twice, or on a phone in use, and nothing is lost.
Future<Restored> readBackup(Database db, Directory photos, SharedPreferences prefs, File from, String? Function(String piece) codeOf) async {
  final input = InputFileStream(from.path);
  try {
    final Archive zip; final Map<String, Object?> json;
    try {
      zip = ZipDecoder().decodeStream(input);
      final data = zip.findFile(_data);
      if (data == null || data.size > 60000000) throw const BackupException();
      json = jsonDecode(utf8.decode(data.readBytes()!)) as Map<String, Object?>;
    } on BackupException { rethrow; } on Object { throw const BackupException(); }
    final format = json['euromania'];
    if (format is! int) throw const BackupException();
    if (format > _format) throw const BackupException(newer: true);

    final rows = <String, List<Map<String, Object?>>>{}, wanted = <String>{};
    try {
      final tables = json['tables'] as Map<String, Object?>;
      for (final MapEntry(key: name, value: columns) in _tables.entries) {
        rows[name] = [for (final r in tables[name] as List? ?? const []) {for (final c in columns) c: (r as Map)[c]}];
      }
      // Read as the app will, so that a broken row stops it here, before anything is written.
      rows['item'] = [for (final r in rows['item']!) if (codeOf(Item.fromRow(r).piece) != null) r];
      for (final r in rows['item']!) { wanted.addAll(Item.fromRow(r).photos); }
      for (final r in rows['own_coin']!) { wanted.addAll(OwnCoin.fromRow(r).photos); }
      for (final r in rows['own_collection']!) { OwnCollection.fromRow(r); }
      for (final r in rows['friend']!) { Map<String, int>.from(jsonDecode(r['pieces'] as String) as Map); for (final v in (jsonDecode(r['grades'] as String) as Map).values) { List<String>.from(v as List); } r['name'] as String; r['id'] as String; r['sentAt'] as int; r['code'] as String?; }
      for (final r in [...rows['price']!, ...rows['price_log']!]) { for (final v in (jsonDecode(r['prices'] as String) as Map).values) { v as num; } r['piece'] as String; r['at'] as int; }
      for (final r in rows['price']!) { r['typeId'] as int; r['title'] as String; r['issueId'] as int?; }
      for (final r in rows['price_log']!) { r['day'] as String; }
      if (!wanted.every(_photoName.hasMatch)) throw const BackupException();
    } on BackupException { rethrow; } on Object { throw const BackupException(); }

    var kept = 0;
    for (final n in wanted) {
      final f = zip.findFile('photos/$n'), to = File('${photos.path}/$n');
      if (f == null || f.size > 40000000 || await to.exists()) continue;
      // Whole or not at all, should the app be closed half way.
      final part = await File('${to.path}.part').writeAsBytes(f.readBytes()!, flush: true);
      await part.rename(to.path); kept++;
    }

    final settings = json['settings'] is Map ? json['settings'] as Map : const {}, last = <String, int>{};
    int lastOf(String code) => last[code] ??= prefs.getInt(_numberKey(code)) ?? 0;
    var coins = 0, own = 0, collections = 0;
    await db.transaction((tx) async {
      Future<Set<Object?>> ids(String table) async => {for (final r in await tx.query(table, columns: ['id'])) r['id']};
      final here = await tx.query('item', columns: ['id', 'piece', 'number']), have = {for (final r in here) r['id']};
      final used = {for (final r in here) '${codeOf(r['piece'] as String)}#${r['number']}'};
      final fresh = [for (final r in rows['item']!) if (have.add(r['id'])) r];
      for (final r in [...here, ...fresh]) { final code = codeOf(r['piece'] as String), n = r['number'] as int? ?? 0; if (code != null && n > lastOf(code)) last[code] = n; }
      for (final MapEntry(:key, :value) in settings.entries) {
        if (key is String && key.startsWith('number ') && value is int) { final code = key.substring(7); if (value > lastOf(code)) last[code] = value; }
      }
      for (final r in fresh) {
        // It keeps its number unless another coin here has it.
        final code = codeOf(r['piece'] as String)!; var n = r['number'] as int? ?? 0;
        if (n == 0 || !used.add('$code#$n')) { n = last[code] = lastOf(code) + 1; used.add('$code#$n'); }
        await tx.insert('item', {...r, 'number': n}); coins++;
      }
      final sets = await ids('own_collection');
      for (final r in rows['own_collection']!) { if (sets.add(r['id'])) { await tx.insert('own_collection', r); collections++; } }
      final mine = await ids('own_coin');
      for (final r in rows['own_coin']!) { if (sets.contains(r['collection']) && mine.add(r['id'])) { await tx.insert('own_coin', r); own++; } }
      for (final table in ['friend', 'price', 'price_log']) { for (final r in rows[table]!) { await tx.insert(table, r, conflictAlgorithm: ConflictAlgorithm.ignore); } }
    });
    for (final MapEntry(key: code, value: n) in last.entries) { await prefs.setInt(_numberKey(code), n); }
    // Only those not chosen here yet, as on a new phone.
    for (final MapEntry(:key, :value) in settings.entries) {
      if (!_settings.contains(key) || prefs.containsKey(key as String)) continue;
      switch ((key, value)) {
        case ('profiles' || 'cropPhotos' || 'autoPrice', final bool v): await prefs.setBool(key, v);
        case ('refreshDays', final int v): await prefs.setInt(key, v.clamp(1, 365));
        case ('language' || 'countBy' || 'visible' || 'name' || 'chartDrawings', final String v): await prefs.setString(key, v);
      }
    }
    return (coins: coins, own: own, collections: collections, photos: kept);
  } finally { await input.close(); }
}

const _files = MethodChannel('euromania/files');

/// Asks where to leave a file, the phone or a cloud. Null where the system has no way to ask, and it is shared instead.
Future<bool?> saveAs(File file, String name) async {
  try { return await _files.invokeMethod<bool>('save', {'path': file.path, 'name': name}); } on MissingPluginException { return null; }
}

String restoredText(Restored r) {
  final n = r.coins + r.own;
  if (n == 0 && r.collections == 0 && r.photos == 0) return t('Ya lo tenías todo: no ha hecho falta añadir nada', 'You already had it all: there was nothing to add');
  return [n == 1 ? t('1 moneda recuperada', '1 coin restored') : t('${number(n)} monedas recuperadas', '${number(n)} coins restored'),
    if (r.collections > 0) r.collections == 1 ? t('1 colección', '1 collection') : t('${r.collections} colecciones', '${r.collections} collections'),
    if (r.photos > 0) r.photos == 1 ? t('1 foto', '1 photo') : t('${number(r.photos)} fotos', '${number(r.photos)} photos')].join(' · ');
}
