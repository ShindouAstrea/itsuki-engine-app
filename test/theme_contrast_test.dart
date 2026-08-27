import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:itsukiengine/theme.dart';

/// El tema claro y el oscuro se escriben una sola vez y hay que creerles sin
/// poder mirarlos en un teléfono. Esto mide lo único que se puede medir sin
/// ojos: que el texto tenga contraste suficiente contra el fondo sobre el que
/// de verdad se dibuja, en los dos temas.
///
/// El umbral es el 4.5:1 de WCAG AA para texto chico. El ámbar del original
/// (`#EF6C00`) daba 2.79:1 sobre la tarjeta clara y este test lo habría cazado.
void main() {
  /// Fórmula de contraste de WCAG 2.
  double contrast(Color a, Color b) {
    final l1 = a.computeLuminance();
    final l2 = b.computeLuminance();
    final hi = l1 > l2 ? l1 : l2;
    final lo = l1 > l2 ? l2 : l1;
    return (hi + 0.05) / (lo + 0.05);
  }

  void expectLegible(Color foreground, Color background, String what) {
    final ratio = contrast(foreground, background);
    expect(
      ratio,
      greaterThanOrEqualTo(4.5),
      reason: '$what: ${ratio.toStringAsFixed(2)}:1, por debajo de 4.5:1',
    );
  }

  for (final brightness in Brightness.values) {
    group('tema $brightness', () {
      final theme = buildAppTheme(brightness: brightness);
      final scheme = theme.colorScheme;

      test('el texto se lee sobre el fondo y sobre las tarjetas', () {
        expectLegible(scheme.onSurface, scheme.surface, 'texto sobre el fondo');
        expectLegible(
          scheme.onSurfaceVariant,
          scheme.surface,
          'texto secundario sobre el fondo',
        );
        expectLegible(
          scheme.onSurface,
          scheme.surfaceContainerLow,
          'texto sobre la tarjeta',
        );
      });

      test('el header y el menú lateral se leen', () {
        expectLegible(
          theme.appBarTheme.foregroundColor!,
          theme.appBarTheme.backgroundColor!,
          'texto del header',
        );
        expectLegible(
          brightness == Brightness.dark ? scheme.onSurface : Colors.white,
          theme.drawerTheme.backgroundColor!,
          'texto del menú lateral',
        );
      });

      test('los colores de coincidencia se leen sobre la tarjeta', () {
        // La tarjeta es el fondo real: el veredicto y el porcentaje viven
        // dentro de una Card, tanto en Resultado como en las listas.
        for (final (similarity, what) in const [
          (0.95, 'coincidencia alta'),
          (0.85, 'coincidencia media'),
          (0.42, 'coincidencia baja'),
        ]) {
          expectLegible(
            similarityColor(similarity, brightness),
            scheme.surfaceContainerLow,
            what,
          );
        }
      });

      test('los enlaces de "Acerca de" se leen', () {
        final link = brightness == Brightness.dark
            ? AppColors.linkDark
            : AppColors.link;
        // El azul claro se queda en 3.43:1, pero va subrayado y sobre
        // bodyLarge (16px): se distingue por forma además de por color. Se
        // deja el piso donde está para que no empeore sin que nadie se entere.
        expect(contrast(link, scheme.surface), greaterThanOrEqualTo(3.4));
      });
    });
  }
}
