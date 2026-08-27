import 'package:flutter/material.dart';

import '../services/history_service.dart';
import '../theme_controller.dart';
import '../widgets/app_drawer.dart';

/// Configuración. Reemplaza al SettingsView.js del original, que sólo mostraba
/// un Alert de "Función no disponible".
///
/// Hoy se configuran dos cosas: el modo de color y el historial local.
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
          'Se borran las $count búsquedas guardadas y sus imágenes. '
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
                title: const Text('Sólo en este teléfono'),
                subtitle: const Text(
                  'El historial no se sube a ningún servidor ni se '
                  'sincroniza. Si desinstalas la app, se va con ella.',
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
