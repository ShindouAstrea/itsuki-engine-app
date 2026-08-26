import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../models/saved_search.dart';
import '../models/trace_result.dart';
import '../services/history_service.dart';
import '../theme.dart';
import '../widgets/similarity_badge.dart';
import 'more_results_screen.dart';

/// Resultado principal de la búsqueda. Equivale a ResponseView.js.
///
/// Desde acá se guarda la búsqueda en el historial: es el momento en que ya se
/// vio si el match sirvió o no.
class ResponseScreen extends StatefulWidget {
  const ResponseScreen({
    super.key,
    required this.results,
    required this.sourceImage,
    required this.imageHash,
    this.saved,
  });

  final List<TraceResult> results;

  /// La imagen que se buscó. Se copia al historial al guardar.
  final File sourceImage;

  /// SHA-256 de [sourceImage], ya calculado por quien abrió esta pantalla.
  final String imageHash;

  /// La entrada del historial, si esta búsqueda ya está guardada.
  final SavedSearch? saved;

  @override
  State<ResponseScreen> createState() => _ResponseScreenState();
}

class _ResponseScreenState extends State<ResponseScreen> {
  final _history = HistoryService();

  SavedSearch? _saved;

  /// De dónde se copia la imagen al guardar. Cambia al quitar del historial:
  /// ahí se borra la copia que vivía en la carpeta del historial, así que se
  /// pasa a apuntar a una en temporales para que volver a guardar funcione.
  late File _source;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _saved = widget.saved;
    _source = widget.sourceImage;
  }

  bool get _isSaved => _saved != null;

  Future<void> _toggleSaved() async {
    if (_saving) return;
    setState(() => _saving = true);

    try {
      final current = _saved;
      if (current != null) {
        if (_source.path == current.imagePath) {
          final temp = await getTemporaryDirectory();
          _source = await _source.copy(
            '${temp.path}${Platform.pathSeparator}${current.imageFileName}',
          );
        }
        await _history.delete(current.id);
        if (!mounted) return;
        setState(() => _saved = null);
        _notify('Quitado del historial');
      } else {
        final entry = await _history.save(
          image: _source,
          hash: widget.imageHash,
          results: widget.results,
        );
        if (!mounted) return;
        setState(() => _saved = entry);
        _notify('Guardado en el historial');
      }
    } on FileSystemException catch (error) {
      _notify('No se pudo guardar: ${error.message}');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _notify(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final results = widget.results;
    final best = results.first;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Resultado'),
        actions: [
          IconButton(
            onPressed: _saving ? null : _toggleSaved,
            tooltip: _isSaved ? 'Quitar del historial' : 'Guardar en historial',
            icon: Icon(_isSaved ? Icons.bookmark : Icons.bookmark_border),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Las dos imágenes juntas: la que buscaste y el fotograma que
                  // encontró. Comparar a ojo es la forma más rápida de saber si
                  // el resultado sirve.
                  // _source, no widget.sourceImage: al quitar del historial la
                  // copia de esa carpeta se borra y _source pasa a la de
                  // temporales.
                  _Comparison(source: _source, matchUrl: best.imageUrl),
                  const SizedBox(height: 20),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SimilarityMeter(similarity: best.similarity),
                          const Divider(height: 28),
                          _CopyableName(name: best.filename),
                          if (best.episode != null || best.timestamp != null)
                            const SizedBox(height: 12),
                          if (best.episode != null)
                            _InfoRow(
                              icon: Icons.tv_outlined,
                              label: 'Episodio',
                              value: best.episode!,
                            ),
                          if (best.timestamp != null)
                            _InfoRow(
                              icon: Icons.schedule_outlined,
                              label: 'Minuto aproximado',
                              value: best.timestamp!,
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (results.length > 1) ...[
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => MoreResultsScreen(
                            results: results.skip(1).toList(),
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.format_list_bulleted),
                      label: Text(
                        'Ver otras ${results.length - 1} coincidencias',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// La imagen buscada y el fotograma encontrado, uno al lado del otro.
class _Comparison extends StatelessWidget {
  const _Comparison({required this.source, required this.matchUrl});

  final File source;
  final String matchUrl;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Framed(
          label: 'Encontrado',
          child: Image.network(
            matchUrl,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : const _ImagePlaceholder(spinner: true),
            errorBuilder: (context, error, stack) => const _ImagePlaceholder(),
          ),
        ),
        const SizedBox(height: 10),
        _Framed(
          label: 'Tu imagen',
          child: Image.file(
            source,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const _ImagePlaceholder(),
          ),
        ),
      ],
    );
  }
}

class _Framed extends StatelessWidget {
  const _Framed({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppShape.image),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
            Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    child: Text(
                      label,
                      style: theme.textTheme.labelSmall
                          ?.copyWith(color: Colors.white),
                    ),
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

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder({this.spinner = false});

  final bool spinner;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: spinner
            ? const CircularProgressIndicator()
            : Icon(
                Icons.broken_image_outlined,
                size: 40,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 10),
          // Expanded, no Spacer: con textos largos o el tamaño de letra del
          // sistema en grande, la fila se desbordaba.
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              style: theme.textTheme.bodyLarge
                  ?.copyWith(fontWeight: FontWeight.w600),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Tocar el nombre lo copia al portapapeles, igual que en ResponseView.js
/// (que lo hacía sin ninguna señal visible de que había copiado).
class _CopyableName extends StatelessWidget {
  const _CopyableName({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () async {
        await Clipboard.setData(ClipboardData(text: name));
        if (!context.mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Nombre copiado al portapapeles')),
          );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nombre del archivo',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 2),
                  Text(name, style: theme.textTheme.titleMedium),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.copy_outlined,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
