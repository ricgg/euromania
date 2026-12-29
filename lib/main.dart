import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'domain.dart';
import 'screens.dart';
import 'store.dart';
import 'style.dart';
import 'update.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await initializeDateFormatting();
  final store = Store();
  await store.open();
  runApp(Euromania(store));
  AppLifecycleListener(onResume: updates.resumed);
  await updates.start();
}

class Euromania extends StatelessWidget {
  const Euromania(this.store, {super.key});
  final Store store;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: language, builder: (_, picked, _) => MaterialApp(
    title: 'Euromania', debugShowCheckedModeBanner: false,
    theme: appTheme(Brightness.light), darkTheme: appTheme(Brightness.dark),
    // For what the system writes, such as the menu to copy and paste.
    locale: picked == null ? null : Locale(picked),
    localizationsDelegates: GlobalMaterialLocalizations.delegates, supportedLocales: const [Locale('en'), Locale('es')],
    // Clear system bars, with icons that can be read on either theme.
    builder: (context, child) {
      final dark = Theme.of(context).brightness == Brightness.dark, icons = dark ? Brightness.light : Brightness.dark;
      return AnnotatedRegion(value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent, statusBarIconBrightness: icons, statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Colors.transparent, systemNavigationBarIconBrightness: icons, systemNavigationBarContrastEnforced: false), child: child!);
    },
    home: Home(store),
  ));
}
