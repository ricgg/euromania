import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'screens.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await initializeDateFormatting();
  final store = Store();
  await store.open();
  runApp(Euromania(store));
}

class Euromania extends StatelessWidget {
  const Euromania(this.store, {super.key});
  final Store store;

  ThemeData _theme(Brightness b) {
    final light = b == Brightness.light;
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF17346B), brightness: b).copyWith(
      primary: light ? const Color(0xFF17346B) : const Color(0xFFAFC6FF),
      secondaryContainer: light ? const Color(0xFFF8E6B8) : const Color(0xFF5B4210),
      onSecondaryContainer: light ? const Color(0xFF4A3204) : const Color(0xFFF8E6B8),
      surface: light ? const Color(0xFFF7F8FA) : const Color(0xFF10141C),
      surfaceContainer: light ? Colors.white : const Color(0xFF1A202B),
    );
    return ThemeData(colorScheme: scheme);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Euromania', debugShowCheckedModeBanner: false,
    theme: _theme(Brightness.light), darkTheme: _theme(Brightness.dark),
    localizationsDelegates: GlobalMaterialLocalizations.delegates, supportedLocales: const [Locale('en'), Locale('es')],
    // Clear system bars, with icons that can be read on either theme.
    builder: (context, child) {
      final dark = Theme.of(context).brightness == Brightness.dark, icons = dark ? Brightness.light : Brightness.dark;
      return AnnotatedRegion(value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent, statusBarIconBrightness: icons, statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Colors.transparent, systemNavigationBarIconBrightness: icons, systemNavigationBarContrastEnforced: false), child: child!);
    },
    home: Home(store),
  );
}
