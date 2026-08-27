import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/picked_image.dart';
import '../models/saved_search.dart';
import '../models/trace_result.dart';
import '../services/history_service.dart';
import '../services/image_prep_service.dart';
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
  final _prep = const ImagePrepService();

  PickedImage? _picked;
  bool _busy = false;

  Future<void> _pickImage() async {
    if (_busy) return;
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        // Reescalado nativo al elegir: una foto de teléfono son varios miles
        // de píxeles y trace.moe recomienda 640x360 ("higher resolution
        // doesn't yield better search results"). No se baja directo a 640
        // porque de aquí puede salir un recorte, y recortar un 640 deja muy
        // poco; el recortador sí termina en 640 (ver ImagePrepService).
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 90,
      );
      if (picked == null) return; // el usuario canceló
      final image = PickedImage(
        bytes: await picked.readAsBytes(),
        name: picked.name,
      );
      if (!mounted) return;
      // Sin abrir el recortador: si la imagen ya es un fotograma limpio, no
      // hay nada que recortar y buscar tiene que ser inmediato. El recorte
      // queda a un toque, en el botón sobre la imagen.
      setState(() => _picked = image);
    } on Exception catch (error) {
      _showError('No se pudo abrir la galería: $error');
    }
  }

  /// Abre el recortador sobre la imagen ya elegida.
  Future<void> _crop() async {
    final image = _picked;
    if (image == null || _busy) return;
    try {
      final cropped = await _prep.crop(context, image);
      if (cropped == null) return; // canceló: se deja la imagen como estaba
      setState(() => _picked = cropped);
    } on Exception catch (error) {
      _showError('No se pudo recortar la imagen: $error');
    }
  }

  Future<void> _search() async {
    final image = _picked;
    if (image == null || _busy) return;

    setState(() => _busy = true);
    try {
      // Si esta misma imagen ya se buscó, el resultado está en el historial y
      // no hace falta gastar otra consulta.
      final hash = HistoryService.hashOf(image.bytes);
      final previous = await _history.findByHash(hash);

      if (previous != null) {
        if (!mounted) return;
        // Mientras el diálogo está abierto no hay ninguna consulta en curso:
        // dejar el "Buscando en trace.moe…" detrás decía justo lo contrario de
        // lo que hace esta pantalla, que es evitar esa consulta.
        setState(() => _busy = false);
        final choice = await _askAboutPrevious(previous);
        if (choice == null) return; // cerró el diálogo
        if (choice == _RepeatChoice.openSaved) {
          final saved = PickedImage(
            bytes: await previous.imageFile.readAsBytes(),
            name: previous.imageFileName,
          );
          if (!mounted) return;
          await _openResult(
            results: previous.results,
            image: saved,
            hash: previous.imageHash,
            saved: previous,
          );
          return;
        }
        if (!mounted) return;
        setState(() => _busy = true);
      }

      final results = await _api.search(image);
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
    required PickedImage image,
    required String hash,
    SavedSearch? saved,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ResponseScreen(
          results: results,
          source: image,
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
            Text(formatSearchDate(context, previous.searchedAt)),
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
                  _ImageSlot(
                    image: _picked,
                    onTap: _busy ? null : _pickImage,
                    onCrop: _busy ? null : _crop,
                  ),
                  if (hasImage && !_busy) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Se envía tal cual. Recorta sólo si sobra algo que no es '
                      'la escena: barras, la interfaz del reproductor o el '
                      'borde de una foto a la pantalla.',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      textAlign: TextAlign.center,
                    ),
                  ],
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
  const _ImageSlot({
    required this.image,
    required this.onTap,
    required this.onCrop,
  });

  final PickedImage? image;
  final VoidCallback? onTap;
  final VoidCallback? onCrop;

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
                    // contain y no cover: el cuadro es cuadrado y el recorte
                    // normalmente no lo es. Con cover se recortaba de nuevo en
                    // pantalla y no se veía el encuadre que se va a enviar.
                    // Image.memory y no Image.file: en web Image.file
                    // lanza una aserción y tiraba la app entera al
                    // elegir una imagen.
                    Image.memory(picked.bytes, fit: BoxFit.contain),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        // Tocar la imagen ya la cambia (lo dice el
                        // texto de arriba), así que el único atajo
                        // que falta es recortar. Buscar sin recortar
                        // es el camino por defecto.
                        // El recortador es nativo: en web no está.
                        child: ImagePrepService.isAvailable
                            ? _SlotAction(
                                icon: Icons.crop,
                                label: 'Recortar',
                                onTap: onCrop,
                              )
                            : const SizedBox.shrink(),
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

/// Botón sobre la imagen elegida. Va en píldora oscura para que se lea
/// encima de cualquier fotograma.
class _SlotAction extends StatelessWidget {
  const _SlotAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.black.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 18),
              const SizedBox(width: 6),
              Text(
                label,
                style:
                    theme.textTheme.labelLarge?.copyWith(color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
