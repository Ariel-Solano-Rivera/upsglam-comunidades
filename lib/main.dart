import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthChangeEvent;

import 'core/app_services.dart';
import 'screens/app_shell.dart';
import 'screens/auth_screen.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppServices.instance.initialize();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
  runApp(const UpsGlamApp());
}

class UpsGlamApp extends StatefulWidget {
  const UpsGlamApp({super.key});

  @override
  State<UpsGlamApp> createState() => _UpsGlamAppState();
}

class _UpsGlamAppState extends State<UpsGlamApp> {
  bool _authenticated = AppServices.instance.hasSession;
  StreamSubscription<Object?>? _authSubscription;

  @override
  void initState() {
    super.initState();
    // Si la sesión se cierra o el token ya no puede renovarse, se vuelve al acceso
    // en lugar de dejar la app abierta con llamadas que fallarían con 401.
    _authSubscription = AppServices.instance.authChanges?.listen((state) {
      final lost =
          state.event == AuthChangeEvent.signedOut || state.session == null;
      if (lost && _authenticated && mounted) {
        AppServices.instance.activity.stop();
        setState(() => _authenticated = false);
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _signOut() async {
    await AppServices.instance.signOut();
    if (mounted) setState(() => _authenticated = false);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UPSGlam Comunidades',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: _authenticated
            ? AppShell(
                key: const ValueKey('app-shell'),
                onSignOut: () {
                  _signOut();
                },
              )
            : AuthScreen(
                key: const ValueKey('auth-screen'),
                onAuthenticated: () => setState(() => _authenticated = true),
              ),
      ),
    );
  }
}
