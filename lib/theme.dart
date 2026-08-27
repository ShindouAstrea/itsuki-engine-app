import 'package:flutter/material.dart';

/// Paleta heredada del proyecto Expo (App.js y los StyleSheet de cada vista).
abstract final class AppColors {
  /// Morado del header y del drawer.
  static const Color primary = Color(0xFF280C3D);

  /// Rojo/rosa de los botones de acción.
  static const Color accent = Color(0xFFE94057);

  /// Azul de los hipervínculos en "Acerca de". El original usaba este tono
  /// fijo; sobre fondo oscuro se aclara (ver [linkColor]).
  static const Color link = Color(0xFF4886E5);
  static const Color linkDark = Color(0xFF8AB4F8);

  /// Verde y ámbar de la barra de confianza del resultado. Los tonos oscuros
  /// no tienen contraste suficiente sobre fondo negro, así que se aclaran.
  static const Color high = Color(0xFF2E7D32);
  static const Color highDark = Color(0xFF6ABF6E);
  static const Color medium = Color(0xFFEF6C00);
  static const Color mediumDark = Color(0xFFFFB74D);

  static Color linkColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? linkDark : link;
}

/// Radios y separaciones, en un solo lugar para que las pantallas no inventen
/// cada una los suyos.
abstract final class AppShape {
  static const double card = 16;
  static const double image = 12;
  static const double button = 12;
  static const double gap = 16;
}

/// Color con que se pinta un porcentaje de coincidencia.
///
/// El original decía "si el porcentaje es mayor a 90, es muy probable que tu
/// búsqueda haya sido exitosa" en un Alert. Aquí ese mismo criterio es color.
Color similarityColor(double similarity, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  if (similarity >= 0.90) return dark ? AppColors.highDark : AppColors.high;
  if (similarity >= 0.80) return dark ? AppColors.mediumDark : AppColors.medium;
  return AppColors.accent;
}

ThemeData buildAppTheme({Brightness brightness = Brightness.light}) {
  final dark = brightness == Brightness.dark;

  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    brightness: brightness,
  ).copyWith(
    primary: dark ? const Color(0xFFD0BCFF) : AppColors.primary,
    secondary: AppColors.accent,
  );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme);

  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,

    // El header siempre morado con texto blanco, como en el original. En
    // oscuro se apoya en la superficie elevada para no quedar como un bloque
    // flotando sobre negro.
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? scheme.surfaceContainerHigh : AppColors.primary,
      foregroundColor: dark ? scheme.onSurface : Colors.white,
      centerTitle: true, // headerTitleAlign: 'center'
      elevation: 0,
      scrolledUnderElevation: 2,
    ),

    drawerTheme: DrawerThemeData(
      backgroundColor: dark ? scheme.surfaceContainer : AppColors.primary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(24)),
      ),
    ),

    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppShape.card),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),

    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.accent,
        foregroundColor: Colors.white,
        disabledBackgroundColor: scheme.onSurface.withValues(alpha: 0.12),
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppShape.button),
        ),
      ),
    ),

    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.onSurface,
        minimumSize: const Size(0, 52),
        side: BorderSide(color: scheme.outline),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppShape.button),
        ),
      ),
    ),

    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppShape.image),
      ),
    ),

    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppShape.card),
      ),
    ),

    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppShape.button),
      ),
    ),

    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
  );
}
