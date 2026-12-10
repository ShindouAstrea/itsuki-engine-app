import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/anilist_info.dart';
import '../models/picked_image.dart';
import '../models/saved_search.dart';
import '../models/trace_result.dart';
import '../services/history_service.dart';
import '../theme.dart';
import '../widgets/adult_badge.dart';
import '../widgets/scene_preview.dart';
import '../widgets/similarity_badge.dart';
import 'more_results_screen.dart';

/// Resultado principal de la búsqueda. Equivale a ResponseView.js.
///
/// Desde acá se guarda la búsqueda en el historial: es el momento en que ya se
/// vio si el match sirvió o no. Con el autoguardado activado la entrada ya
/// viene creada y el marcador sirve para quitarla.
class ResponseScreen extends StatefulWidget {
  const ResponseScreen({
    super.key,
    required this.results,
    required this.source,
    required this.imageHash,
    this.saved,
  });

  final List<TraceResult> results;

  /// La imagen que se buscó. Se escribe al historial al guardar.
  final PickedImage source;

  /// SHA-256 de [source], ya calculado por quien abrió esta pantalla.
  final String imageHash;

  /// La entrada del historial, si esta búsqueda ya está guardada.
  final SavedSearch? saved;

  @override
  State<ResponseScreen> createState() => _ResponseScreenState();
}

class _ResponseScreenState extends State<ResponseScreen> {
  final _history = HistoryService();

  SavedSearch? _saved;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _saved = widget.saved;
    unawaited(_keepMedia());
  }

  bool get _isSaved => _saved != null;

  /// Baja al historial la miniatura y el clip de la búsqueda guardada.
  ///
  /// Se hace desde acá porque esta pantalla es el punto por el que pasa toda
  /// búsqueda guardada: la del autoguardado, la que se marca a mano y la que
  /// se abre desde el historial. En la última sólo hay algo que hacer si la
  /// entrada es anterior a que se guardaran los clips, si la vez anterior no
  /// se llegó a bajar, o si las copias se perdieron al restaurar un respaldo;
  /// si las URLs ya caducaron, falla callado y la pantalla queda como estaba.
  Future<void> _keepMedia() async {
    final entry = _saved;
    if (entry == null) return;

    final updated = await _history.saveMedia(entry);
    // Pudo haberse quitado del historial mientras se bajaba.
    if (!mounted || updated == null || _saved?.id != updated.id) return;
    setState(() => _saved = updated);
  }

  Future<void> _toggleSaved() async {
    if (_saving) return;
    setState(() => _saving = true);

    try {
      final current = _saved;
      if (current != null) {
        // Antes había que copiar la imagen a temporales antes de borrarla, o
        // volver a guardar fallaba. Ya no: los bytes están en memoria.
        await _history.delete(current.id);
        if (!mounted) return;
        setState(() => _saved = null);
        _notify('Quitado del historial');
      } else {
        await _save();
      }
    } on FileSystemException catch (error) {
      _notify('No se pudo guardar: ${error.message}');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<SavedSearch?> _save() async {
    final entry = await _history.save(
      image: widget.source,
      hash: widget.imageHash,
      results: widget.results,
    );
    if (!mounted) return null;
    setState(() => _saved = entry);
    _notify('Guardado en el historial');
    unawaited(_keepMedia());
    return entry;
  }

  /// Anotar por qué se guardó. En una búsqueda que todavía no está guardada,
  /// anotar la guarda: una nota sin entrada en el historial no tendría dónde
  /// quedar.
  Future<void> _editNote() async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _NoteDialog(initial: _saved?.note ?? ''),
    );
    if (note == null || !mounted || _saving) return; // canceló
    // Una nota vacía sobre algo sin guardar no es motivo para guardarlo.
    if (_saved == null && note.trim().isEmpty) return;

    setState(() => _saving = true);
    try {
      final entry = _saved ?? await _save();
      if (entry == null) return;

      final updated = await _history.setNote(entry.id, note);
      if (!mounted) return;
      if (updated == null) {
        _notify('La búsqueda ya no está en el historial');
        return;
      }
      setState(() => _saved = updated);
    } on FileSystemException catch (error) {
      _notify('No se pudo guardar la nota: ${error.message}');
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
          // En web no hay historial, así que el marcador no se ofrece en vez
          // de fallar al tocarlo.
          if (HistoryService.isAvailable)
            IconButton(
              onPressed: _saving ? null : _toggleSaved,
              tooltip:
                  _isSaved ? 'Quitar del historial' : 'Guardar en historial',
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
                  // Las dos imágenes juntas: la que buscaste y la escena que
                  // encontró. Comparar a ojo es la forma más rápida de saber si
                  // el resultado sirve.
                  _Comparison(
                    source: widget.source,
                    match: best,
                    saved: _saved,
                  ),
                  // Justo debajo de la escena: al volver a una búsqueda días
                  // después, el clip dice qué era y esto, para qué se guardó.
                  if (HistoryService.isAvailable) ...[
                    const SizedBox(height: 12),
                    _NoteCard(
                      note: _saved?.note ?? '',
                      onEdit: _saving ? null : _editNote,
                    ),
                  ],
                  const SizedBox(height: 20),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (best.anilist != null) ...[
                            _AnimeHeader(anime: best.anilist!),
                            const Divider(height: 28),
                          ],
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
                  if (best.anilist != null) ...[
                    const SizedBox(height: 20),
                    _ExternalLinks(anime: best.anilist!),
                  ],
                  if (results.length > 1) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => MoreResultsScreen(
                            results: results.skip(1).toList(),
                            saved: _saved,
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

/// El anime, con su portada y su título de verdad.
///
/// Antes lo único que encabezaba el resultado era el nombre del archivo del
/// release, y había que deducir la serie leyéndolo. Estos datos los adjunta
/// trace.moe desde AniList (ver `anilistInfo` en TraceMoeApi).
class _AnimeHeader extends StatelessWidget {
  const _AnimeHeader({required this.anime});

  final AnilistInfo anime;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = anime.displayTitle ?? 'Anime sin título';
    final secondary = anime.secondaryTitle;
    final subtitle = anime.subtitle;

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () async {
        await Clipboard.setData(ClipboardData(text: title));
        if (!context.mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Título copiado al portapapeles')),
          );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (anime.coverImageUrl != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  anime.coverImageUrl!,
                  width: 56,
                  height: 80,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleLarge),
                  if (secondary != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      secondary,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (subtitle != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (anime.isAdult) ...[
                    const SizedBox(height: 8),
                    const AdultBadge(),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// AniList y MyAnimeList: dónde seguir leyendo sobre la serie, de dónde salió
/// el episodio y dónde marcarla como vista.
class _ExternalLinks extends StatelessWidget {
  const _ExternalLinks({required this.anime});

  final AnilistInfo anime;

  Future<void> _open(BuildContext context, Uri url) async {
    final abierto = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (abierto || !context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('No se pudo abrir $url')),
      );
  }

  @override
  Widget build(BuildContext context) {
    final mal = anime.malUrl;
    return Row(
      children: [
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: () => _open(context, anime.anilistUrl),
            icon: const Icon(Icons.open_in_new, size: 18),
            label: const Text('AniList'),
          ),
        ),
        if (mal != null) ...[
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.tonalIcon(
              onPressed: () => _open(context, mal),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('MyAnimeList'),
            ),
          ),
        ],
      ],
    );
  }
}

/// La nota de la búsqueda, o la invitación a escribirla.
class _NoteCard extends StatelessWidget {
  const _NoteCard({required this.note, required this.onEdit});

  final String note;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final empty = note.isEmpty;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onEdit,
        leading: Icon(
          empty ? Icons.edit_note : Icons.sticky_note_2_outlined,
          color: theme.colorScheme.primary,
        ),
        title: Text(empty ? 'Agregar una nota' : note),
        subtitle: empty
            ? const Text('¿Por qué guardas esta búsqueda?')
            : null,
        trailing: empty
            ? null
            : Icon(
                Icons.edit_outlined,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
      ),
    );
  }
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.initial});

  final String initial;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _field = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('¿Por qué la guardas?'),
      content: TextField(
        controller: _field,
        autofocus: true,
        minLines: 2,
        maxLines: 5,
        maxLength: 280,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          hintText: 'La canción del ending, para recomendársela a alguien…',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        if (widget.initial.isNotEmpty)
          TextButton(
            onPressed: () => Navigator.pop(context, ''),
            child: const Text('Borrar nota'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _field.text),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

/// La imagen buscada y la escena encontrada, una sobre otra.
class _Comparison extends StatelessWidget {
  const _Comparison({required this.source, required this.match, this.saved});

  final PickedImage source;
  final TraceResult match;

  /// De donde salen las copias guardadas de la escena, si las hay.
  final SavedSearch? saved;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Framed(
          label: 'Escena encontrada',
          child: ScenePreview(
            result: match,
            localVideo: saved?.localVideoOf(match),
            localImage: saved?.localImageOf(match),
          ),
        ),
        const SizedBox(height: 10),
        _Framed(
          label: 'Tu imagen',
          // Image.memory: Image.file no existe en web.
          child: Image.memory(
            source.bytes,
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
  const _ImagePlaceholder();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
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
///
/// Sigue estando aunque ahora haya título: el nombre del release dice el grupo
/// que subtituló y la calidad, que es justo lo que hace falta para ir a buscar
/// ese episodio en concreto.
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
