import 'package:flutter/material.dart';

import '../services/history_service.dart';
import '../widgets/app_drawer.dart';

/// Configuración. Reemplaza al SettingsView.js del original, que sólo mostraba
/// un Alert de "Función no disponible".
///
/// Hoy lo único configurable es el historial local, así que eso es lo que hay.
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
        child: FutureBuilder<({int count, int bytes})>(
          future: _usage,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }

            final usage = snapshot.data ?? (count: 0, bytes: 0);
            final empty = usage.count == 0;
            final theme = Theme.of(context);

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                  children: [
                    const _SectionTitle('Historial'),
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
                                  : '${_formatSize(usage.bytes)} en el '
                                      'dispositivo',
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
                      onPressed: empty ? null : () => _clear(usage.count),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: empty ? null : theme.colorScheme.error,
                        side: BorderSide(
                          color: empty
                              ? theme.colorScheme.outlineVariant
                              : theme.colorScheme.error
                                  .withValues(alpha: 0.5),
                        ),
                      ),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Borrar todo el historial'),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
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
