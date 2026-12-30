import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'domain.dart';
import 'prices.dart';
import 'store.dart';

Uri _site(String path) => Uri.https(t('es.numista.com', 'en.numista.com'), path);

/// Asks for the key, tries it with Numista and keeps it if it works. True when there is a new key.
Future<bool> askNumistaKey(BuildContext context, Store store) async {
  final messenger = ScaffoldMessenger.of(context), field = TextEditingController();
  final v = await showDialog<String>(context: context, builder: (c) => StatefulBuilder(builder: (c, redraw) => AlertDialog(
    title: Text(t('Clave de Numista', 'Numista key')),
    content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(controller: field, obscureText: true, autocorrect: false, enableSuggestions: false, onChanged: (_) => redraw(() {}), decoration: InputDecoration(labelText: t('Tu clave', 'Your key'))),
      const SizedBox(height: 12),
      OutlinedButton.icon(icon: const Icon(Icons.content_paste), label: Text(t('Pegar', 'Paste')), onPressed: () async {
        final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
        if (c.mounted) redraw(() => field.text = text);
      }),
    ]),
    actions: [
      if (store.numistaKey.isNotEmpty) TextButton(onPressed: () => Navigator.pop(c, ''), child: Text(t('Quitar', 'Remove'))),
      TextButton(onPressed: () => Navigator.pop(c), child: Text(t('Cancelar', 'Cancel'))),
      FilledButton(onPressed: field.text.trim().isEmpty ? null : () => Navigator.pop(c, field.text.trim()), child: Text(t('Guardar', 'Save'))),
    ])));
  if (v == null) return false;
  void say(String text) => messenger..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(text)));
  if (v.isEmpty) { await store.setNumistaKey(''); say(t('Clave quitada', 'Key removed')); return false; }
  say(t('Comprobando la clave…', 'Checking the key…'));
  final trouble = await store.tryKey(v);
  if (trouble == Trouble.badKey) { say(t('Numista no reconoce esa clave. Cópiala entera y pégala otra vez.', 'Numista does not recognise that key. Copy all of it and paste it again.')); return false; }
  await store.setNumistaKey(v);
  say(trouble == null ? t('¡Lista! Ya puedes ver los precios.', 'Done! You can see the prices now.')
    : t('Clave guardada, pero no se ha podido comprobar: ${PriceException(trouble).message.toLowerCase()}.', 'Key saved, but it could not be checked: ${PriceException(trouble).message.toLowerCase()}.'));
  return true;
}

/// What Numista is and how to get its free key, a step at a time.
class NumistaPage extends StatelessWidget {
  const NumistaPage(this.store, {super.key});
  final Store store;

  Future<void> _open(BuildContext context, String path) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try { opened = await launchUrl(_site(path), mode: LaunchMode.externalApplication); } catch (_) { opened = false; }
    if (!opened) messenger.showSnackBar(SnackBar(content: Text(t('No se ha podido abrir la página', 'The page could not be opened'))));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), text = theme.textTheme, colors = theme.colorScheme;
    Widget title(String s) => Padding(padding: const EdgeInsets.only(top: 24, bottom: 8), child: Text(s, style: text.titleLarge));
    Widget box(Widget child, [Color? color]) => Container(width: double.infinity, padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: color ?? colors.surfaceContainer, borderRadius: BorderRadius.circular(16)), child: child);
    Widget step(int n, String name, String how, {String? button, IconData icon = Icons.open_in_new, VoidCallback? go, bool main = false}) => Padding(padding: const EdgeInsets.only(bottom: 8), child: box(Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
      CircleAvatar(radius: 14, backgroundColor: colors.primary, child: Text('$n', textScaler: TextScaler.noScaling, style: TextStyle(color: colors.onPrimary, fontSize: 14, fontWeight: FontWeight.bold))),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
        Text(name, style: text.titleMedium), Text(how),
        if (button != null) main ? FilledButton.icon(onPressed: go, icon: Icon(icon), label: Text(button)) : OutlinedButton.icon(onPressed: go, icon: Icon(icon, size: 18), label: Text(button)),
      ])),
    ])));
    Widget question(String q, String a) => ExpansionTile(tilePadding: EdgeInsets.zero, shape: const Border(), expandedCrossAxisAlignment: CrossAxisAlignment.start, childrenPadding: const EdgeInsets.only(bottom: 12), title: Text(q), children: [Text(a)]);
    return Scaffold(
      appBar: AppBar(title: Text(t('Precios con Numista', 'Prices from Numista'))),
      body: SafeArea(child: ListenableBuilder(listenable: store, builder: (context, _) => ListView(padding: const EdgeInsets.all(16), children: [
        if (store.numistaKey.isNotEmpty) box(Row(spacing: 12, children: [const Icon(Icons.check_circle, color: Color(0xFF1F7A4D)), Expanded(child: Text(t('Ya tienes la clave puesta: no hace falta que hagas nada más.', 'Your key is in place: there is nothing else to do.')))]), colors.secondaryContainer),
        title(t('Qué es Numista', 'What Numista is')),
        Text(t('Es un catálogo de monedas de todo el mundo, hecho entre coleccionistas. Euromania le pregunta cuánto se estima que vale cada moneda según su estado.', 'It is a catalogue of coins from all over the world, made by collectors. Euromania asks it what each coin is estimated to be worth in its condition.')),
        const SizedBox(height: 8),
        Text(t('Para responder, Numista pide una clave personal. Es gratis, no pide tarjeta y se saca en unos minutos.', 'To answer, Numista asks for a personal key. It is free, needs no card and takes a few minutes to get.')),
        Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => _open(context, '/'), icon: const Icon(Icons.public), label: Text(t('Visitar numista.com', 'Visit numista.com')))),
        title(t('Cómo conseguir tu clave', 'How to get your key')),
        step(1, t('Crea tu cuenta', 'Create your account'), t('Elige un nombre de usuario, una contraseña y pon tu correo. Si ya tienes cuenta, pasa al paso 3.', 'Choose a user name and a password, and give your email. If you already have an account, go to step 3.'),
          button: t('Crear cuenta en Numista', 'Create a Numista account'), go: () => _open(context, '/connexion/inscription.php')),
        step(2, t('Confirma tu correo', 'Confirm your email'), t('Numista te envía un mensaje. Ábrelo y pulsa el enlace. Si no lo ves, mira en spam.', 'Numista sends you a message. Open it and press the link. If you cannot see it, look in spam.')),
        step(3, t('Activa el plan gratuito', 'Turn on the free plan'), t('Inicia sesión y pulsa «Activate Free Plan». Al hacerlo aceptas las condiciones de Numista.', 'Sign in and press "Activate Free Plan". Doing so accepts Numista\'s terms.'),
          button: t('Abrir el plan gratuito', 'Open the free plan'), go: () => _open(context, '/api/pricing.php')),
        step(4, t('Copia la clave', 'Copy the key'), t('En «My API key», pulsa «Copy» junto a tu clave. No pulses «Regenerate»: crearía otra.', 'Under "My API key", press "Copy" beside your key. Do not press "Regenerate": it would make another.'),
          button: t('Ver mi clave', 'See my key'), go: () => _open(context, '/api/api_key.php')),
        step(5, t('Pégala aquí', 'Paste it here'), t('Vuelve a Euromania y pégala. La comprobamos al momento.', 'Come back to Euromania and paste it. It is checked straight away.'),
          button: store.numistaKey.isEmpty ? t('Pegar mi clave', 'Paste my key') : t('Cambiar la clave', 'Change the key'), icon: Icons.key, main: true, go: () => askNumistaKey(context, store)),
        title(t('Dudas', 'Questions')),
        question(t('¿Cuesta dinero?', 'Does it cost money?'), t('No. El plan gratuito da ${number(Numista.allowance)} peticiones al mes. Ver una moneda nueva gasta unas 3, y renovar su precio, 1. En Ajustes ves cuántas llevas.', 'No. The free plan gives ${number(Numista.allowance)} requests a month. A new coin takes about 3, and renewing its price, 1. Settings shows how many you have used.')),
        question(t('¿Dónde se guarda mi clave?', 'Where is my key kept?'), t('Cifrada en este móvil. Solo se envía a Numista, y no la ven ni tus amigos ni nosotros.', 'Encrypted on this phone. It is only sent to Numista: neither your friends nor we can see it.')),
        question(t('¿Puedo usar la de un amigo?', 'Can I use a friend\'s?'), t('No: es personal, y las condiciones de Numista piden no compartirla. Cada uno saca la suya.', 'No: it is personal, and Numista\'s terms ask not to share it. Everyone gets their own.')),
        question(t('¿Los precios son exactos?', 'Are the prices exact?'), t('Son estimaciones para orientarte, no ofertas de compra. Algunas monedas no tienen precio.', 'They are estimates to guide you, not offers to buy. Some coins have no price.')),
        question(t('¿Y si no quiero clave?', 'What if I do not want a key?'), t('Todo lo demás funciona igual. Solo dejarás de ver los precios de Numista.', 'Everything else works the same. You just will not see Numista\'s prices.')),
      ]))),
    );
  }
}

String dayText(DateTime d) => DateFormat.yMMMd(isEnglish ? 'en' : 'es').format(d);

/// Whether to spend a request on a price that is not due yet.
Future<bool> askAgain(BuildContext context, Store s, Price price) async => await showDialog<bool>(context: context, builder: (c) => AlertDialog(
  icon: const Icon(Icons.schedule), title: Text(t('Este precio es reciente', 'This price is recent')),
  content: Text(t('Se pidió el ${dayText(price.at)}, ${agoOf(price.age)}. Tienes puesto renovarlos cada ${daysOf(s.refreshDays)}.\n\n¿Seguro que quieres gastar otra petición? Llevas ${number(s.requests)} de ${number(Numista.allowance)} este mes.',
    'It was asked for on ${dayText(price.at)}, ${agoOf(price.age)}. You renew them every ${daysOf(s.refreshDays)}.\n\nAre you sure you want to use another request? You have used ${number(s.requests)} of ${number(Numista.allowance)} this month.')),
  actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('Cancelar', 'Cancel'))), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('Pedir otra vez', 'Ask again')))])) ?? false;
