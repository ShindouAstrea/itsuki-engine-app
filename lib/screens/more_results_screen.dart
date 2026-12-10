import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/saved_search.dart';
import '../models/trace_result.dart';
import '../widgets/adult_badge.dart';
import '../widgets/similarity_badge.dart';

/// Lista con el resto de coincidencias. Equivale a MoreResponseView.js
/// (la VirtualizedList pasa a ser un ListView.separated).
class MoreResultsScreen extends StatelessWidget {
  const MoreResultsScreen({super.key, required this.results, this.saved});

  final List<TraceResult> results;

  /// La búsqueda guardada de la que salen estas coincidencias. Sus miniaturas
  /// bajadas son las que se muestran cuando las URLs de trace.moe ya
  /// caducaron.
  final SavedSearch? saved;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Más Resultados')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView.separated(
              padding: const EdgeInsets.all(20),
              itemCount: results.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) => _ResultCard(
                result: results[index],
                localImage: saved?.localImageOf(results[index]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Una tarjeta por coincidencia.
///
/// El original era un `ListTile` con una miniatura de 80x45 y el porcentaje en
/// texto plano. La miniatura ahora es lo bastante grande para reconocer la
/// escena, que es de lo que se trata la pantalla.
class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result, this.localImage});

  final TraceResult result;
  final File? localImage;

  Widget _networkThumbnail() => Image.network(
        result.imageUrl,
        fit: BoxFit.cover,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : const _Placeholder(),
        errorBuilder: (_, _, _) => const _Placeholder(),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          await Clipboard.setData(ClipboardData(text: result.title));
          if (!context.mounted) return;
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(content: Text('Copiado al portapapeles')),
            );
        },
        child: Row(
          children: [
            // Tamaño fijo, no `CrossAxisAlignment.stretch`: estirar aquí le
            // pasa altura infinita al hijo y la pantalla no llega a dibujarse.
            SizedBox(
              width: 128,
              height: 72, // 16:9
              // La copia guardada primero; si falta o no se puede leer, la
              // URL, que sirve mientras no haya caducado.
              child: localImage != null
                  ? Image.file(
                      localImage!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _networkThumbnail(),
                    )
                  : _networkThumbnail(),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      result.title,
                      style: theme.textTheme.bodyMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    // Wrap y no Row: el episodio a veces viene como texto largo
                    // y la columna es angosta en teléfonos chicos, así que los
                    // datos pasan a la línea siguiente en vez de desbordarse.
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SimilarityChip(similarity: result.similarity),
                        if (result.isAdult) const AdultBadge(compact: true),
                        if (result.episode != null)
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 96),
                            child: Text(
                              'Ep. ${result.episode}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        if (result.timestamp != null)
                          Text(
                            result.timestamp!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Icon(
                Icons.copy_outlined,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Icon(
        Icons.image_outlined,
        size: 24,
        color: scheme.onSurfaceVariant,
      ),
    );
  }
}
