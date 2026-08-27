import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';
import '../widgets/app_drawer.dart';

/// Equivale a AboutView.js.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  static const _docsUrl = 'https://soruly.github.io/trace.moe-api/#/docs';
  static const _anilistUrl = 'https://anilist.co';
  static const _mailUrl =
      'mailto:jose.silva.a@mail.pucv.cl?subject=Duda sobre Itsuki engine App';

  // Los recognizers se crean una vez y se liberan en dispose: si se construyen
  // dentro de build() quedan colgando en cada rebuild.
  late final TapGestureRecognizer _docsTap;
  late final TapGestureRecognizer _anilistTap;
  late final TapGestureRecognizer _mailTap;

  // El original tenía la versión escrita a mano ("2.1.0") y ya se había
  // desincronizado del app.json. Ahora se lee del binario.
  String _version = '';

  @override
  void initState() {
    super.initState();
    _docsTap = TapGestureRecognizer()..onTap = () => _open(_docsUrl);
    _anilistTap = TapGestureRecognizer()..onTap = () => _open(_anilistUrl);
    _mailTap = TapGestureRecognizer()..onTap = () => _open(_mailUrl);
    _loadVersion();
  }

  @override
  void dispose() {
    _docsTap.dispose();
    _anilistTap.dispose();
    _mailTap.dispose();
    super.dispose();
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() => _version = '${info.version} (${info.buildNumber})');
  }

  Future<void> _open(String url) async {
    final uri = Uri.parse(url);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir el enlace')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // El original tenía todo en fontSize: 20 fijo, que ignora el tamaño de
    // letra del sistema. Ahora sale de la escala tipográfica del tema.
    final body = theme.textTheme.bodyLarge;
    final link = body?.copyWith(
      color: AppColors.linkColor(context),
      decoration: TextDecoration.underline,
      decorationColor: AppColors.linkColor(context),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Acerca de')),
      drawer: const AppDrawer(currentRoute: '/about'),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppShape.card),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Image.network(
                      'https://i.imgur.com/s907MQs.gif',
                      fit: BoxFit.cover,
                      // El GIF pesa casi 5 MB y viene de imgur: sin estos dos
                      // estados, mientras carga (o si imgur no responde) queda
                      // un hueco transparente que parece la pantalla rota.
                      loadingBuilder: (context, child, progress) =>
                          progress == null
                              ? child
                              : const _HeaderPlaceholder(loading: true),
                      errorBuilder: (_, _, _) => const _HeaderPlaceholder(),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text.rich(
                  TextSpan(
                    style: body,
                    children: [
                      const TextSpan(
                          text: 'Esta aplicación funciona gracias a '),
                      TextSpan(
                        text: 'trace.moe API',
                        style: link,
                        recognizer: _docsTap,
                      ),
                      const TextSpan(
                        text: ', la cual se encarga de hacer toda la '
                            'interpretación de las imágenes subidas desde esta '
                            'aplicación.',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // Los títulos, las portadas y los enlaces del resultado salen
                // de AniList, que trace.moe adjunta a cada coincidencia.
                Text.rich(
                  TextSpan(
                    style: body,
                    children: [
                      const TextSpan(
                        text: 'Los títulos, las portadas y los datos de cada '
                            'serie vienen de ',
                      ),
                      TextSpan(
                        text: 'AniList',
                        style: link,
                        recognizer: _anilistTap,
                      ),
                      const TextSpan(text: '.'),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text.rich(
                  TextSpan(
                    style: body,
                    children: [
                      const TextSpan(
                        text: 'Estaré constantemente mejorando la aplicación, '
                            'si tienes algún problema no dudes en enviarme un ',
                      ),
                      TextSpan(
                          text: 'correo', style: link, recognizer: _mailTap),
                      const TextSpan(text: '.'),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: const Text('Versión de la app'),
                    subtitle: Text(_version.isEmpty ? '—' : _version),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lo que se ve en el encabezado mientras el GIF baja, o si no llega.
class _HeaderPlaceholder extends StatelessWidget {
  const _HeaderPlaceholder({this.loading = false});

  final bool loading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Center(
        child: loading
            ? const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 3),
              )
            : Icon(
                Icons.image_outlined,
                size: 36,
                color: scheme.onSurfaceVariant,
              ),
      ),
    );
  }
}
