import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'activity_center.dart';
import 'app_config.dart';
import 'upsglam_api.dart';

class AppServices {
  AppServices._();

  static final instance = AppServices._();

  AppConfig config = AppConfig.fromEnvironment();
  SharedPreferences? _preferences;
  bool initialized = false;

  /// Notificaciones y conversaciones de la sesión actual.
  final activity = ActivityCenter();

  /// Cambia cuando la app publica algo, para que el feed vuelva a consultarse.
  final feedRevision = ValueNotifier<int>(0);

  /// Cambia cuando se crea, edita o elimina un grupo, o una membresía.
  final communitiesRevision = ValueNotifier<int>(0);

  void communitiesChanged() => communitiesRevision.value++;

  Future<void> initialize() async {
    if (initialized) return;
    _preferences = await SharedPreferences.getInstance();
    if (config.hasSupabase) {
      await Supabase.initialize(
        url: config.supabaseUrl,
        publishableKey: config.supabaseAnonKey,
      );
    }
    initialized = true;
  }

  /// Sin Supabase no hay cuentas, así que la app no puede iniciar sesión.
  bool get configured => initialized && config.hasSupabase;
  bool get hasSession =>
      configured && Supabase.instance.client.auth.currentSession != null;
  String get apiUrl =>
      _preferences?.getString('api_url') ?? config.defaultApiUrl;
  String? get accessToken => configured
      ? Supabase.instance.client.auth.currentSession?.accessToken
      : null;
  String? get currentUserId =>
      configured ? Supabase.instance.client.auth.currentUser?.id : null;

  UpsGlamApi get api => UpsGlamApi(baseUrl: apiUrl, token: accessToken);

  /// Eventos de Supabase Auth: cierre de sesión o renovación fallida del token.
  Stream<AuthState>? get authChanges =>
      configured ? Supabase.instance.client.auth.onAuthStateChange : null;

  void _requireConfiguration() {
    if (!configured) {
      throw const AuthException(
        'Esta versión de la app no tiene configurado Supabase.',
      );
    }
  }

  Future<void> setApiUrl(String value) async {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        !uri.hasAuthority ||
        !const {'http', 'https'}.contains(uri.scheme.toLowerCase())) {
      throw const FormatException('Escribe una URL HTTP o HTTPS válida.');
    }
    await _preferences?.setString(
      'api_url',
      value.trim().replaceFirst(RegExp(r'/+$'), ''),
    );
    communitiesChanged(); // Las pantallas vuelven a consultar el servidor nuevo.
  }

  Future<void> authenticate({
    required bool register,
    required String email,
    required String password,
    required String displayName,
  }) async {
    _requireConfiguration();
    if (register) {
      final response = await Supabase.instance.client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'display_name': displayName.trim()},
      );
      if (response.session == null) {
        throw const AuthException(
          'Revisa tu correo y confirma la cuenta antes de ingresar.',
        );
      }
    } else {
      await Supabase.instance.client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
    }
  }

  Future<void> resetPassword(String email) async {
    _requireConfiguration();
    await Supabase.instance.client.auth.resetPasswordForEmail(email);
  }

  Future<void> signOut() async {
    activity.stop();
    if (configured) await Supabase.instance.client.auth.signOut();
  }
}
