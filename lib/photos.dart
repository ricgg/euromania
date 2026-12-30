import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'crop_page.dart';
import 'domain.dart';
import 'store.dart';

/// Asks for the camera or the gallery and gives back where the photos are, none when it is left. When it is switched on, each goes through the crop.
Future<List<String>> pickPhotos(BuildContext context, Store store) async {
  final navigator = Navigator.of(context);
  final camera = await showModalBottomSheet<bool>(context: context, showDragHandle: true, isScrollControlled: true, builder: (c) => SafeArea(child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
    ListTile(leading: const Icon(Icons.photo_camera), title: Text(t('Hacer una foto', 'Take a photo')), onTap: () => Navigator.pop(c, true)),
    ListTile(leading: const Icon(Icons.photo_library), title: Text(t('Elegir de la galería', 'Choose from the gallery')), onTap: () => Navigator.pop(c, false)),
    const Divider(indent: 16, endIndent: 16),
    ListenableBuilder(listenable: store, builder: (_, _) => SwitchListTile(value: store.cropPhotos, onChanged: store.setCropPhotos, secondary: const Icon(Icons.auto_fix_high_rounded), title: Text(t('Recortar y mejorar', 'Crop and improve')),
      subtitle: Text(t('Deja solo la moneda, con el mismo fondo y la misma luz en todas. Mejor desde arriba y con la moneda entera.', 'Leaves only the coin, with the same background and light in all. Best from straight above, with the whole coin in view.')))),
    const SizedBox(height: 8),
  ]))));
  if (camera == null) return const [];
  final pick = ImagePicker(), crop = store.cropPhotos, side = crop ? 2200.0 : 1600.0;
  final x = camera ? [?await pick.pickImage(source: ImageSource.camera, maxWidth: side, maxHeight: side, imageQuality: 90)] : await pick.pickMultiImage(maxWidth: side, maxHeight: side, imageQuality: 90);
  if (!crop) return [for (final f in x) f.path];
  return [for (final f in x) ?await navigator.push<String>(MaterialPageRoute(builder: (_) => CropPage(f.path)))];
}

void photoFailed(ScaffoldMessengerState messenger) => messenger.showSnackBar(SnackBar(content: Text(t('No se ha podido guardar la foto', 'The photo could not be saved'))));

Future<bool> confirm(BuildContext context, String question, {String? yes}) async => await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: Text(question), actions: [
  TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('Cancelar', 'Cancel'))),
  TextButton(onPressed: () => Navigator.pop(c, true), child: Text(yes ?? t('Borrar', 'Delete'))),
])) ?? false;

/// A photo on the whole screen, to zoom in, delete or, with [onCover], put first.
void openPhoto(BuildContext context, File file, {required Future<void> Function() onDelete, VoidCallback? onCover}) => showDialog<void>(context: context, builder: (c) => Dialog.fullscreen(backgroundColor: Colors.black, child: SafeArea(child: Stack(children: [
  Positioned.fill(child: InteractiveViewer(maxScale: 6, child: Image.file(file, errorBuilder: (_, _, _) => const Icon(Icons.broken_image, color: Colors.white)))),
  Row(children: [
    IconButton.filledTonal(tooltip: t('Cerrar', 'Close'), onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close)),
    const Spacer(),
    if (onCover != null) IconButton.filledTonal(tooltip: t('Usar como foto principal', 'Use as main photo'), onPressed: () { Navigator.pop(c); onCover(); }, icon: const Icon(Icons.star_outline)),
    IconButton.filledTonal(tooltip: t('Borrar foto', 'Delete photo'), onPressed: () async {
      if (await confirm(c, t('¿Borrar esta foto?', 'Delete this photo?')) && c.mounted) { Navigator.pop(c); await onDelete(); }
    }, icon: const Icon(Icons.delete_outline)),
  ]),
]))));

/// My photos in small, and the button for more.
class PhotoRow extends StatelessWidget {
  const PhotoRow({super.key, required this.files, required this.onOpen, required this.onAdd});
  final List<File> files;
  final void Function(int index) onOpen;
  final VoidCallback onAdd;
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
    for (final (i, f) in files.indexed) Semantics(button: true, label: t('Ver foto', 'View photo'), child: InkWell(onTap: () => onOpen(i), child: ClipRRect(borderRadius: BorderRadius.circular(18),
      child: Image.file(f, width: 96, height: 96, fit: BoxFit.cover, cacheWidth: 300, errorBuilder: (_, _, _) => const SizedBox.square(dimension: 96, child: Icon(Icons.broken_image)))))),
    SizedBox.square(dimension: 96, child: OutlinedButton(style: OutlinedButton.styleFrom(padding: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
      onPressed: onAdd, child: Icon(Icons.add_a_photo_outlined, semanticLabel: t('Añadir fotos', 'Add photos')))),
  ]);
}
