import 'package:flutter/material.dart';

import '../theme.dart';

/// Menú lateral. Reemplaza a `createDrawerNavigator` de React Navigation:
/// en Flutter el drawer es un widget del Scaffold, no un navegador aparte.
///
/// Las pantallas Response y MoreResults no aparecen aquí — en la versión Expo
/// estaban en el drawer pero ocultas con `drawerItemStyle: {width: 0}`.
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key, required this.currentRoute});

  final String currentRoute;

  static const _items = <({String route, String label, IconData icon})>[
    (route: '/', label: 'Inicio', icon: Icons.home_outlined),
    (
      route: '/history',
      label: 'Historial de Búsqueda',
      icon: Icons.history_outlined
    ),
    (route: '/settings', label: 'Configuración', icon: Icons.settings_outlined),
    (route: '/about', label: 'Acerca de', icon: Icons.info_outline),
  ];

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _DrawerHeader(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (final item in _items)
                    _DrawerItem(
                      item: item,
                      selected: item.route == currentRoute,
                      onTap: () => _go(context, item.route),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _go(BuildContext context, String route) {
    Navigator.pop(context); // cierra el drawer
    if (route == currentRoute) return;
    // `backBehavior: 'history'` del original: se reemplaza la raíz en vez de
    // apilar pantallas, para no acumular un stack infinito de secciones.
    Navigator.pushNamedAndRemoveUntil(context, route, (r) => false);
  }
}

/// El original abría con un hueco vacío arriba. Poner la marca cuesta poco y
/// hace que el menú se vea terminado.
class _DrawerHeader extends StatelessWidget {
  const _DrawerHeader();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onDrawer = theme.brightness == Brightness.dark
        ? theme.colorScheme.onSurface
        : Colors.white;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppShape.image),
            child: Image.asset(
              'assets/images/icon.png',
              width: 48,
              height: 48,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Itsuki Engine',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: onDrawer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Busca anime por imagen',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: onDrawer.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  const _DrawerItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final ({String route, String label, IconData icon}) item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.brightness == Brightness.dark
        ? theme.colorScheme.onSurface
        : Colors.white;

    // drawerActiveTintColor / drawerInactiveTintColor del original.
    final color = selected ? AppColors.accent : base;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: ListTile(
        leading: Icon(item.icon, color: color),
        title: Text(
          item.label,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: color,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        selected: selected,
        selectedTileColor: AppColors.accent.withValues(alpha: 0.14),
        onTap: onTap,
      ),
    );
  }
}
