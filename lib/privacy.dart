import 'package:material_ui/material_ui.dart';

import 'domain.dart';

/// The same words as PRIVACY.md, which the shop links to: a test compares them.
const privacyDate = '30-12-2026';
const privacy = <(String, String, String, String)>[
  ('Quién la hace', 'Euromania la hace ricgg, y su código es público en github.com/ricgg/euromania. Para cualquier pregunta sobre tus datos, escribe en github.com/ricgg/euromania/issues.',
    'Who makes it', 'Euromania is made by ricgg, and its code is public at github.com/ricgg/euromania. For any question about your data, write at github.com/ricgg/euromania/issues.'),
  ('En resumen', 'Tu colección se guarda en tu móvil. No hay publicidad ni estadísticas de uso, no hace falta crear una cuenta y no se venden datos. Solo sale algo del móvil cuando usas una de las funciones de abajo.',
    'In short', 'Your collection is kept on your phone. There are no adverts or usage statistics, no account is needed and no data is sold. Something leaves the phone only when you use one of the features below.'),
  ('Lo que se queda en el móvil', 'Tus monedas y sus fichas, notas, procedencia y fotos, tus colecciones propias, los precios consultados y los ajustes. Las fotos se recortan en el propio móvil. Si tienes activada la copia de seguridad de Android, Google puede guardar una copia en tu cuenta.',
    'What stays on the phone', 'Your coins and their details, notes, origin and photos, your own collections, the prices you looked up and the settings. Photos are cropped on the phone itself. If Android backup is on, Google may keep a copy in your account.'),
  ('Cámara y fotos', 'La app solo recibe la foto que haces o las que eliges. No ve el resto de tu galería.',
    'Camera and photos', 'The app only receives the photo you take or the ones you choose. It does not see the rest of your gallery.'),
  ('Si compartes tu colección', 'Es opcional. El nombre que pongas, qué monedas de euro tienes, cuántas y su estado se cifran en el móvil y se guardan en Firebase, de Google, en Europa, con un identificador anónimo. Solo puede leerlo quien tenga tu ID. No se suben fotos, notas, procedencia ni tus colecciones propias. «Dejar de compartir» lo borra.',
    'If you share your collection', 'It is optional. The name you enter, which euro coins you have, how many and their condition are encrypted on the phone and kept in Firebase, by Google, in Europe, with an anonymous identifier. Only those with your ID can read it. No photos, notes, origin or collections of your own are uploaded. "Stop sharing" deletes it.'),
  ('Si pides precios', 'Es opcional y con tu propia clave de Numista, que se guarda protegida en el móvil. La app envía a Numista esa clave y la moneda que consultas. Se aplica la política de privacidad de Numista.',
    'If you ask for prices', 'It is optional and uses your own Numista key, kept protected on the phone. The app sends Numista that key and the coin you look up. Numista\'s privacy policy applies.'),
  ('Conexiones', 'Como en cualquier conexión, Google, Numista o GitHub ven tu dirección IP cuando la app habla con ellos. A GitHub solo se conecta la versión que no viene de Google Play, para buscar actualizaciones. Los enlaces a otras webs se abren en tu navegador.',
    'Connections', 'As with any connection, Google, Numista or GitHub see your IP address when the app talks to them. Only the version that does not come from Google Play connects to GitHub, to look for updates. Links to other sites open in your browser.'),
  ('Copias en archivo', 'La copia de seguridad es un archivo sin cifrar con tus datos y fotos, y va adonde tú lo guardes. No lleva la clave de Numista ni tu ID para compartir.',
    'Backup files', 'The backup is an unencrypted file with your data and photos, and goes where you save it. It has neither your Numista key nor your share ID.'),
  ('Borrar tus datos', 'Pulsa «Dejar de compartir» si compartías, y después desinstala la app o borra sus datos en los ajustes de Android. Los archivos de copia los borras tú donde los guardaste.',
    'Deleting your data', 'Press "Stop sharing" if you were sharing, then uninstall the app or clear its data in the Android settings. Delete backup files yourself wherever you saved them.'),
];

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(t('Privacidad', 'Privacy'))), body: SafeArea(child: SelectionArea(child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
    for (final (titleEs, es, titleEn, en) in privacy) ...[Text(t(titleEs, titleEn), style: Theme.of(context).textTheme.titleMedium), const SizedBox(height: 4), Text(t(es, en)), const SizedBox(height: 22)],
    Text(t('Vigente desde el $privacyDate', 'In force since $privacyDate'), style: Theme.of(context).textTheme.bodySmall),
  ]))));
}
