import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'backup.dart';
import 'domain.dart';
import 'store.dart';
import 'style.dart';

/// Saves everything, or one collection of my own, where the user says.
Future<void> saveBackup(BuildContext context, Store store, {String? collection, String? title}) async {
  final messenger = ScaffoldMessenger.of(context), box = context.findRenderObject() as RenderBox?;
  final origin = box == null ? null : box.localToGlobal(Offset.zero) & Size(box.size.width, 100);
  void say(String s) => messenger..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(s)));
  final day = DateTime.now().toIso8601String().substring(0, 10), what = title == null ? '' : '${fold(title).replaceAll(RegExp('[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '')}-';
  final name = 'euromania-$what$day.zip';
  File? file;
  try {
    file = await store.exportBackup(name, collection: collection);
    final saved = await saveAs(file, name);
    if (saved == null) { await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'application/zip')], sharePositionOrigin: origin)); return; }
    if (saved) say(collection == null ? t('Copia guardada', 'Backup saved') : t('Colección guardada', 'Collection saved'));
  } on Object { say(t('No se ha podido guardar', 'It could not be saved')); } finally {
    try { if (Platform.isAndroid) await file?.delete(); } on FileSystemException { /* The system clears it. */ }
  }
}

Future<void> restoreBackup(BuildContext context, Store store) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String s) => messenger..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(s)));
  try {
    final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'Euromania', extensions: ['zip'], mimeTypes: ['application/zip', 'application/x-zip-compressed', 'application/octet-stream'], uniformTypeIdentifiers: ['public.zip-archive'])]);
    if (f == null) return;
    say(t('Recuperando…', 'Restoring…'));
    say(restoredText(await store.importBackup(f.openRead())));
  } on BackupException catch (e) { say(e.newer ? t('Esa copia es de una versión más nueva. Actualiza Euromania y prueba otra vez.', 'That backup is from a newer version. Update Euromania and try again.') : t('Ese archivo no es una copia de Euromania', 'That file is not a Euromania backup'));
  } on Object { say(t('No se ha podido abrir el archivo', 'The file could not be opened')); }
}

/// In the settings.
class BackupSettings extends StatefulWidget {
  const BackupSettings(this.store, {super.key});
  final Store store;
  @override
  State<BackupSettings> createState() => _BackupSettingsState();
}

class _BackupSettingsState extends State<BackupSettings> {
  bool busy = false;
  Future<void> run(Future<void> Function(BuildContext, Store) what) async { setState(() => busy = true); try { await what(context, widget.store); } finally { if (mounted) setState(() => busy = false); } }
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    SectionTitle(t('Copia de seguridad', 'Backup')),
    Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(t('Un archivo con todas tus monedas, sus fichas y fotos, tus otras colecciones, amigos y precios. Guárdalo fuera del móvil, por ejemplo en Drive.', 'One file with all your coins, their details and photos, your other collections, friends and prices. Keep it off the phone, for example in Drive.')),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(onPressed: busy ? null : () => run(saveBackup), icon: const Icon(Icons.save_alt_rounded, size: 20), label: Text(t('Guardar una copia', 'Save a backup'))),
        OutlinedButton.icon(onPressed: busy ? null : () => run(restoreBackup), icon: const Icon(Icons.restore_rounded, size: 20), label: Text(t('Importar una copia', 'Import a backup'))),
      ]),
    ])),
    Note(t('Al importar se añade lo que falte: no se borra ni se cambia nada. La clave de Numista y tu ID para compartir no van en el archivo, por seguridad.', 'Importing adds what is missing: nothing is deleted or changed. Your Numista key and share ID are not in the file, for safety.')),
  ]);
}
