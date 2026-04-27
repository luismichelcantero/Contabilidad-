import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// Servicio de autenticación con Firebase Auth
class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  final _auth = FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;

  /// Stream del estado de autenticación
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  /// Usuario actual
  User? get currentUser => _auth.currentUser;

  /// Verifica si hay un usuario autenticado
  bool get isAuthenticated => currentUser != null;

  /// Inicia sesión con email y contraseña
  Future<User?> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    try {
      debugPrint('🔐 Iniciando sesión para: $email');
      
      final credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (credential.user != null) {
        await _updateUserData(credential.user!);
        debugPrint('✅ Sesión iniciada exitosamente');
      }

      return credential.user;
    } on FirebaseAuthException catch (e) {
      debugPrint('❌ Error de autenticación: ${e.code}');
      throw _handleAuthException(e);
    } catch (e) {
      debugPrint('❌ Error inesperado: $e');
      throw 'Error al iniciar sesión: $e';
    }
  }

  /// Registra un nuevo usuario con email y contraseña
  Future<User?> signUpWithEmailAndPassword({
    required String email,
    required String password,
    String? displayName,
  }) async {
    try {
      debugPrint('📝 Registrando nuevo usuario: $email');
      
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (credential.user != null) {
        // Actualizar nombre de usuario si se proporcionó
        if (displayName != null && displayName.isNotEmpty) {
          await credential.user!.updateDisplayName(displayName);
        }

        // Crear documento de usuario en Firestore
        await _createUserDocument(credential.user!, displayName: displayName);
        
        debugPrint('✅ Usuario registrado exitosamente');
      }

      return credential.user;
    } on FirebaseAuthException catch (e) {
      debugPrint('❌ Error de registro: ${e.code}');
      throw _handleAuthException(e);
    } catch (e) {
      debugPrint('❌ Error inesperado: $e');
      throw 'Error al registrar usuario: $e';
    }
  }

  /// Cierra la sesión actual
  Future<void> signOut() async {
    try {
      debugPrint('🚪 Cerrando sesión...');
      await _auth.signOut();
      debugPrint('✅ Sesión cerrada exitosamente');
    } catch (e) {
      debugPrint('❌ Error al cerrar sesión: $e');
      throw 'Error al cerrar sesión: $e';
    }
  }

  /// Envía un email de recuperación de contraseña
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      debugPrint('📧 Enviando email de recuperación a: $email');
      await _auth.sendPasswordResetEmail(email: email);
      debugPrint('✅ Email de recuperación enviado');
    } on FirebaseAuthException catch (e) {
      debugPrint('❌ Error enviando email: ${e.code}');
      throw _handleAuthException(e);
    } catch (e) {
      debugPrint('❌ Error inesperado: $e');
      throw 'Error al enviar email de recuperación: $e';
    }
  }

  /// Crea el documento del usuario en Firestore
  Future<void> _createUserDocument(User user, {String? displayName}) async {
    try {
      final now = DateTime.now();
      await _firestore.collection('users').doc(user.uid).set({
        'uid': user.uid,
        'email': user.email,
        'displayName': displayName ?? user.displayName,
        'role': 'contador', // Rol por defecto
        'createdAt': Timestamp.fromDate(now),
        'updatedAt': Timestamp.fromDate(now),
      });
      debugPrint('📄 Documento de usuario creado en Firestore');
    } catch (e) {
      debugPrint('❌ Error creando documento de usuario: $e');
    }
  }

  /// Actualiza los datos del usuario en Firestore
  Future<void> _updateUserData(User user) async {
    try {
      final docRef = _firestore.collection('users').doc(user.uid);
      final doc = await docRef.get();
      
      if (doc.exists) {
        // Actualizar última conexión
        await docRef.update({
          'updatedAt': Timestamp.fromDate(DateTime.now()),
          'lastSignIn': Timestamp.fromDate(DateTime.now()),
        });
      } else {
        // Crear documento si no existe
        await _createUserDocument(user);
      }
    } catch (e) {
      debugPrint('❌ Error actualizando datos de usuario: $e');
    }
  }

  /// Maneja las excepciones de Firebase Auth y retorna mensajes legibles
  String _handleAuthException(FirebaseAuthException e) {
    switch (e.code) {
      case 'user-not-found':
        return 'No se encontró un usuario con ese email';
      case 'wrong-password':
        return 'Contraseña incorrecta';
      case 'email-already-in-use':
        return 'Este email ya está registrado';
      case 'weak-password':
        return 'La contraseña debe tener al menos 6 caracteres';
      case 'invalid-email':
        return 'Email inválido';
      case 'user-disabled':
        return 'Esta cuenta ha sido deshabilitada';
      case 'too-many-requests':
        return 'Demasiados intentos. Intenta más tarde';
      case 'operation-not-allowed':
        return 'Operación no permitida';
      case 'network-request-failed':
        return 'Error de conexión. Verifica tu internet';
      default:
        return 'Error de autenticación: ${e.message}';
    }
  }

  /// Obtiene los datos del usuario actual desde Firestore
  Future<Map<String, dynamic>?> getCurrentUserData() async {
    try {
      if (currentUser == null) return null;
      
      final doc = await _firestore.collection('users').doc(currentUser!.uid).get();
      return doc.data();
    } catch (e) {
      debugPrint('❌ Error obteniendo datos de usuario: $e');
      return null;
    }
  }
}
