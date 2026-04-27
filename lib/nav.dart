import 'package:contabilidad/pages/alertas_page.dart';
import 'package:contabilidad/pages/cuadre_general_page.dart';
import 'package:contabilidad/pages/dashboard_page.dart';
import 'package:contabilidad/pages/login_page.dart';
import 'package:contabilidad/pages/mensajeros_page.dart';
import 'package:contabilidad/pages/mensajero_detalle_page.dart';
import 'package:contabilidad/pages/mensajero_pdf_preview_page.dart';
import 'package:contabilidad/pages/metodos_envio_page.dart';
import 'package:contabilidad/pages/pago_sucursales_page.dart';
import 'package:contabilidad/pages/pendientes_page.dart';
import 'package:contabilidad/pages/sucursal_detalle_page.dart';
import 'package:contabilidad/pages/sucursales_page.dart';
import 'package:contabilidad/pages/acumulados_externos_page.dart';
import 'package:contabilidad/pages/acumulado_detalle_page.dart';
import 'package:contabilidad/services/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Servicio de navegación global para acceder al contexto desde cualquier lugar
class NavigationService {
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
}

class AppRouter {
  static final GoRouter router = GoRouter(
    navigatorKey: NavigationService.navigatorKey,
    initialLocation: AppRoutes.dashboard,
    redirect: (context, state) {
      final authService = AuthService();
      final isAuthenticated = authService.isAuthenticated;
      final isGoingToLogin = state.matchedLocation == AppRoutes.login;

      // Si no está autenticado y no va al login, redirigir al login
      if (!isAuthenticated && !isGoingToLogin) {
        return AppRoutes.login;
      }

      // Si está autenticado y va al login, redirigir al dashboard
      if (isAuthenticated && isGoingToLogin) {
        return AppRoutes.dashboard;
      }

      // En cualquier otro caso, permitir la navegación
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.login,
        name: 'login',
        pageBuilder: (context, state) => const NoTransitionPage(child: LoginPage()),
      ),
      GoRoute(
        path: AppRoutes.dashboard,
        name: 'dashboard',
        pageBuilder: (context, state) => const NoTransitionPage(child: DashboardPage()),
      ),
      GoRoute(
        path: AppRoutes.sucursales,
        name: 'sucursales',
        pageBuilder: (context, state) => const NoTransitionPage(child: SucursalesPage()),
      ),
      GoRoute(
        path: '${AppRoutes.sucursales}/:id',
        name: 'sucursal-detalle',
        pageBuilder: (context, state) {
          final id = state.pathParameters['id']!;
          return NoTransitionPage(child: SucursalDetallePage(sucursalId: id));
        },
      ),
      GoRoute(
        path: AppRoutes.mensajeros,
        name: 'mensajeros',
        pageBuilder: (context, state) => const NoTransitionPage(child: MensajerosPage()),
      ),
      GoRoute(
        path: '${AppRoutes.mensajeros}/:id',
        name: 'mensajero-detalle',
        pageBuilder: (context, state) {
          final id = state.pathParameters['id']!;
          return NoTransitionPage(child: MensajeroDetallePage(mensajeroId: id));
        },
      ),
      GoRoute(
        path: '${AppRoutes.mensajeros}/:id/pdf',
        name: 'mensajero-pdf',
        pageBuilder: (context, state) {
          final args = state.extra as MensajeroPdfPreviewArgs?;
          if (args == null) {
            return const NoTransitionPage(
              child: Scaffold(body: Center(child: Text('No hay datos para generar el PDF.'))),
            );
          }
          return NoTransitionPage(child: MensajeroPdfPreviewPage(args: args));
        },
      ),
      GoRoute(
        path: AppRoutes.pendientes,
        name: 'pendientes',
        pageBuilder: (context, state) => const NoTransitionPage(child: PendientesPage()),
      ),
      GoRoute(
        path: AppRoutes.cuadre,
        name: 'cuadre',
        pageBuilder: (context, state) => const NoTransitionPage(child: CuadreGeneralPage()),
      ),
      GoRoute(
        path: AppRoutes.pagos,
        name: 'pagos',
        pageBuilder: (context, state) => const NoTransitionPage(child: PagoSucursalesPage()),
      ),
      GoRoute(
        path: AppRoutes.alertas,
        name: 'alertas',
        pageBuilder: (context, state) => const NoTransitionPage(child: AlertasPage()),
      ),
      GoRoute(
        path: AppRoutes.metodosEnvio,
        name: 'metodos-envio',
        pageBuilder: (context, state) => const NoTransitionPage(child: MetodosEnvioPage()),
      ),
      GoRoute(
        path: AppRoutes.acumuladosExternos,
        name: 'acumulados-externos',
        pageBuilder: (context, state) => const NoTransitionPage(child: AcumuladosExternosPage()),
      ),
      GoRoute(
        path: '${AppRoutes.acumuladosExternos}/:id',
        name: 'acumulado-detalle',
        pageBuilder: (context, state) {
          final id = state.pathParameters['id']!;
          return NoTransitionPage(child: AcumuladoDetallePage(acumuladoId: id));
        },
      ),
    ],
  );
}

class AppRoutes {
  static const String login = '/login';
  static const String dashboard = '/dashboard';
  static const String sucursales = '/sucursales';
  static const String mensajeros = '/mensajeros';
  static const String pendientes = '/pendientes';
  static const String cuadre = '/cuadre';
  static const String metodosEnvio = '/metodos-envio';
  static const String pagos = '/pagos';
  static const String alertas = '/alertas';
  static const String acumuladosExternos = '/acumulados-externos';
}
