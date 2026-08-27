import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:path_provider/path_provider.dart';

/// Preferencias de la app guardadas en el dispositivo.
///
/// Vive en `<datos de la app>/ajustes.json`, al lado de la carpeta `historial/`
/// y no dentro: "Borrar todo el historial" arrasa con esa carpeta entera, y el
/// modo de color no tiene por qué irse con las búsquedas.
///
/// Es un solo valor y se lee una vez al arrancar, así que un JSON suelto basta;
/// no hace falta traer `shared_preferences` sólo para esto.
class SettingsService {
  const SettingsService();

  static const _fileName = 'ajustes.json';
  static const _themeModeKey = 'themeMode';

  /// El original forzaba `"userInterfaceStyle": "light"`, así que la app se
  /// sigue viendo igual mientras el usuario no diga otra cosa.
  static const defaultThemeMode = ThemeMode.light;

  Future<File> _file() async {
    final docs = await getApplicationDocumentsDirectory();
    return File('${docs.path}${Platform.pathSeparator}$_fileName');
  }

  /// El modo guardado, o [defaultThemeMode] si no hay nada que leer.
  ///
  /// Cualquier fallo cae al default a propósito: la primera vez el archivo no
  /// existe, en web `path_provider` ni siquiera está implementado y un archivo
  /// corrupto no es dato que el usuario pueda recuperar de otro lado. En
  /// ninguno de los tres casos vale la pena romper el arranque.
  Future<ThemeMode> readThemeMode() async {
    try {
      final file = await _file();
      if (!await file.exists()) return defaultThemeMode;

      final json = jsonDecode(await file.readAsString());
      if (json is! Map<String, dynamic>) return defaultThemeMode;

      return _parseThemeMode(json[_themeModeKey]);
    } catch (_) {
      return defaultThemeMode;
    }
  }

  /// Guarda el modo elegido. Si escribir falla, el cambio igual queda aplicado
  /// en esta sesión: se pierde recién al cerrar la app.
  Future<void> writeThemeMode(ThemeMode mode) async {
    try {
      final file = await _file();
      await file.writeAsString(jsonEncode({_themeModeKey: mode.name}));
    } catch (_) {
      // Ver el comentario de readThemeMode.
    }
  }

  /// `ThemeMode.values.byName` lanza si el texto no calza; acá un valor raro
  /// (archivo editado a mano, formato viejo) tiene que caer al default.
  static ThemeMode _parseThemeMode(Object? raw) {
    for (final mode in ThemeMode.values) {
      if (mode.name == raw) return mode;
    }
    return defaultThemeMode;
  }
}
