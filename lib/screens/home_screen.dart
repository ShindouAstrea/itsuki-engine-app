import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/saved_search.dart';
import '../models/trace_result.dart';
import '../services/history_service.dart';
import '../services/trace_moe_api.dart';
import '../theme.dart';
import '../utils/date_label.dart';
import '../widgets/app_drawer.dart';
import '../widgets/dotted_border_box.dart';
import '../widgets/loading_indicator.dart';
import 'response_screen.dart';

/// Pantalla principal: elegir imagen -> subirla a trace.moe -> ver el
/// resultado. Equivale a HomeView.js + ImagePick.js.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _picker = ImagePicker();
  final _api = TraceMoeApi();
  final _history = HistoryService();

  File? _picked;
  bool _busy = false;

  Future<void> _pickImage() async {
    if (_busy) return;
    try {
      final picked = await _picker.pickImage(source: ImageSource.gallery);
      if (picked == null) return; // el usuario canceló
      setState(() => _picked = File(picked.path));
    } on Exception catch (error) {
      _showError('No se pudo abrir la galería: $error');
    }
  }

  Future<void> _search() async {
    final image = _picked;
    if (image == null || _busy) return;

    setState(() => _busy = true);
    try {
      // Si esta misma imagen ya se buscó, el resultado está en el historial y
      // no hace falta gastar otra consulta.
      final hash = await HistoryService.hashOf(image);
      final previous = await _history.findByHash(hash);

      if (previous != null) {
        if (!mounted) return;
        final choice = await _askAboutPrevious(previous);
        if (choice == null) return; // cerró el diálogo
        if (choice == _RepeatChoice.openSaved) {
          if (!mounted) return;
          await _openResult(
            results: previous.results,
            image: previous.imageFile,
            hash: previous.imageHash,
            saved: previous,
          );
          return;
        }
      }

      final results = await _api.searchByFile(image);
      if (!mounted) return;
      // La versión Expo dejaba un botón "Ver Resultados" que a veces había que
      // tocar dos veces porque el fetch aún no había resuelto. Aquí se navega
      // cuando el resultado ya está en mano, así que ese paso sobra.
      await _openResult(results: results, image: image, hash: hash);
    } on TraceMoeException catch (error) {
      _showError(error.message);
    } on Exception catch (error) {
      _showError('Algo falló durante la búsqueda: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openResult({
    required List<TraceResult> results,
    required File image,
    required String hash,
    SavedSearch? saved,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ResponseScreen(
          results: results,
          sourceImage: image,
          imageHash: hash,
          saved: saved,
        ),
      ),
    );
  }

  Future<_RepeatChoice?> _askAboutPrevious(SavedSearch previous) {
    return showDialog<_RepeatChoice>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ya buscaste esta imagen'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(formatSearchDate(previous.searchedAt)),
            const SizedBox(height: 12),
            Text(
              previous.best.filename,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text('${previous.best.similarityPercent}% de coincidencia'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(context, _RepeatChoice.searchAgain),
            child: const Text('Buscar de nuevo'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, _RepeatChoice.openSaved),
            child: const Text('Ver guardado'),
          ),
        ],
      ),
    );
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 6)),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasImage = _picked != null;

    return Scaffold(
      appBar: AppBar(title: const Text('Inicio')),
      drawer: const AppDrawer(currentRoute: '/'),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
            // En tablets y en el navegador el contenido no tiene por qué
            // estirarse a lo ancho de toda la ventana.
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    hasImage
                        ? 'Toca la imagen para cambiarla.'
                        : 'Elige un fotograma del anime que quieras identificar.',
                    style: theme.textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  _ImageSlot(image: _picked, onTap: _busy ? null : _pickImage),
                  const SizedBox(height: 28),
                  if (_busy)
                    const LoadingIndicator(message: 'Buscando en trace.moe…')
                  else
                    ElevatedButton.icon(
                      onPressed: hasImage ? _search : null,
                      icon: const Icon(Icons.search),
                      label: const Text('Realizar búsqueda'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _RepeatChoice { openSaved, searchAgain }

/// El cuadro que abre la galería (TouchableHighlight del original).
///
/// Antes era un `SizedBox` fijo de 350x350: con el padding de la pantalla pedía
/// 382px de ancho, así que en teléfonos de 360dp se desbordaba. Ahora es
/// cuadrado pero se adapta al ancho disponible.
class _ImageSlot extends StatelessWidget {
  const _ImageSlot({required this.image, required this.onTap});

  final File? image;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final picked = image;

    return AspectRatio(
      aspectRatio: 1,
      child: Material(
        color: picked == null
            ? scheme.surfaceContainerLow
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppShape.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: picked == null
              ? _EmptySlot(scheme: scheme, theme: theme)
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.file(picked, fit: BoxFit.cover),
                    // Franja inferior para que el texto se lea sobre
                    // cualquier imagen.
                    const _BottomScrim(),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.swap_horiz,
                                color: Colors.white, size: 18),
                            const SizedBox(width: 6),
                            Text(
                              'Cambiar imagen',
                              style: theme.textTheme.labelLarge
                                  ?.copyWith(color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Estado vacío del cuadro. El original mostraba `picture.png` con
/// `BoxFit.cover`, así que el ícono de línea salía estirado de borde a borde.
class _EmptySlot extends StatelessWidget {
  const _EmptySlot({required this.scheme, required this.theme});

  final ColorScheme scheme;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return DottedBorderBox(
      color: scheme.outline,
      radius: AppShape.card,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Ícono de Material y no `assets/images/picture.png`: ese PNG trae
          // píxeles casi transparentes en el fondo que, al tintarlo para que
          // siga al tema, se ven como un recuadro gris detrás del dibujo.
          Icon(
            Icons.add_photo_alternate_outlined,
            size: 84,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            'Toca para elegir una imagen',
            style: theme.textTheme.titleSmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          Text(
            'Desde tu galería',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _BottomScrim extends StatelessWidget {
  const _BottomScrim();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.center,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black54],
        ),
      ),
    );
  }
}
