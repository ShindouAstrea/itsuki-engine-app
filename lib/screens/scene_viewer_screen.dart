import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../models/trace_result.dart';
import '../services/scene_share.dart';

/// El clip de la escena a pantalla completa: con pausa, para adelantar o
/// volver, y para mandarlo a otra app.
///
/// Usa el mismo reproductor que la vista previa en vez de abrir otro: el clip
/// sigue desde donde iba, con el sonido como estaba, y no se vuelve a pedir a
/// trace.moe (que, en una búsqueda vieja sin copia guardada, ya no lo daría).
/// Por lo mismo, esta pantalla no lo libera al cerrarse; eso le toca a quien lo
/// creó.
///
/// La app vive en vertical, pero acá se puede girar el teléfono: un clip 16:9
/// en vertical ocupa un tercio de la pantalla.
class SceneViewerScreen extends StatefulWidget {
  const SceneViewerScreen({
    super.key,
    required this.controller,
    required this.result,
    this.localVideo,
  });

  final VideoPlayerController controller;
  final TraceResult result;

  /// La copia guardada del clip, si la hay. Es lo que se comparte; sin ella
  /// se baja de trace.moe en el momento.
  final File? localVideo;

  @override
  State<SceneViewerScreen> createState() => _SceneViewerScreenState();
}

class _SceneViewerScreenState extends State<SceneViewerScreen> {
  final _share = SceneShare();

  bool _controlsVisible = true;
  bool _sharing = false;

  VideoPlayerController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    // En web, fijar la orientación falla fuera de pantalla completa (ver
    // main.dart); ahí el navegador ya rota solo.
    if (!kIsWeb) {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
  }

  @override
  void dispose() {
    if (!kIsWeb) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    // La vista previa espera el clip andando en bucle: si se dejó en pausa
    // acá, al volver parecería trabado.
    try {
      if (!_controller.value.isPlaying) _controller.play();
    } catch (_) {
      // Ya liberado: no hay nada que reanudar.
    }
    super.dispose();
  }

  void _togglePlay() {
    final value = _controller.value;
    value.isPlaying ? _controller.pause() : _controller.play();
  }

  void _toggleSound() {
    _controller.setVolume(_controller.value.volume == 0 ? 1 : 0);
  }

  Future<void> _shareClip(BuildContext buttonContext) async {
    if (_sharing) return;
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;

    setState(() => _sharing = true);
    try {
      final shared = await _share.share(
        widget.result,
        local: widget.localVideo,
        origin: origin,
      );
      if (!shared) {
        _notify(
          'No se pudo preparar el clip. Sin copia guardada hace falta red, y '
          'el enlace de trace.moe pudo haber caducado.',
        );
      }
    } catch (error) {
      _notify('No se pudo compartir: $error');
    } finally {
      if (mounted) setState(() => _sharing = false);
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
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _controlsVisible = !_controlsVisible),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: AspectRatio(
                aspectRatio: _controller.value.aspectRatio,
                child: VideoPlayer(_controller),
              ),
            ),
            AnimatedOpacity(
              opacity: _controlsVisible ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: IgnorePointer(
                ignoring: !_controlsVisible,
                child: _Controls(
                  controller: _controller,
                  title: widget.result.title,
                  sharing: _sharing,
                  onTogglePlay: _togglePlay,
                  onToggleSound: _toggleSound,
                  // En web no hay carpeta temporal donde dejar el archivo.
                  onShare: kIsWeb ? null : _shareClip,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.controller,
    required this.title,
    required this.sharing,
    required this.onTogglePlay,
    required this.onToggleSound,
    required this.onShare,
  });

  final VideoPlayerController controller;
  final String title;
  final bool sharing;
  final VoidCallback onTogglePlay;
  final VoidCallback onToggleSound;
  final void Function(BuildContext buttonContext)? onShare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final share = onShare;

    return DecoratedBox(
      // Sombra arriba y abajo para que los controles blancos se lean sobre
      // cualquier escena, clara u oscura.
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0x99000000),
            Color(0x00000000),
            Color(0x00000000),
            Color(0x99000000),
          ],
          stops: [0, 0.25, 0.75, 1],
        ),
      ),
      child: SafeArea(
        child: ValueListenableBuilder<VideoPlayerValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final muted = value.volume == 0;
            return Column(
              children: [
                Row(
                  children: [
                    const BackButton(color: Colors.white),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                    if (share != null)
                      Builder(
                        builder: (buttonContext) => IconButton(
                          onPressed: sharing
                              ? null
                              : () => share(buttonContext),
                          tooltip: 'Compartir el clip',
                          color: Colors.white,
                          icon: sharing
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.share),
                        ),
                      ),
                  ],
                ),
                Expanded(
                  child: Center(
                    child: IconButton(
                      onPressed: onTogglePlay,
                      tooltip: value.isPlaying ? 'Pausar' : 'Reproducir',
                      iconSize: 56,
                      color: Colors.white,
                      icon: Icon(
                        value.isPlaying
                            ? Icons.pause_circle_filled
                            : Icons.play_circle_filled,
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 4, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: VideoProgressIndicator(
                          controller,
                          allowScrubbing: true,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          // Blanco y no el color de la app: el morado del
                          // tema, sobre negro, quedaba más oscuro que la parte
                          // sin reproducir y la barra se leía al revés.
                          colors: const VideoProgressColors(
                            playedColor: Colors.white,
                            bufferedColor: Colors.white38,
                            backgroundColor: Colors.white24,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: onToggleSound,
                        tooltip: muted ? 'Activar el sonido' : 'Silenciar',
                        color: Colors.white,
                        icon: Icon(muted ? Icons.volume_off : Icons.volume_up),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
