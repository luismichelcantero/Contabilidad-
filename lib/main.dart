import 'package:contabilidad/nav.dart';
import 'package:contabilidad/services/auth_service.dart';
import 'package:contabilidad/services/theme_service.dart';
import 'package:contabilidad/services/metodo_envio_service.dart';
import 'package:contabilidad/services/migration_service.dart';
import 'package:contabilidad/theme.dart';
import 'package:contabilidad/firebase_options.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Inicializar Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  
  // Ejecutar migraciones de normalización (solo una vez)
  await MigrationService().ejecutarMigraciones();
  
  // Inicializar métodos de envío globales por defecto
  await MetodoEnvioService().inicializarMetodosPorDefecto();
  
  await initializeDateFormatting('es', null);
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  MyApp({super.key});

  final ThemeService _themeService = ThemeService();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: AuthService().authStateChanges,
      builder: (context, snapshot) {
        // Mostrar pantalla de carga mientras se verifica la autenticación
        if (snapshot.connectionState == ConnectionState.waiting) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: lightTheme,
            home: const Scaffold(
              body: Center(
                child: CircularProgressIndicator(),
              ),
            ),
          );
        }

        // IMPORTANTE: Refrescar el router cuando cambia el estado de autenticación
        // Esto asegura que las redirecciones funcionen correctamente
        return ListenableBuilder(
          listenable: _themeService,
          builder: (context, _) {
            return MaterialApp.router(
              key: ValueKey(snapshot.data?.uid ?? 'not-authenticated'),
              title: 'Sistema de Contabilidad',
              debugShowCheckedModeBanner: false,
              theme: lightTheme,
              darkTheme: darkTheme,
              themeMode: _themeService.themeMode,
              routerConfig: AppRouter.router,
              builder: (context, child) {
                // Hacer el ThemeService accesible en toda la app
                return ThemeServiceProvider(
                  themeService: _themeService,
                  child: child!,
                );
              },
            );
          },
        );
      },
    );
  }
}
