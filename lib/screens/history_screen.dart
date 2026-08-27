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
  late Future<List<SavedSearch>> _entries;

  @override
  void initState() {
    super.initState();
    _entries = _history.all();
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
          'Se borra "${entry.best.filename}" y la imagen que guardaste con ella.',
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

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: ListView.separated(
                  padding: const EdgeInsets.all(20),
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding:
                            const EdgeInsets.fromLTRB(12, 8, 4, 8),
                        leading: _Thumbnail(entry: entry),
                        title: Text(
                          entry.best.filename,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            children: [
                              SimilarityChip(
                                  similarity: entry.best.similarity),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  formatSearchDate(context, entry.searchedAt),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          tooltip: 'Borrar',
                          onPressed: () => _delete(entry),
                        ),
                        onTap: () => _open(entry),
                      ),
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.entry});

  final SavedSearch entry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 56,
        height: 56,
        child: Image.file(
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
        ),
      ),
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
      message: 'Cuando encuentres un resultado que quieras conservar, toca el '
          'marcador de la barra superior. Queda guardado aquí, en el teléfono, '
          'y si vuelves a buscar esa misma imagen se te ofrece el resultado '
          'guardado en vez de consultar de nuevo.',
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
