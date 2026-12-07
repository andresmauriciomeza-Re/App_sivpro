// new_password_screen.dart
import 'package:flutter/services.dart' show MaxLengthEnforcement;
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../network/api_exception.dart';
import '../shared/page_transitions.dart';
import '../shared/validators.dart';
import 'auth_service.dart';
import 'aviso_auth.dart';
import 'password_updated_screen.dart';
import '../shared/mensaje_app.dart';

class NewPasswordScreen extends StatefulWidget {
  const NewPasswordScreen({
    super.key,
    required this.email,
    required this.codigo,
  });

  final String email;
  final String codigo;

  @override
  State<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends State<NewPasswordScreen> {
  static const Color splashRojo = Color(0xE6C32828);
  static const Color campoGris = Color(0xFFF2F2F2);
  static const _minimoCaracteres = 8;
  static const _limiteLongitud = 72;

  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscure1 = true;
  bool _obscure2 = true;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _passwordController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _showMessage(String message, [TipoMensaje tipo = TipoMensaje.error]) {
    ScaffoldMessenger.of(context).mostrarMensaje(
      message,
      tipo: tipo,
      sobreBarraPanel: false,
      fondoSuave: true,
    );
  }

  Future<void> _onCambiar() async {
    if (_guardando) return;
    final password = _passwordController.text;
    if (!_hasValidLength(password) ||
        !_hasUpperCase(password) ||
        !_hasLowerCase(password) ||
        !_hasNumber(password) ||
        !_hasNoWhitespace(password)) {
      _showMessage('La contraseña no cumple los requisitos.');
      return;
    }
    if (_confirmController.text != password) {
      _showMessage('Las contraseñas no coinciden.');
      return;
    }

    setState(() => _guardando = true);
    try {
      await AuthService.instance.restablecerContrasena(
        widget.email,
        widget.codigo,
        password,
      );
      if (!mounted) return;
      // Sin pantallas intermedias: atrás vuelve al login (la raíz).
      Navigator.of(context).pushAndRemoveUntil(
        heroFadeRoute(const PasswordUpdatedScreen()),
        (route) => route.isFirst,
      );
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (_) {
      if (mounted) _showMessage('No se pudo completar la operación.');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  // Mismas reglas que el registro y el backend (Ñ y tildes cuentan).
  bool _hasValidLength(String p) => contrasenaLongitudValida(p);
  bool _hasUpperCase(String p) => contrasenaTieneMayuscula(p);
  bool _hasLowerCase(String p) => contrasenaTieneMinuscula(p);
  bool _hasNumber(String p) => contrasenaTieneNumero(p);
  bool _hasNoWhitespace(String p) => contrasenaSinEspacios(p);

  String? _avisoLongitud(String value) {
    if (value.length < _minimoCaracteres || _hasValidLength(value)) return null;
    return 'Máximo $_limiteLongitud bytes UTF-8.';
  }

  InputDecoration _dec(
    String hint,
    VoidCallback toggle,
    bool obscure, {
    required String? errorText,
  }) {
    return InputDecoration(
      hintText: hint,
      counterText: '',
      errorText: errorText,
      errorMaxLines: 2,
      hintStyle: GoogleFonts.poppins(color: Colors.black38),
      filled: true,
      fillColor: campoGris,
      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: splashRojo, width: 1.4),
      ),
      suffixIcon: IconButton(
        icon: Icon(
          obscure ? Icons.visibility_off : Icons.visibility,
          color: Colors.black38,
        ),
        onPressed: toggle,
      ),
    );
  }

  Widget _buildRequirements(String password) {
    final items = <(String, bool?)>[
      (
        'Mínimo $_minimoCaracteres caracteres.',
        password.length >= _minimoCaracteres,
      ),
      ('Una mayúscula.', _hasUpperCase(password)),
      ('Una minúscula.', _hasLowerCase(password)),
      ('Un número.', _hasNumber(password)),
      ('Sin espacios.', password.isNotEmpty && _hasNoWhitespace(password)),
      (r'Símbolos (@, #, $, !) · opcional', null),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Tu contraseña debe incluir:',
          style: GoogleFonts.poppins(
            color: Colors.black87,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 12.0;
            final textScale = MediaQuery.textScalerOf(context).scale(13) / 13;
            final twoColumns = constraints.maxWidth >= 312 * textScale;
            final itemWidth = twoColumns
                ? (constraints.maxWidth - gap) / 2
                : constraints.maxWidth;

            return Wrap(
              spacing: gap,
              children: [
                for (final (label, passed) in items)
                  SizedBox(
                    width: itemWidth,
                    child: _buildRequirementItem(label, passed),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildRequirementItem(String label, bool? passed) {
    final (icon, color, status) = switch (passed) {
      true => (Icons.check_circle, const Color(0xFF34A853), 'Cumplido'),
      false => (Icons.radio_button_unchecked, Colors.black26, 'Pendiente'),
      null => (Icons.info_outline, Colors.black54, null),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: MergeSemantics(
        child: Row(
          children: [
            Icon(icon, color: color, size: 20, semanticLabel: status),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: GoogleFonts.poppins(
                  color: passed == true ? Colors.black87 : Colors.black54,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final password = _passwordController.text;

    return Scaffold(
      backgroundColor: AuthBackground.color,
      body: AuthBackground(
        hasBackHeader: true,
        hasLongForm: true,
        child: Column(
          children: [
            const AuthBackHeader(title: 'Nueva contraseña'),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 80,
                            height: 80,
                            decoration: BoxDecoration(
                              color: splashRojo.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.lock_reset,
                              color: splashRojo,
                              size: 40,
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'Nueva contraseña',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.montserrat(
                              color: Colors.black87,
                              fontSize: 28,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Crea una contraseña segura para tu cuenta.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.poppins(
                              color: Colors.black54,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 28),

                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Nueva contraseña',
                              style: GoogleFonts.poppins(
                                color: Colors.black87,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _passwordController,
                            obscureText: _obscure1,
                            maxLength: _limiteLongitud,
                            maxLengthEnforcement: MaxLengthEnforcement.none,
                            style: GoogleFonts.poppins(color: Colors.black87),
                            decoration: _dec(
                              'Ingresa tu nueva contraseña',
                              () => setState(() => _obscure1 = !_obscure1),
                              _obscure1,
                              errorText: _avisoLongitud(password),
                            ),
                          ),
                          const SizedBox(height: 16),

                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Confirmar contraseña',
                              style: GoogleFonts.poppins(
                                color: Colors.black87,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _confirmController,
                            obscureText: _obscure2,
                            maxLength: _limiteLongitud,
                            maxLengthEnforcement: MaxLengthEnforcement.none,
                            onChanged: (_) => setState(() {}),
                            style: GoogleFonts.poppins(color: Colors.black87),
                            decoration: _dec(
                              'Repite tu contraseña',
                              () => setState(() => _obscure2 = !_obscure2),
                              _obscure2,
                              errorText: _avisoLongitud(
                                _confirmController.text,
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          _buildRequirements(password),
                          const SizedBox(height: 22),

                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _guardando ? null : _onCambiar,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: splashRojo,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 18,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: _guardando
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2.4,
                                      ),
                                    )
                                  : Text(
                                      'Cambiar contraseña',
                                      style: GoogleFonts.poppins(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 16,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 32),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
