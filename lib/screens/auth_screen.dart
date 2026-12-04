import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../core/app_services.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.onAuthenticated});

  final VoidCallback onAuthenticated;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _showForm = false;
  bool _register = false;
  bool _obscurePassword = true;
  bool _loading = false;
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    await _enter(
      () => AppServices.instance.authenticate(
        register: _register,
        email: _emailController.text,
        password: _passwordController.text,
        displayName: _nameController.text,
      ),
    );
  }

  Future<void> _resetPassword() async {
    final email = _emailController.text.trim();
    if (!email.contains('@')) {
      _show('Escribe primero tu correo.');
      return;
    }
    try {
      await AppServices.instance.resetPassword(email);
      _show('Te enviamos un enlace a $email.');
    } catch (error) {
      _show(_message(error));
    }
  }

  Future<void> _enter(Future<void> Function() action) async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      await action();
      if (!mounted) return;
      widget.onAuthenticated();
    } catch (error) {
      _show(_message(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _message(Object error) =>
      error is AuthException ? error.message : error.toString();

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          child: _showForm ? _buildForm(context) : _buildWelcome(context),
        ),
      ),
    );
  }

  Widget _buildWelcome(BuildContext context) {
    return Stack(
      key: const ValueKey('welcome'),
      children: [
        Positioned(
          left: -80,
          top: -90,
          child: _GlowBlob(
            color: AppColors.navy.withValues(alpha: 0.2),
            size: 260,
          ),
        ),
        Positioned(
          right: -100,
          top: 170,
          child: _GlowBlob(
            color: AppColors.gold.withValues(alpha: 0.17),
            size: 280,
          ),
        ),
        Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 110, 24, 28),
            child: Column(
              children: [
                Container(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x33E0A81C),
                        blurRadius: 80,
                        spreadRadius: 12,
                      ),
                    ],
                  ),
                  child: Image.asset(
                    'logo/logo.webp',
                    width: 220,
                    height: 220,
                    semanticLabel: 'Logo de UPSGlam',
                  ),
                ),
                const SizedBox(height: 26),
                const SizedBox(height: 18),
                Text(
                  'Tu gente. Tus ideas.\nUn mismo lugar.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    fontSize: 38,
                    height: 1.03,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Descubre comunidades de la UPS, comparte momentos y crea junto a personas con tus mismos intereses.',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(color: AppColors.muted),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: GradientButton(
                    label: 'Crear mi cuenta',
                    icon: Icons.arrow_forward_rounded,
                    onPressed: () => setState(() {
                      _showForm = true;
                      _register = true;
                    }),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const Key('login-button'),
                    onPressed: () => setState(() {
                      _showForm = true;
                      _register = false;
                    }),
                    icon: const Icon(Icons.login_rounded),
                    label: const Text('Ya tengo una cuenta'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      textStyle: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const Positioned(
          left: 20,
          right: 20,
          top: 24,
          child: Center(child: Wordmark()),
        ),
      ],
    );
  }

  Widget _buildForm(BuildContext context) {
    return SingleChildScrollView(
      key: ValueKey(_register ? 'register' : 'login'),
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 32),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              height: 48,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton.filledTonal(
                      tooltip: 'Volver',
                      onPressed: () => setState(() => _showForm = false),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                  ),
                  const Wordmark(),
                ],
              ),
            ),
            const SizedBox(height: 42),
            Text(
              _register ? 'Crea tu perfil' : 'Qué bueno verte',
              style: Theme.of(
                context,
              ).textTheme.displaySmall?.copyWith(fontSize: 36),
            ),
            const SizedBox(height: 10),
            Text(
              _register
                  ? 'Tu cuenta te conecta con todas las comunidades.'
                  : 'Ingresa y mira qué está pasando en tus grupos.',
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: 34),
            if (_register) ...[
              TextFormField(
                controller: _nameController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Nombre completo',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                validator: (value) => (value == null || value.trim().length < 3)
                    ? 'Escribe tu nombre completo'
                    : null,
              ),
              const SizedBox(height: 14),
            ],
            TextFormField(
              key: const Key('email-field'),
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Correo institucional',
                prefixIcon: Icon(Icons.alternate_email_rounded),
              ),
              validator: (value) => (value == null || !value.contains('@'))
                  ? 'Ingresa un correo válido'
                  : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const Key('password-field'),
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: 'Contraseña',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (value) => (value == null || value.length < 6)
                  ? 'Usa al menos 6 caracteres'
                  : null,
            ),
            if (!_register)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _resetPassword,
                  child: const Text('¿Olvidaste tu contraseña?'),
                ),
              )
            else
              const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: GradientButton(
                label: _loading
                    ? 'Conectando…'
                    : (_register ? 'Crear cuenta' : 'Ingresar'),
                onPressed: _loading ? null : _submit,
              ),
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _register
                      ? '¿Ya tienes una cuenta?'
                      : '¿Aún no tienes una cuenta?',
                ),
                TextButton(
                  onPressed: () => setState(() => _register = !_register),
                  child: Text(_register ? 'Ingresa' : 'Regístrate'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GlowBlob extends StatelessWidget {
  const _GlowBlob({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
      ),
    );
  }
}
