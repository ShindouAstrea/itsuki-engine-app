import 'package:flutter/material.dart';

import '../theme.dart';

/// Porcentaje de coincidencia como dato con color y barra.
///
/// El original mostraba el número suelto y, aparte, un Alert que explicaba que
/// sobre 90% la búsqueda probablemente era correcta. Aquí ese criterio está en
/// el color y en el texto de apoyo, así que el aviso deja de ser un cartel fijo
/// que hay que leer siempre.
class SimilarityMeter extends StatelessWidget {
  const SimilarityMeter({super.key, required this.similarity});

  final double similarity;

  String get _label => (similarity * 100).toStringAsFixed(2);

  String get _verdict {
    if (similarity >= 0.90) return 'Coincidencia muy probable';
    if (similarity >= 0.80) return 'Coincidencia dudosa';
    return 'Coincidencia poco confiable';
  }

  IconData get _icon {
    if (similarity >= 0.90) return Icons.check_circle_outline;
    if (similarity >= 0.80) return Icons.help_outline;
    return Icons.error_outline;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = similarityColor(similarity, theme.brightness);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(_icon, color: color, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _verdict,
                style: theme.textTheme.titleSmall?.copyWith(color: color),
              ),
            ),
            Text(
              '$_label%',
              style: theme.textTheme.titleMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: similarity.clamp(0, 1),
            minHeight: 6,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

/// Versión compacta para las listas.
class SimilarityChip extends StatelessWidget {
  const SimilarityChip({super.key, required this.similarity});

  final double similarity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = similarityColor(similarity, theme.brightness);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        '${(similarity * 100).toStringAsFixed(1)}%',
        style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
      ),
    );
  }
}
