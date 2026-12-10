import 'package:flutter/material.dart';

import '../preferences_controller.dart';
import '../services/history_service.dart';
import '../services/trace_moe_api.dart';
import '../theme_controller.dart';
import '../widgets/app_drawer.dart';

/// Configuración. Reemplaza al SettingsView.js del original, que sólo mostraba
/// un Alert de "Función no disponible".
///
/// Hoy se configuran cuatro cosas: el modo de color, cómo se busca (guardado
/// automático y filtro de contenido para adultos), la cuenta de trace.moe y el
/// historial local.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _history = HistoryService();
  late Future<({int count, int bytes})> _usage;

  @override
  void initState() {
    super.initState();
    _usage = _loadUsage();
  }

  Future<({int count, int bytes})> _loadUsage() async {
    final entries = await _history.all();
    return (count: entries.length, bytes: await _history.sizeInBytes());
  }

  void _reload() => setState(() => _usage = _loadUsage());

  Future<void> _clear(int count) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Borrar todo el historial?'),
        content: Text(
          'Se borran las $count búsquedas guardadas, con sus imágenes y '
          'los clips de cada escena. '
          'No se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Borrar todo'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await _history.clear();
    if (!mounted) return;
    _reload();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Historial borrado')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Configuración')),
      drawer: const AppDrawer(currentRoute: '/settings'),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                const _SectionTitle('Apariencia'),
                const _ThemeModeCard(),
                const SizedBox(height: 8),
                const _SectionTitle('Búsqueda'),
                const _SearchCard(),
                const SizedBox(height: 8),
                const _SectionTitle('Cuenta de trace.moe'),
                const _AccountCard(),
                const SizedBox(height: 8),
                const _SectionTitle('Historial'),
                // Sólo esta parte espera al disco: la apariencia se puede
                // tocar de inmediato aunque el historial todavía se esté
                // midiendo.
                FutureBuilder<({int count, int bytes})>(
                  future: _usage,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    return _HistorySection(
                      usage: snapshot.data ?? (count: 0, bytes: 0),
                      onClear: _clear,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Claro, oscuro o lo que diga el sistema.
///
/// El valor vive en [ThemeController], que lo deja guardado en el dispositivo;
/// acá sólo se muestra y se cambia. Como todas las pantallas sacan sus colores
/// de `Theme.of(context)`, tocar esto repinta la app entera sin que ninguna
/// tenga que enterarse.
class _ThemeModeCard extends StatelessWidget {
  const _ThemeModeCard();

  static const _options =
      <({ThemeMode mode, String label, String hint, IconData icon})>[
        (
          mode: ThemeMode.light,
          label: 'Claro',
          hint: 'Siempre con fondo claro.',
          icon: Icons.light_mode_outlined,
        ),
        (
          mode: ThemeMode.dark,
          label: 'Oscuro',
          hint: 'Siempre con fondo oscuro.',
          icon: Icons.dark_mode_outlined,
        ),
        (
          mode: ThemeMode.system,
          label: 'Automático',
          hint: 'Sigue el modo que tenga el teléfono.',
          icon: Icons.brightness_auto_outlined,
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final controller = ThemeControllerScope.of(context);

    return Card(
      child: RadioGroup<ThemeMode>(
        groupValue: controller.value,
        onChanged: (mode) {
          if (mode != null) controller.select(mode);
        },
        child: Column(
          children: [
            for (final (index, option) in _options.indexed) ...[
              if (index > 0)
                const Divider(height: 1, indent: 16, endIndent: 16),
              RadioListTile<ThemeMode>(
                value: option.mode,
                secondary: Icon(option.icon),
                title: Text(option.label),
                subtitle: Text(option.hint),
                // El radio a la derecha deja el ícono a la izquierda, como en
                // las demás filas de esta pantalla.
                controlAffinity: ListTileControlAffinity.trailing,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Los dos ajustes que cambian qué pasa al buscar.
class _SearchCard extends StatelessWidget {
  const _SearchCard();

  @override
  Widget build(BuildContext context) {
    final preferences = PreferencesScope.of(context);
    final value = preferences.value;

    return Card(
      child: Column(
        children: [
          SwitchListTile(
            value: value.autoSave,
            onChanged: HistoryService.isAvailable
                ? (on) => preferences.update(autoSave: on)
                : null,
            secondary: const Icon(Icons.bookmark_added_outlined),
            title: const Text('Guardar cada búsqueda'),
            subtitle: Text(
              HistoryService.isAvailable
                  ? 'Si vuelves a buscar la misma imagen, el resultado sale '
                      'del historial y no gasta una consulta.'
                  : 'El historial no funciona en el navegador.',
            ),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          SwitchListTile(
            value: value.hideAdult,
            onChanged: (on) => preferences.update(hideAdult: on),
            secondary: const Icon(Icons.no_adult_content),
            title: const Text('Ocultar contenido para adultos'),
            subtitle: const Text(
              'Descarta las coincidencias que AniList marca como +18.',
            ),
          ),
        ],
      ),
    );
  }
}

/// La cuota y, para quien la tenga, la clave de API.
///
/// trace.moe da 100 búsquedas diarias por dirección IP a quien no paga. Antes
/// eso sólo se notaba al agotarlo, cuando la búsqueda fallaba con un error que
/// no se veía venir.
class _AccountCard extends StatefulWidget {
  const _AccountCard();

  @override
  State<_AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends State<_AccountCard> {
  final _api = TraceMoeApi();

  Future<TraceMoeQuota?>? _quota;
  bool _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    _refresh();
  }

  void _refresh() {
    _api.apiKey = PreferencesScope.of(context).value.apiKey;
    setState(() => _quota = _api.fetchQuota());
  }

  /// Pide la clave y la guarda. Se comprueba contra la API antes de dar por
  /// buena: una clave mal pegada, si no, recién se descubre al buscar.
  Future<void> _editKey() async {
    final preferences = PreferencesScope.of(context);
    final key = await showDialog<String>(
      context: context,
      builder: (context) => _ApiKeyDialog(initial: preferences.value.apiKey),
    );
    if (key == null) return; // canceló

    await preferences.update(apiKey: key);
    if (!mounted) return;
    _refresh();

    final quota = await _quota;
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            key.isEmpty
                ? 'Clave borrada: se busca como anónimo.'
                : quota == null
                    ? 'La clave quedó guardada, pero trace.moe no la aceptó o '
                        'no hay conexión.'
                    : 'Clave verificada: ${quota.limit} búsquedas al día.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final preferences = PreferencesScope.of(context).value;
    final conClave = preferences.apiKey.isNotEmpty;

    return Card(
      child: Column(
        children: [
          FutureBuilder<TraceMoeQuota?>(
            future: _quota,
            builder: (context, snapshot) => _QuotaTile(
              quota: snapshot.data,
              cargando: snapshot.connectionState != ConnectionState.done,
              onRefresh: _refresh,
            ),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          ListTile(
            leading: const Icon(Icons.key_outlined),
            title: const Text('Clave de API'),
            subtitle: Text(
              conClave
                  ? 'Guardada. Se envía en cada búsqueda.'
                  : 'Sin clave: se busca como anónimo, que es lo normal. Sólo '
                      'hace falta si patrocinas trace.moe y quieres tu cuota.',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _editKey,
          ),
        ],
      ),
    );
  }
}

class _QuotaTile extends StatelessWidget {
  const _QuotaTile({
    required this.quota,
    required this.cargando,
    required this.onRefresh,
  });

  final TraceMoeQuota? quota;
  final bool cargando;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final q = quota;

    return ListTile(
      leading: const Icon(Icons.bolt_outlined),
      title: Text(
        cargando
            ? 'Consultando la cuota…'
            : q == null
                ? 'No se pudo consultar la cuota'
                : '${q.remaining} de ${q.limit} búsquedas disponibles',
      ),
      subtitle: Text(
        q == null
            ? 'Hace falta conexión. El límite gratuito es de 100 búsquedas '
                'diarias por dirección IP.'
            : 'Se cuentan las últimas 24 horas, así que se van liberando '
                'solas. Las búsquedas que fallan no gastan cuota.',
      ),
      isThreeLine: q != null,
      titleTextStyle: theme.textTheme.bodyLarge,
      trailing: cargando
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Actualizar',
              onPressed: onRefresh,
            ),
    );
  }
}

class _ApiKeyDialog extends StatefulWidget {
  const _ApiKeyDialog({required this.initial});

  final String initial;

  @override
  State<_ApiKeyDialog> createState() => _ApiKeyDialogState();
}

class _ApiKeyDialogState extends State<_ApiKeyDialog> {
  late final _field = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Clave de API'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Sólo si patrocinas trace.moe. Déjala vacía para buscar como '
            'anónimo, con las 100 búsquedas diarias que da tu conexión.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _field,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              labelText: 'Clave',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _field.text.trim()),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

class _HistorySection extends StatelessWidget {
  const _HistorySection({required this.usage, required this.onClear});

  final ({int count, int bytes}) usage;
  final void Function(int count) onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final empty = usage.count == 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.bookmark_border),
                title: Text(
                  empty
                      ? 'Sin búsquedas guardadas'
                      : '${usage.count} '
                            '${usage.count == 1 ? "búsqueda guardada" : "búsquedas guardadas"}',
                ),
                subtitle: Text(
                  empty
                      ? 'Nada ocupando espacio todavía.'
                      : '${_formatSize(usage.bytes)} en el dispositivo',
                ),
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                leading: const Icon(Icons.phone_android),
                title: const Text('Guardado en este teléfono'),
                // Antes decía que al desinstalar se iba con la app, pero el
                // respaldo de Android lo restaura si el usuario lo tiene
                // activado (sin los clips: ver data_extraction_rules.xml).
                subtitle: const Text(
                  'La app no lo sube a ningún servidor ni lo sincroniza. Lo '
                  'único que lo saca del teléfono es el respaldo del sistema, '
                  'si lo tienes activado, igual que con tus otras apps.',
                ),
                titleTextStyle: theme.textTheme.bodyLarge,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: empty ? null : () => onClear(usage.count),
          style: OutlinedButton.styleFrom(
            foregroundColor: empty ? null : theme.colorScheme.error,
            side: BorderSide(
              color: empty
                  ? theme.colorScheme.outlineVariant
                  : theme.colorScheme.error.withValues(alpha: 0.5),
            ),
          ),
          icon: const Icon(Icons.delete_outline),
          label: const Text('Borrar todo el historial'),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          letterSpacing: 1,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

String _formatSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
