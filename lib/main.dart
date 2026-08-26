import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/about_screen.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/settings_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // "orientation": "portrait" del app.json.
  //
  // En web no: los navegadores de escritorio rechazan screen.orientation.lock()
  // fuera de pantalla completa, la promesa falla y, como esto va antes de
  // runApp, la app no arrancaba — pantalla en blanco y nada en pantalla.
  if (!kIsWeb) {
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  }

  runApp(const ItsukiEngineApp());
}

class ItsukiEngineApp extends StatelessWidget {
  const ItsukiEngineApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Itsuki Engine',
      debugShowCheckedModeBanner: false,
      // El app.json forzaba "userInterfaceStyle": "light". Ahora sigue al
      // sistema: el splash nativo ya tenía variantes de día y noche.
      theme: buildAppTheme(),
      darkTheme: buildAppTheme(brightness: Brightness.dark),
      initialRoute: '/',
      routes: {
        '/': (_) => const HomeScreen(),
        '/history': (_) => const HistoryScreen(),
        '/settings': (_) => const SettingsScreen(),
        '/about': (_) => const AboutScreen(),
      },
    );
  }
}
