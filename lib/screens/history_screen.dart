import 'package:flutter/material.dart';

import '../models/picked_image.dart';
import '../models/saved_search.dart';
import '../services/history_service.dart';
import '../utils/date_label.dart';
import '../widgets/app_drawer.dart';
import '../widgets/empty_state.dart';
import '../widgets/similarity_badge.dart';
import 'response_screen.dart';

/// Historial de búsquedas guardadas. Reemplaza al HistoryView.js del original,
/// que sólo mostraba un Alert de "Función no disponible".
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _history = HistoryService();
  final _queryField = TextEditingController();

  late Future<List<SavedSearch>> _entries;

  /// Lo escrito en el buscador. El filtrado se hace en memoria sobre la lista
  /// ya leída: el historial entra entero en un `index.json`, así que volver a
  /// tocar el disco con cada letra no tendría sentido.
  String _query = '';

  @override
  void initState() {
    super.initState();
    _entries = _history.all();
  }

  @override
  void dispose() {
    _queryField.dispose();
    super.dispose();
  }

  void _reload() => setState(() => _entries = _history.all());

  Future<void> _open(SavedSearch entry) async {
    // La pantalla de resultado trabaja con bytes, no con rutas, así que la
    // imagen guardada se lee acá antes de abrirla.
    final source = PickedImage(
      bytes: await entry.imageFile.readAsBytes(),
      name: entry.imageFileName,
    );
    if (!mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ResponseScreen(
          results: entry.results,
          source: source,
          imageHash: entry.imageHash,
          saved: entry,
        ),
      ),
    );
    // Pudo haberse quitado del historial desde la pantalla de resultado.
    if (mounted) _reload();
  }

  Future<void> _delete(SavedSearch entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Borrar esta búsqueda?'),
        content: Text(
          'Se borra "${entry.title}" junto con tu imagen y el clip de la '
          'escena que se guardaron con ella.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await _history.delete(entry.id);
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Historial de Búsqueda')),
      drawer: const AppDrawer(currentRoute: '/history'),
      body: SafeArea(
        child: FutureBuilder<List<SavedSearch>>(
          future: _entries,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }

            final entries = snapshot.data ?? const <SavedSearch>[];
            if (entries.isEmpty) return const _EmptyHistory();

            final visibles =
                entries.where((entry) => entry.matches(_query)).toList();

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  children: [
                    // El buscador aparece recién cuando hay lo bastante para
                    // que buscar signifique algo: con tres entradas, mirarlas
                    // es más rápido que escribir.
                    if (entries.length >= 5)
                      _SearchField(
                        controller: _queryField,
                        onChanged: (value) => setState(() => _query = value),
                      ),
                    Expanded(
                      child: visibles.isEmpty
                          ? _NoMatches(query: _query)
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                              itemCount: visibles.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) => _HistoryTile(
                                entry: visibles[index],
                                onOpen: () => _open(visibles[index]),
                                onDelete: () => _delete(visibles[index]),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Busca por título del anime, por sus títulos alternativos y por el nombre del
/// archivo, en la coincidencia principal y en las otras de la misma búsqueda, y
/// por la nota que se le haya puesto.
class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          isDense: true,
          hintText: 'Buscar por título o nota',
          prefixIcon: const Icon(Icons.search, size: 20),
          border: const OutlineInputBorder(),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  tooltip: 'Limpiar',
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                ),
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({
    required this.entry,
    required this.onOpen,
    required this.onDelete,
  });

  final SavedSearch entry;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        leading: _Thumbnail(entry: entry),
        title: Text(
          entry.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // La nota va antes que los datos: es lo que el usuario escribió
              // para reconocer la entrada, así que es lo primero que busca.
              if (entry.note.isNotEmpty) ...[
                Text(
                  entry.note,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontStyle: FontStyle.italic),
                ),
                const SizedBox(height: 6),
              ],
              Row(
                children: [
                  SimilarityChip(similarity: entry.best.similarity),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      formatSearchDate(context, entry.searchedAt),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline),
          tooltip: 'Borrar',
          onPressed: onDelete,
        ),
        onTap: onOpen,
      ),
    );
  }
}

/// La escena encontrada, con una marca si su clip quedó guardado.
///
/// Es la miniatura bajada de trace.moe; si no la hay (búsquedas anteriores a
/// que se guardaran, o restauradas de un respaldo), la imagen que se buscó,
/// como antes.
class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.entry});

  final SavedSearch entry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget searched() => Image.file(
          entry.imageFile,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => ColoredBox(
            color: scheme.surfaceContainerHighest,
            child: Icon(
              Icons.broken_image_outlined,
              size: 20,
              color: scheme.onSurfaceVariant,
            ),
          ),
        );

    final scene = entry.localImageOf(entry.best);

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 56,
        height: 56,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (scene != null)
              Image.file(
                scene,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => searched(),
              )
            else
              searched(),
            if (entry.hasClip)
              Align(
                alignment: Alignment.bottomRight,
                child: Container(
                  margin: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    shape: BoxShape.circle,
                  ),
                  child: Semantics(
                    label: 'Con clip guardado',
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Hay historial, pero nada que responda a lo que se escribió.
class _NoMatches extends StatelessWidget {
  const _NoMatches({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.search_off,
      title: 'Sin coincidencias',
      message: 'Ninguna búsqueda guardada responde a "$query". Se busca por '
          'título del anime, por nombre de archivo y por tus notas.',
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    if (!HistoryService.isAvailable) {
      return const EmptyState(
        icon: Icons.public_off,
        title: 'El historial no funciona en el navegador',
        message: 'Guardar búsquedas necesita una carpeta de datos en el '
            'dispositivo, y en web no la hay. Buscar sí funciona; el historial '
            'está sólo en Android y iOS.',
      );
    }

    return EmptyState(
      icon: Icons.bookmark_border,
      title: 'No hay búsquedas guardadas',
      message: 'Cada búsqueda queda guardada aquí, en el teléfono, y si vuelves '
          'a buscar esa misma imagen se te ofrece el resultado guardado en vez '
          'de gastar otra consulta. Puedes quitar una desde el marcador de la '
          'pantalla de resultado, o apagar el guardado en Configuración.',
      action: ElevatedButton.icon(
        onPressed: () => Navigator.pushNamedAndRemoveUntil(
          context,
          '/',
          (r) => false,
        ),
        icon: const Icon(Icons.search),
        label: const Text('Ir a buscar'),
      ),
    );
  }
}
