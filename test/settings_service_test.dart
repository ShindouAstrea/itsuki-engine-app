import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:itsukiengine/preferences_controller.dart';
import 'package:itsukiengine/screens/settings_screen.dart';
import 'package:itsukiengine/services/settings_service.dart';
import 'package:itsukiengine/theme.dart';
import 'package:itsukiengine/theme_controller.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// Igual que en history_service_test: el servicio trabaja contra una carpeta
/// temporal de verdad en vez de contra un doble.
class _TempPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _TempPathProvider(this.root);

  final Directory root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root.path;

  @override
  Future<String?> getTemporaryPath() async => root.path;
}

/// Un `path_provider` que no responde, como en web: ahí el plugin no está
/// implementado y `getApplicationDocumentsDirectory()` lanza.
class _BrokenPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  @override
  Future<String?> getApplicationDocumentsPath() async =>
      throw UnimplementedError('sin almacenamiento');
}

void main() {
  late Directory root;
  late SettingsService settings;

  File ajustes() => File('${root.path}${Platform.pathSeparator}ajustes.json');

  setUp(() async {
    root = await Directory.systemTemp.createTemp('itsuki-ajustes-test');
    PathProviderPlatform.instance = _TempPathProvider(root);
    settings = const SettingsService();
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  group('SettingsService', () {
    test('sin nada guardado, el modo es claro', () async {
      expect(await settings.readThemeMode(), ThemeMode.light);
    });

    test('lo guardado se vuelve a leer', () async {
      for (final mode in ThemeMode.values) {
        await settings.writeThemeMode(mode);
        expect(await settings.readThemeMode(), mode);
      }
    });

    test('un archivo corrupto cae al default y no lanza', () async {
      await ajustes().writeAsString('esto no es json');
      expect(await settings.readThemeMode(), ThemeMode.light);
    });

    test('un valor desconocido cae al default', () async {
      await ajustes().writeAsString('{"themeMode":"sepia"}');
      expect(await settings.readThemeMode(), ThemeMode.light);
    });

    test(
      'sin almacenamiento (web) lee el default y escribir no lanza',
      () async {
        PathProviderPlatform.instance = _BrokenPathProvider();
        expect(await settings.readThemeMode(), ThemeMode.light);
        await settings.writeThemeMode(ThemeMode.dark); // no debe lanzar
      },
    );
  });

  group('preferencias de búsqueda', () {
    test('de fábrica se guarda todo y no se filtra nada', () async {
      final prefs = await settings.readPreferences();

      // El guardado automático viene puesto: es lo que hace que repetir una
      // imagen no gaste otra de las 100 búsquedas diarias.
      expect(prefs.autoSave, isTrue);
      expect(prefs.hideAdult, isFalse);
      expect(prefs.apiKey, '');
    });

    test('lo guardado se vuelve a leer', () async {
      await settings.writePreferences(
        const AppPreferences(
          autoSave: false,
          hideAdult: true,
          apiKey: 'mi-clave',
        ),
      );

      final prefs = await settings.readPreferences();
      expect(prefs.autoSave, isFalse);
      expect(prefs.hideAdult, isTrue);
      expect(prefs.apiKey, 'mi-clave');
    });

    test('guardar unas no borra las otras', () async {
      // Las preferencias y el modo de color comparten archivo: escribir uno
      // reemplazando el JSON entero se llevaba puesto al otro.
      await settings.writeThemeMode(ThemeMode.dark);
      await settings.writePreferences(const AppPreferences(hideAdult: true));

      expect(await settings.readThemeMode(), ThemeMode.dark);
      expect((await settings.readPreferences()).hideAdult, isTrue);

      await settings.writeThemeMode(ThemeMode.system);
      expect((await settings.readPreferences()).hideAdult, isTrue);
    });

    test('un archivo de una versión anterior no necesita migración', () async {
      // Así se ve ajustes.json antes de que existieran estas preferencias.
      await ajustes().writeAsString('{"themeMode":"dark"}');

      final prefs = await settings.readPreferences();
      expect(prefs.autoSave, isTrue);
      expect(prefs.hideAdult, isFalse);
      expect(await settings.readThemeMode(), ThemeMode.dark);
    });

    test('valores de tipo raro caen al default', () async {
      await ajustes().writeAsString('{"autoSave":"sí","apiKey":42}');

      final prefs = await settings.readPreferences();
      expect(prefs.autoSave, isTrue);
      expect(prefs.apiKey, '');
    });
  });

  group('PreferencesController', () {
    test('load arranca con lo que había guardado', () async {
      await settings.writePreferences(const AppPreferences(hideAdult: true));

      final controller = await PreferencesController.load(settings);
      expect(controller.value.hideAdult, isTrue);
    });

    test('update avisa a los oyentes y deja el valor en disco', () async {
      final controller = await PreferencesController.load(settings);
      var avisos = 0;
      controller.addListener(() => avisos++);

      await controller.update(autoSave: false);

      expect(controller.value.autoSave, isFalse);
      // Lo que no se tocó sigue como estaba.
      expect(controller.value.hideAdult, isFalse);
      expect(avisos, 1);
      expect((await settings.readPreferences()).autoSave, isFalse);
    });

    test('guardar lo mismo que ya estaba no avisa a nadie', () async {
      final controller = await PreferencesController.load(settings);
      var avisos = 0;
      controller.addListener(() => avisos++);

      await controller.update(autoSave: true);

      expect(avisos, 0);
    });

    test('la clave se guarda sin espacios de más', () async {
      // Una clave pegada desde otro lado se trae espacios y saltos de línea.
      final controller = await PreferencesController.load(settings);
      await controller.update(apiKey: '  clave  ');

      expect(controller.value.apiKey, 'clave');
    });
  });

  group('ThemeController', () {
    test('load arranca con lo que había guardado', () async {
      await settings.writeThemeMode(ThemeMode.dark);
      final controller = await ThemeController.load(settings);
      expect(controller.value, ThemeMode.dark);
    });

    test('select avisa a los oyentes y deja el valor en disco', () async {
      final controller = await ThemeController.load(settings);
      var avisos = 0;
      controller.addListener(() => avisos++);

      await controller.select(ThemeMode.system);

      expect(controller.value, ThemeMode.system);
      expect(avisos, 1);
      expect(await settings.readThemeMode(), ThemeMode.system);
    });

    test('elegir el modo que ya estaba no hace nada', () async {
      final controller = await ThemeController.load(settings);
      var avisos = 0;
      controller.addListener(() => avisos++);

      await controller.select(ThemeMode.light);

      expect(avisos, 0);
    });
  });

  // Los dos tamaños chicos de screens_render_test: si la fila de "Apariencia"
  // no entra, el RenderFlex overflowed se convierte en un fallo.
  for (final size in const [Size(320, 568), Size(360, 640)]) {
    testWidgets(
      'Configuración cambia el modo y repinta la app en '
      '${size.width.toInt()}x${size.height.toInt()}',
      (tester) => _pruebaDeModo(tester, size),
    );
  }
}

Future<void> _pruebaDeModo(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  // Guardar en memoria y no en disco: acá lo que se prueba es la pantalla, y
  // la ida y vuelta al archivo ya está cubierta más arriba.
  final memoria = _MemorySettings();
  final controller = ThemeController(ThemeMode.light, memoria);

  await tester.pumpWidget(
    ThemeControllerScope(
      controller: controller,
      child: ValueListenableBuilder<ThemeMode>(
        valueListenable: controller,
        builder: (context, mode, _) => MaterialApp(
          theme: buildAppTheme(),
          darkTheme: buildAppTheme(brightness: Brightness.dark),
          themeMode: mode,
          home: const SettingsScreen(),
        ),
      ),
    ),
  );
  // Sin pumpAndSettle: mientras se mide el historial hay un
  // CircularProgressIndicator girando y no habría nada que "asentar".
  await tester.pump();

  expect(find.text('Claro'), findsOneWidget);
  expect(find.text('Oscuro'), findsOneWidget);
  expect(find.text('Automático'), findsOneWidget);
  expect(
    Theme.of(tester.element(find.byType(SettingsScreen))).brightness,
    Brightness.light,
  );

  await tester.tap(find.text('Oscuro'));
  await tester.pump();
  // El MaterialApp cruza de un tema al otro con una animación; hay que
  // dejarla terminar antes de mirar el color resultante.
  await tester.pump(const Duration(milliseconds: 400));

  expect(controller.value, ThemeMode.dark);
  expect(memoria.saved, ThemeMode.dark);
  // Y la pantalla efectivamente quedó pintada en oscuro.
  expect(
    Theme.of(tester.element(find.byType(SettingsScreen))).brightness,
    Brightness.dark,
  );
}

/// [SettingsService] que se acuerda en memoria, para no tocar disco desde una
/// prueba de widgets.
class _MemorySettings extends SettingsService {
  ThemeMode saved = SettingsService.defaultThemeMode;

  @override
  Future<ThemeMode> readThemeMode() async => saved;

  @override
  Future<void> writeThemeMode(ThemeMode mode) async => saved = mode;
}
