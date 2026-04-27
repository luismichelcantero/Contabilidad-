import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Servicio para gestionar el tema de la aplicación
/// Soporta modo automático (según el sistema) y modo manual (elegido por el usuario)
class ThemeService extends ChangeNotifier {
  static const String _themeModeKey = 'theme_mode';
  ThemeMode _themeMode = ThemeMode.system;

  ThemeService() {
    _loadThemeMode();
  }

  ThemeMode get themeMode => _themeMode;

  /// Obtiene el ThemeService del contexto actual
  static ThemeService of(BuildContext context) {
    final provider = context.dependOnInheritedWidgetOfExactType<ThemeServiceProvider>();
    assert(provider != null, 'No ThemeServiceProvider found in context');
    return provider!.themeService;
  }

  /// Carga la preferencia de tema guardada
  Future<void> _loadThemeMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedMode = prefs.getString(_themeModeKey);
      
      if (savedMode != null) {
        _themeMode = ThemeMode.values.firstWhere(
          (mode) => mode.toString() == savedMode,
          orElse: () => ThemeMode.system,
        );
        notifyListeners();
      }
    } catch (e) {
      // Si falla la carga, usar modo sistema por defecto
      _themeMode = ThemeMode.system;
    }
  }

  /// Cambia el modo del tema y guarda la preferencia
  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    
    _themeMode = mode;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themeModeKey, mode.toString());
    } catch (e) {
      debugPrint('Error al guardar preferencia de tema: $e');
    }
  }

  /// Alterna entre modo claro y oscuro
  /// Si está en modo sistema, cambia al modo opuesto del brillo actual
  Future<void> toggleTheme(Brightness currentBrightness) async {
    if (_themeMode == ThemeMode.system) {
      // Si está en modo sistema, cambiar al modo opuesto del brillo actual
      await setThemeMode(
        currentBrightness == Brightness.dark ? ThemeMode.light : ThemeMode.dark,
      );
    } else if (_themeMode == ThemeMode.light) {
      await setThemeMode(ThemeMode.dark);
    } else {
      await setThemeMode(ThemeMode.light);
    }
  }
}

/// Provider para hacer el ThemeService accesible en toda la app
class ThemeServiceProvider extends InheritedWidget {
  final ThemeService themeService;

  const ThemeServiceProvider({
    super.key,
    required this.themeService,
    required super.child,
  });

  @override
  bool updateShouldNotify(ThemeServiceProvider oldWidget) {
    return themeService != oldWidget.themeService;
  }
}
