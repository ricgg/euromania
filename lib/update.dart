import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'domain.dart';
import 'style.dart';

/// Whether this is the version for Google Play, which does not allow an app to update itself. See tools/play.sh.
const storeVersion = bool.fromEnvironment('STORE');

/// A version published on GitHub.
class Release {
  const Release(this.version, this.url, this.size, this.sha256);
  final String version, sha256;
  final Uri url;
  final int size;

  static const repo = 'ricgg/euromania', file = 'euromania.apk';

  /// Null when it has nothing this app would install: only the project's own file, with a hash to check it by.
  static Release? parse(String json) {
    try {
      final j = jsonDecode(json) as Map, tag = j['tag_name'] as String;
      if (j['draft'] == true || j['prerelease'] == true || !RegExp(r'^v\d+\.\d+\.\d+$').hasMatch(tag)) return null;
      final a = (j['assets'] as List).cast<Map>().firstWhere((a) => a['name'] == file), url = a['browser_download_url'] as String, digest = a['digest'] as String;
      if (url != 'https://github.com/$repo/releases/download/$tag/$file' || !RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(digest)) return null;
      return Release(tag.substring(1), Uri.parse(url), a['size'] as int, digest.substring(7));
    } on Object { return null; }
  }
}

/// Whether version [a] came after [b].
bool isNewer(String a, String b) {
  List<int> parts(String v) => [for (final p in v.split(RegExp(r'[+-]')).first.split('.')) int.tryParse(p) ?? 0];
  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) { final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0); if (d != 0) return d > 0; }
  return false;
}

enum UpdateState { idle, checking, latest, available, downloading, ready, failed }

/// Looks for a newer version, downloads it and hands it to Android, which asks before installing and only takes it with this app's own signature.
/// Does nothing on other systems, nor when a shop installed the app and keeps it up to date.
class Updates extends ChangeNotifier {
  Updates({http.Client Function()? client, Future<Directory> Function()? folder}) : _client = client ?? http.Client.new, _folder = folder ?? getTemporaryDirectory;
  final http.Client Function() _client;
  final Future<Directory> Function() _folder;
  static const channel = MethodChannel('euromania/update');

  UpdateState state = UpdateState.idle;
  Release? release;
  String version = '', problem = '';
  double progress = 0;
  bool enabled = false, hidden = false;
  File? _file;
  DateTime _checked = DateTime(2000);

  /// Something the collector has not put off.
  bool get offered => !hidden && release != null && state != UpdateState.checking && state != UpdateState.latest;

  void _set(UpdateState s, [String why = '']) { state = s; problem = why; notifyListeners(); }

  Future<void> start() async {
    try {
      final i = (await channel.invokeMapMethod<String, Object?>('info'))!;
      version = i['version']! as String; enabled = !storeVersion && i['store'] != true;
    } on MissingPluginException { return; } on PlatformException { return; }
    channel.setMethodCallHandler((c) async { if (c.method == 'failed') _set(UpdateState.failed, t('No se ha podido instalar: ${c.arguments}', 'It could not be installed: ${c.arguments}')); });
    notifyListeners();
    // What was downloaded for the version now running, or never installed.
    try { await File('${(await _folder()).path}/${Release.file}').delete(); } on FileSystemException { /* There was none. */ }
    if (enabled) await check(quiet: true);
  }

  /// On coming back to the app, but not every time.
  Future<void> resumed() async { if (enabled && DateTime.now().difference(_checked).inHours >= 6 && (state == UpdateState.idle || state == UpdateState.latest)) await check(quiet: true); }

  /// When [quiet], having no connection is not worth a word.
  Future<void> check({bool quiet = false}) async {
    if (state == UpdateState.checking || state == UpdateState.downloading) return;
    _set(UpdateState.checking); final client = _client();
    try {
      final r = await client.get(Uri.https('api.github.com', '/repos/${Release.repo}/releases/latest'), headers: {'Accept': 'application/vnd.github+json', 'User-Agent': 'Euromania'}).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200 && r.statusCode != 404) throw const HttpException('');
      _checked = DateTime.now();
      final found = r.statusCode == 200 ? Release.parse(utf8.decode(r.bodyBytes)) : null;
      release = found != null && isNewer(found.version, version) ? found : null;
      if (!quiet) hidden = false;
      _set(release == null ? UpdateState.latest : UpdateState.available);
    } on Object {
      release = null; _set(quiet ? UpdateState.idle : UpdateState.failed, quiet ? '' : t('No se ha podido comprobar. ¿Tienes conexión?', 'It could not be checked. Are you online?'));
    } finally { client.close(); }
  }

  Future<void> download() async {
    final r = release; if (r == null || state == UpdateState.downloading) return;
    progress = 0; _set(UpdateState.downloading); final client = _client();
    final file = File('${(await _folder()).path}/${Release.file}'); IOSink? out;
    try {
      final answer = await client.send(http.Request('GET', r.url)).timeout(const Duration(seconds: 30));
      if (answer.statusCode != 200) throw const HttpException('');
      out = file.openWrite(); var got = 0, shown = 0;
      await for (final part in answer.stream.timeout(const Duration(seconds: 30))) {
        out.add(part); got += part.length;
        if (got > r.size) throw const FormatException();
        if ((got - shown) * 100 > r.size) { shown = got; progress = got / r.size; notifyListeners(); }
      }
      await out.close(); out = null;
      // What was published and nothing else.
      if ('${await sha256.bind(file.openRead()).first}' != r.sha256) throw const FormatException();
      _file = file; _set(UpdateState.ready); await install();
    } on FormatException { _set(UpdateState.failed, t('El archivo no ha llegado bien. Prueba otra vez.', 'The file did not arrive well. Try again.'));
    } on Object { _set(UpdateState.failed, t('La descarga se ha cortado. Prueba otra vez.', 'The download was cut off. Try again.'));
    } finally { client.close(); try { await out?.close(); } on Object { /* It already failed. */ } }
  }

  /// The first time, Android asks for its permission to install apps from here; then this is pressed again.
  Future<void> install() async {
    try {
      if (await channel.invokeMethod<String>('install', _file!.path) == 'permission') _set(UpdateState.ready, t('Android te pide permiso para instalar desde Euromania. Actívalo, vuelve y pulsa «Instalar».', 'Android asks for permission to install from Euromania. Turn it on, come back and press "Install".'));
    } on PlatformException catch (e) { _set(UpdateState.failed, t('No se ha podido instalar: ${e.message}', 'It could not be installed: ${e.message}')); }
  }

  void later() { hidden = true; notifyListeners(); }
}

final updates = Updates();

String _size(int n) => '${(n / 1e6).round()} MB';

/// What there is to say and press about a new version.
class UpdatePanel extends StatelessWidget {
  const UpdatePanel(this.u, {super.key, this.onLater});
  final Updates u;
  final VoidCallback? onLater;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme, r = u.release!;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(t('Hay una versión nueva: ${r.version}', 'There is a new version: ${r.version}'), style: text.titleMedium),
      const SizedBox(height: 2),
      Text(u.problem.isNotEmpty ? u.problem : u.state == UpdateState.downloading ? t('Descargando… ${(u.progress * 100).round()} %', 'Downloading… ${(u.progress * 100).round()} %')
        : u.state == UpdateState.ready ? t('Descargada. Android te pedirá confirmarlo.', 'Downloaded. Android will ask you to confirm.')
        : t('Tienes la ${u.version}. Son ${_size(r.size)} y tu colección se conserva.', 'You have ${u.version}. It is ${_size(r.size)} and your collection is kept.'),
        style: text.bodySmall?.copyWith(color: u.state == UpdateState.failed ? Theme.of(context).colorScheme.error : null)),
      const SizedBox(height: 12),
      if (u.state == UpdateState.downloading) LinearProgressIndicator(value: u.progress, minHeight: 8, borderRadius: BorderRadius.circular(8))
      else Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(onPressed: u.state == UpdateState.ready ? u.install : u.download, icon: const Icon(Icons.system_update_rounded, size: 20),
          label: Text(u.state == UpdateState.ready ? t('Instalar', 'Install') : u.state == UpdateState.failed ? t('Reintentar', 'Try again') : t('Actualizar', 'Update'))),
        if (onLater != null) TextButton(onPressed: onLater, child: Text(t('Ahora no', 'Not now'))),
      ]),
    ]);
  }
}

/// Over the tabs while there is a new version and it has not been put off.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner(this.u, {super.key});
  final Updates u;
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: u, builder: (_, _) => !u.offered ? const SizedBox(width: double.infinity)
    : Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 4), child: Box(color: Theme.of(context).colorScheme.primaryContainer, child: SizedBox(width: double.infinity, child: UpdatePanel(u, onLater: u.later)))));
}

/// In the settings: the version, and a button to look for another.
class UpdateSettings extends StatelessWidget {
  const UpdateSettings(this.u, {super.key});
  final Updates u;
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: u, builder: (context, _) => !u.enabled ? const SizedBox() : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    SectionTitle(t('Versión', 'Version')),
    Box(child: u.release != null && u.state != UpdateState.checking ? UpdatePanel(u) : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Euromania ${u.version}', style: Theme.of(context).textTheme.titleMedium), const SizedBox(height: 2),
      Text(switch (u.state) { UpdateState.checking => t('Buscando…', 'Looking…'), UpdateState.latest => t('Tienes la última versión.', 'You have the latest version.'), UpdateState.failed => u.problem,
        _ => t('Se busca una versión nueva al abrir la app.', 'A new version is looked for when the app opens.') }, style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 12),
      OutlinedButton.icon(onPressed: u.state == UpdateState.checking ? null : u.check, icon: const Icon(Icons.refresh_rounded, size: 20), label: Text(t('Buscar actualizaciones', 'Look for updates'))),
    ])),
    const SizedBox(height: gapL),
  ]));
}
