import 'dart:convert';
import 'package:flutter/material.dart';
import '../config/api.dart';
import '../config/theme.dart';
import '../widgets/loading_states.dart';
import 'package:app_pasos/config/http_client.dart';

/// Recuperar la contraseña con un código de 6 dígitos que llega al correo de
/// la cuenta (POST /auth/forgot-password y /auth/reset-password-code; ver
/// docs/AUTH.md). Paso 1: usuario o correo. Paso 2: código y contraseña nueva.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _idController = TextEditingController();
  final _codeController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _codeSent = false;
  bool _isLoading = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _idController.dispose();
    _codeController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Map<String, dynamic> _json(String body) {
    try {
      final d = jsonDecode(body);
      return d is Map<String, dynamic> ? d : {};
    } catch (_) {
      return {};
    }
  }

  Future<void> _sendCode() async {
    final id = _idController.text.trim();
    if (id.isEmpty) {
      setState(() => _error = 'Escribe tu usuario o tu correo');
      return;
    }
    setState(() { _isLoading = true; _error = null; });
    try {
      final res = await apiHttp.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/forgot-password'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'identifier': id}),
      ).timeout(ApiConfig.timeout);
      final data = _json(res.body);
      if (!mounted) return;
      if (res.statusCode != 200) {
        setState(() { _error = data['error'] ?? 'No se pudo enviar el código'; _isLoading = false; });
        return;
      }
      setState(() {
        _codeSent = true;
        _info = data['message'] ?? 'Si la cuenta tiene correo, te enviamos un código.';
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() { _error = 'Error al conectar con el servidor'; _isLoading = false; });
    }
  }

  Future<void> _resetPassword() async {
    final code = _codeController.text.replaceAll(RegExp(r'\D'), '');
    final newPass = _newPasswordController.text;
    if (code.length != 6) {
      setState(() => _error = 'El código tiene 6 dígitos');
      return;
    }
    if (newPass.length < 6) {
      setState(() => _error = 'La contraseña debe tener al menos 6 caracteres');
      return;
    }
    if (newPass != _confirmPasswordController.text) {
      setState(() => _error = 'Las contraseñas no coinciden');
      return;
    }
    setState(() { _isLoading = true; _error = null; });
    try {
      final res = await apiHttp.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/reset-password-code'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'identifier': _idController.text.trim(), 'code': code, 'newPassword': newPass}),
      ).timeout(ApiConfig.timeout);
      final data = _json(res.body);
      if (!mounted) return;
      if (res.statusCode != 200) {
        setState(() { _error = data['error'] ?? 'No se pudo cambiar la contraseña'; _isLoading = false; });
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Listo: entra con tu contraseña nueva'), backgroundColor: AppTheme.tertiary),
      );
      Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() { _error = 'Error al conectar con el servidor'; _isLoading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(color: AppTheme.background),
        child: Center(
          // En escritorio el formulario no se estira de lado a lado.
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconButton(
                      tooltip: 'Volver',
                      icon: const Icon(Icons.arrow_back, color: Colors.white70),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(height: 24),
                    Text('RECUPERAR CONTRASEÑA', style: AppTheme.titleLarge.copyWith(letterSpacing: 0.4)),
                    const SizedBox(height: 8),
                    Text(
                      _codeSent
                          ? 'Escribe el código de 6 dígitos que te llegó y tu contraseña nueva.'
                          : 'Te enviaremos un código al correo de tu cuenta.',
                      style: AppTheme.bodyMedium,
                    ),
                    const SizedBox(height: 32),
                    if (!_codeSent) ...[
                      _buildField('Usuario o correo', _idController, keyboard: TextInputType.emailAddress),
                      const SizedBox(height: 16),
                      if (_error != null) _buildError(),
                      _button('ENVIAR CÓDIGO', _sendCode),
                    ] else ...[
                      if (_info != null)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppTheme.surface.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
                          ),
                          child: Text(_info!, style: AppTheme.bodyMedium),
                        ),
                      _buildField('Código', _codeController, keyboard: TextInputType.number, maxLength: 7),
                      const SizedBox(height: 16),
                      _buildField('Nueva contraseña', _newPasswordController, obscure: true),
                      const SizedBox(height: 16),
                      _buildField('Confirmar contraseña', _confirmPasswordController, obscure: true),
                      const SizedBox(height: 16),
                      if (_error != null) _buildError(),
                      _button('CAMBIAR CONTRASEÑA', _resetPassword),
                      const SizedBox(height: 8),
                      Center(
                        child: TextButton(
                          onPressed: _isLoading
                              ? null
                              : () => setState(() { _codeSent = false; _error = null; _info = null; _codeController.clear(); }),
                          child: const Text('No me llegó: pedir otro código'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Text(
                      '¿Tu cuenta no tiene correo? Escríbele a tu coach o al soporte de HybridPace para recuperarla.',
                      style: AppTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _button(String label, VoidCallback onPressed) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: _isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.primary,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
        child: _isLoading
            ? const InlineSpinner()
            : Text(label, style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.4)),
      ),
    );
  }

  Widget _buildField(String label, TextEditingController controller,
      {bool obscure = false, TextInputType? keyboard, int? maxLength}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(4),
      ),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        keyboardType: keyboard,
        maxLength: maxLength,
        autocorrect: false,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: AppTheme.darkGrey),
          border: InputBorder.none,
          counterText: '',
        ),
      ),
    );
  }

  Widget _buildError() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Text(_error!, style: const TextStyle(color: AppTheme.error, fontSize: 14)),
    );
  }
}
