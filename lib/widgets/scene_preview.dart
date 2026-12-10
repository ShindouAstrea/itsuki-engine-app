import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../models/trace_result.dart';
import '../screens/scene_viewer_screen.dart';

/// La escena encontrada, en movimiento.
///
/// trace.moe devuelve, además de la miniatura, un clip de unos segundos del
/// momento exacto del match (el campo `video` de cada coincidencia). Ver ese
/// clip es lo que termina de confirmar el resultado: un cuadro suelto puede
/// parecerse a muchas escenas, pero el movimiento y el audio no.
///
/// El clip arranca solo, en bucle y sin sonido, como un GIF; el altavoz lo
/// enciende. Si algo falla —la plataforma no reproduce video, la URL caducó,
/// no hay red— se muestra la miniatura, que es exactamente lo que había antes
/// de esta pantalla tener video.
///
/// En una búsqueda del historial el clip y la miniatura salen de las copias
/// que se bajaron al guardarla ([localVideo] y [localImage]), que no caducan
/// ni necesitan red. Si una copia no está, se usa la URL como antes.
class ScenePreview extends StatefulWidget {
  const ScenePreview({
    super.key,
    required this.result,
    this.localVideo,
    this.localImage,
  });

  final TraceResult result;
  final File? localVideo;
  final File? localImage;

  @override
  State<ScenePreview> createState() => _ScenePreviewState();
}

class _ScenePreviewState extends State<ScenePreview> {
  VideoPlayerController? _controller;
  bool _muted = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Sólo un resultado distinto recarga el clip. Que aparezca la copia local
  /// mientras se ve (la descarga termina con la pantalla abierta) no lo
  /// reinicia: lo que ya se está reproduciendo es el mismo clip.
  @override
  void didUpdateWidget(ScenePreview old) {
    super.didUpdateWidget(old);
    if (old.result.videoUrl != widget.result.videoUrl) {
      _dispose(_controller);
      _controller = null;
      _load();
    }
  }

  Future<void> _load() async {
    // Primero la copia guardada; si no está o no se puede abrir, la URL.
    final local = widget.localVideo;
    if (local != null && await _play(VideoPlayerController.file(local))) {
      return;
    }
    if (!mounted) return;

    final uri = widget.result.previewVideoUri;
    if (uri == null) return;
    await _play(VideoPlayerController.networkUrl(uri));
  }

  /// Si el clip quedó andando.
  Future<bool> _play(VideoPlayerController controller) async {
    try {
      await controller.initialize();
      // Sin copia guardada, los clips del historial son los que más fallan:
      // las URLs de trace.moe caducan, así que una búsqueda vieja ya no tiene
      // video que reproducir. También cae acá el caso de las plataformas sin
      // video_player, que en esta app son Windows y Linux (y las pruebas, que
      // corren ahí mismo). En todos, la miniatura sigue estando.
      if (!mounted) {
        await _dispose(controller);
        return false;
      }
      // Un clip sin dimensiones no se puede dibujar; queda la miniatura.
      if (!controller.value.isInitialized || controller.value.size.isEmpty) {
        await _dispose(controller);
        return false;
      }
      await controller.setLooping(true);
      await controller.setVolume(_muted ? 0 : 1);
      await controller.play();
      if (!mounted) {
        await _dispose(controller);
        return false;
      }
      setState(() => _controller = controller);
      return true;
    } catch (_) {
      await _dispose(controller);
      if (mounted) setState(() => _controller = null);
      return false;
    }
  }

  /// Soltar el reproductor no puede tumbar nada: en las plataformas donde ni
  /// siquiera existe el plugin, `dispose` lanza igual que `initialize`.
  Future<void> _dispose(VideoPlayerController? controller) async {
    try {
      await controller?.dispose();
    } catch (_) {
      // No hay nada que hacer ni nada que contarle al usuario.
    }
  }

  /// El sonido se lee del reproductor y no de un estado propio: el visor a
  /// pantalla completa usa el mismo, y lo que se cambie allá tiene que verse
  /// acá al volver. [_muted] sólo recuerda la preferencia para cuando se
  /// carga otro clip.
  Future<void> _toggleSound() async {
    final controller = _controller;
    if (controller == null) return;
    final muted = controller.value.volume != 0;
    _muted = muted;
    await controller.setVolume(muted ? 0 : 1);
  }

  Future<void> _openViewer() async {
    final controller = _controller;
    if (controller == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => SceneViewerScreen(
          controller: controller,
          result: widget.result,
          localVideo: widget.localVideo,
        ),
      ),
    );
    if (mounted) _muted = controller.value.volume == 0;
  }

  @override
  void dispose() {
    _dispose(_controller);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;

    return Stack(
      fit: StackFit.expand,
      children: [
        // La miniatura queda debajo siempre: mientras el clip carga es lo que
        // se ve, y si nunca carga, se queda.
        _Thumbnail(url: widget.result.imageUrl, local: widget.localImage),
        if (controller != null) ...[
          GestureDetector(
            onTap: _openViewer,
            child: FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: controller.value.size.width,
                height: controller.value.size.height,
                child: VideoPlayer(controller),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomRight,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ValueListenableBuilder<VideoPlayerValue>(
                    valueListenable: controller,
                    builder: (context, value, _) => _OverlayButton(
                      onTap: _toggleSound,
                      tooltip: value.volume == 0
                          ? 'Activar el sonido'
                          : 'Silenciar',
                      icon: value.volume == 0
                          ? Icons.volume_off
                          : Icons.volume_up,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _OverlayButton(
                    onTap: _openViewer,
                    tooltip: 'Ver en pantalla completa',
                    icon: Icons.fullscreen,
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.url, this.local});

  final String url;
  final File? local;

  @override
  Widget build(BuildContext context) {
    final local = this.local;
    if (local != null) {
      return Image.file(
        local,
        fit: BoxFit.cover,
        // Si la copia aparece con la pantalla abierta, se cambia sin pasar
        // por un cuadro vacío.
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _network(),
      );
    }
    return _network();
  }

  Widget _network() {
    if (url.isEmpty) return const _Placeholder();
    return Image.network(
      url,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : const _Placeholder(spinner: true),
      errorBuilder: (_, _, _) => const _Placeholder(),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({this.spinner = false});

  final bool spinner;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Center(
        child: spinner
            ? const CircularProgressIndicator()
            : Icon(
                Icons.broken_image_outlined,
                size: 40,
                color: scheme.onSurfaceVariant,
              ),
      ),
    );
  }
}

/// Píldora oscura, como el resto de los controles que van encima de un
/// fotograma: cualquier escena puede ser clara u oscura debajo.
class _OverlayButton extends StatelessWidget {
  const _OverlayButton({
    required this.onTap,
    required this.tooltip,
    required this.icon,
  });

  final VoidCallback onTap;
  final String tooltip;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.55),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        onPressed: onTap,
        tooltip: tooltip,
        iconSize: 20,
        color: Colors.white,
        icon: Icon(icon),
      ),
    );
  }
}
