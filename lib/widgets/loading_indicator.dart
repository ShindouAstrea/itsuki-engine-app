import 'package:flutter/material.dart';

/// Equivalente de LoadingComponent.js.
///
/// El original era un `ActivityIndicator` con el texto "Espera un momento".
/// Ahora el color sale del tema (antes estaba fijo al morado, ilegible si
/// alguna vez cae sobre fondo oscuro) y quien lo usa puede decir qué se está
/// esperando.
class LoadingIndicator extends StatelessWidget {
  const LoadingIndicator({super.key, this.message = 'Espera un momento'});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 32,
          height: 32,
          child: CircularProgressIndicator(strokeWidth: 3),
        ),
        const SizedBox(height: 14),
        Text(
          message,
          style: theme.textTheme.bodyMedium
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
