import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'preferences_controller.dart';
import 'screens/about_screen.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/settings_screen.dart';
import 'theme.dart';
import 'theme_controller.dart';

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

  // Se leen antes de pintar nada para que la app no arranque en claro y salte a
  // oscuro un cuadro después. Es leer un archivo chico —el mismo para las dos
  // cosas— y el splash nativo todavía está en pantalla.
  final themeController = await ThemeController.load();
  final preferences = await PreferencesController.load();

  runApp(
    ItsukiEngineApp(
      themeController: themeController,
      preferences: preferences,
    ),
  );
}

class ItsukiEngineApp extends StatelessWidget {
  const ItsukiEngineApp({
    super.key,
    required this.themeController,
    required this.preferences,
  });

  final ThemeController themeController;
  final PreferencesController preferences;

  @override
  Widget build(BuildContext context) {
    // El scope va por fuera del MaterialApp para que lo alcancen las pantallas
    // de las rutas, que se construyen bajo su Navigator. El
    // ValueListenableBuilder es lo que hace que cambiar el modo repinte la app
    // entera: el `child` de un InheritedNotifier no se reconstruye solo.
    return PreferencesScope(
      controller: preferences,
      child: ThemeControllerScope(
        controller: themeController,
        child: ValueListenableBuilder<ThemeMode>(
          valueListenable: themeController,
          builder: (context, themeMode, _) => MaterialApp(
            title: 'Itsuki Engine',
            debugShowCheckedModeBanner: false,
            // El app.json forzaba "userInterfaceStyle": "light". Sigue siendo
            // lo predeterminado, pero ahora Configuración puede pasarlo a
            // oscuro o dejarlo siguiendo al sistema.
            theme: buildAppTheme(),
            darkTheme: buildAppTheme(brightness: Brightness.dark),
            themeMode: themeMode,
            initialRoute: '/',
            routes: {
              '/': (_) => const HomeScreen(),
              '/history': (_) => const HistoryScreen(),
              '/settings': (_) => const SettingsScreen(),
              '/about': (_) => const AboutScreen(),
            },
          ),
        ),
      ),
    );
  }
}
