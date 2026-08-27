import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../models/trace_result.dart';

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
class ScenePreview extends StatefulWidget {
  const ScenePreview({super.key, required this.result});

  final TraceResult result;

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
    final uri = widget.result.previewVideoUri;
    if (uri == null) return;

    final controller = VideoPlayerController.networkUrl(uri);
    try {
      await controller.initialize();
      // Los clips del historial guardado son los que más fallan: las URLs de
      // trace.moe llevan un token y caducan, así que una búsqueda vieja ya no
      // tiene video que reproducir. También cae acá el caso de las plataformas
      // sin video_player, que en esta app son Windows y Linux (y las pruebas,
      // que corren ahí mismo). En todos, la miniatura sigue estando.
      if (!mounted) {
        await _dispose(controller);
        return;
      }
      // Un clip sin dimensiones no se puede dibujar; queda la miniatura.
      if (!controller.value.isInitialized || controller.value.size.isEmpty) {
        await _dispose(controller);
        return;
      }
      await controller.setLooping(true);
      await controller.setVolume(0);
      await controller.play();
      setState(() => _controller = controller);
    } catch (_) {
      await _dispose(controller);
      if (mounted) setState(() => _controller = null);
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

  Future<void> _toggleSound() async {
    final controller = _controller;
    if (controller == null) return;
    final muted = !_muted;
    await controller.setVolume(muted ? 0 : 1);
    if (mounted) setState(() => _muted = muted);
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
        _Thumbnail(url: widget.result.imageUrl),
        if (controller != null) ...[
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: controller.value.size.width,
              height: controller.value.size.height,
              child: VideoPlayer(controller),
            ),
          ),
          Align(
            alignment: Alignment.bottomRight,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: _SoundButton(muted: _muted, onTap: _toggleSound),
            ),
          ),
        ],
      ],
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) return const _Placeholder();
    return Image.network(
      url,
      fit: BoxFit.cover,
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
class _SoundButton extends StatelessWidget {
  const _SoundButton({required this.muted, required this.onTap});

  final bool muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.55),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        onPressed: onTap,
        tooltip: muted ? 'Activar el sonido' : 'Silenciar',
        iconSize: 20,
        color: Colors.white,
        icon: Icon(muted ? Icons.volume_off : Icons.volume_up),
      ),
    );
  }
}
