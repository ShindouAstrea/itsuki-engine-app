import 'package:flutter/material.dart';

/// Marca de contenido para adultos, según AniList.
///
/// Sale cuando el filtro de Configuración está apagado: si estuviera encendido
/// el resultado ni siquiera habría llegado a la pantalla. Es un aviso, no una
/// censura — la app lo muestra igual, pero dice lo que es antes de que alguien
/// gire el teléfono hacia otra persona.
class AdultBadge extends StatelessWidget {
  const AdultBadge({super.key, this.compact = false});

  /// En las listas va más chico y sin texto de apoyo.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.error;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.no_adult_content, size: compact ? 13 : 15, color: color),
          const SizedBox(width: 5),
          // Flexible: con el tamaño de letra del sistema en grande, la píldora
          // no tiene de dónde sacar el ancho que pediría el texto entero.
          Flexible(
            child: Text(
              compact ? '+18' : 'Contenido +18',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
