import 'package:contabilidad/services/auth_service.dart';
import 'package:contabilidad/services/theme_service.dart';
import 'package:contabilidad/theme.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final authService = AuthService();
    final user = authService.currentUser;

    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary),
            child: Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Icon(Icons.account_balance, size: 48, color: Theme.of(context).colorScheme.onPrimary),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Sistema de\nContabilidad',
                      style: context.textStyles.titleLarge?.bold.withColor(
                        Theme.of(context).colorScheme.onPrimary,
                      ),
                    ),
                    if (user != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        user.displayName ?? user.email ?? 'Usuario',
                        style: context.textStyles.bodySmall?.withColor(
                          Theme.of(context).colorScheme.onPrimary.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ],
                ),
                const _ThemeToggleButton(),
              ],
            ),
          ),
          _buildMenuItem(
            context,
            icon: Icons.dashboard,
            title: 'Dashboard',
            route: '/dashboard',
          ),
          const Divider(),
          _buildMenuItem(
            context,
            icon: Icons.store,
            title: 'Sucursales',
            route: '/sucursales',
          ),
          _buildMenuItem(
            context,
            icon: Icons.delivery_dining,
            title: 'Mensajeros',
            route: '/mensajeros',
          ),
          _buildMenuItem(
            context,
            icon: Icons.payment,
            title: 'Pago de Sucursales',
            route: '/pagos',
          ),
          _buildMenuItem(
            context,
            icon: Icons.credit_card,
            title: 'Métodos de Envío',
            route: '/metodos-envio',
          ),
          _buildMenuItem(
            context,
            icon: Icons.savings,
            title: 'Acumulados Externos',
            route: '/acumulados-externos',
          ),
          const Divider(),
          _buildMenuItem(
            context,
            icon: Icons.pending_actions,
            title: 'Pendientes',
            route: '/pendientes',
          ),
          _buildMenuItem(
            context,
            icon: Icons.calculate,
            title: 'Cuadre General',
            route: '/cuadre',
          ),
          _buildMenuItem(
            context,
            icon: Icons.notifications,
            title: 'Alertas',
            route: '/alertas',
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout, color: AppColors.alerta),
            title: Text(
              'Cerrar sesión',
              style: context.textStyles.bodyLarge?.withColor(AppColors.alerta),
            ),
            onTap: () async {
              Navigator.pop(context);
              await authService.signOut();
              if (context.mounted) {
                context.go('/login');
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMenuItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String route,
  }) {
    final currentRoute = GoRouterState.of(context).matchedLocation;
    final isSelected = currentRoute == route;

    return ListTile(
      leading: Icon(icon, color: isSelected ? Theme.of(context).colorScheme.primary : null),
      title: Text(
        title,
        style: isSelected ? context.textStyles.bodyLarge?.semiBold : context.textStyles.bodyLarge,
      ),
      selected: isSelected,
      selectedTileColor: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.3),
      onTap: () {
        Navigator.pop(context);
        if (!isSelected) {
          context.go(route);
        }
      },
    );
  }
}

/// Botón para alternar entre modo claro y oscuro
class _ThemeToggleButton extends StatelessWidget {
  const _ThemeToggleButton();

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final themeService = ThemeService.of(context);
    
    return Positioned(
      top: 0,
      right: 0,
      child: Material(
        color: Colors.transparent,
        child: IconButton(
          icon: Icon(
            brightness == Brightness.dark ? Icons.light_mode : Icons.dark_mode,
            color: Theme.of(context).colorScheme.onPrimary,
          ),
          tooltip: brightness == Brightness.dark ? 'Modo claro' : 'Modo oscuro',
          onPressed: () {
            themeService.toggleTheme(brightness);
          },
        ),
      ),
    );
  }
}

class _ThemeServiceProvider {
}
