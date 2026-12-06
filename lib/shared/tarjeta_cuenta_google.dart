import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_service.dart';
import '../config/api_config.dart';
import '../network/api_exception.dart';
import '../theme/app_colors.dart';
import '../theme/paleta_app.dart';
import 'mensaje_app.dart';
import 'validators.dart';

/// Gestión de Google en el perfil del cliente y del personal.
class TarjetaCuentaGoogle extends StatefulWidget {
  const TarjetaCuentaGoogle({
    super.key,
    required this.bloqueada,
    this.radio = 24,
    this.sobreBarraPanel = true,
  });

  final bool bloqueada;
  final double radio;
  final bool sobreBarraPanel;

  @override
  State<TarjetaCuentaGoogle> createState() => _TarjetaCuentaGoogleState();
}

class _TarjetaCuentaGoogleState extends State<TarjetaCuentaGoogle> {
  static const _verificacionPendiente =
      'La vinculación fue aceptada, pero el estado sigue sin confirmarse. Actualiza el perfil.';
  final _auth = AuthService.instance;
  bool _pidiendoContrasena = false;
  bool _ocupada = false;

  bool get _puedeActuar =>
      !_pidiendoContrasena &&
      !_ocupada &&
      !widget.bloqueada &&
      !_auth.cambioGoogleEnCurso &&
      _auth.googleDisponible &&
      _auth.isAuthenticated;

  void _avisar(String mensaje, TipoMensaje tipo) {
    if (!mounted || !_auth.isAuthenticated) return;
    ScaffoldMessenger.of(context).mostrarMensaje(
      mensaje,
      tipo: tipo,
      sobreBarraPanel: widget.sobreBarraPanel,
    );
  }

  Future<void> _actualizarEstado() async {
    final pendiente = _auth.vinculoGooglePendiente;
    try {
      await _auth.refrescarPerfil();
    } catch (_) {
      _avisar(
        pendiente ? _verificacionPendiente : 'No se pudo actualizar el perfil.',
        pendiente ? TipoMensaje.informacion : TipoMensaje.error,
      );
      return;
    }
    if (pendiente && _auth.googleVinculado == true) {
      _avisar('Cuenta de Google vinculada.', TipoMensaje.exito);
    } else if (_auth.googleVinculado == null) {
      _avisar(
        pendiente
            ? _verificacionPendiente
            : 'El estado sigue sin estar disponible.',
        TipoMensaje.informacion,
      );
    }
  }

  Future<void> _actualizarDesdeTarjeta() async {
    if (!_puedeActuar) return;
    setState(() => _ocupada = true);
    try {
      await _actualizarEstado();
    } finally {
      if (mounted) setState(() => _ocupada = false);
    }
  }

  Future<void> _gestionarVinculo({required bool desvincular}) async {
    if (!_puedeActuar || _auth.googleVinculado != desvincular) return;
    final revision = _auth.revisionSesion;
    _pidiendoContrasena = true;
    try {
      final contrasena = await showDialog<String>(
        context: context,
        builder: (_) => _DialogoContrasena(
          titulo: desvincular
              ? 'Desvincular cuenta de Google'
              : 'Vincular cuenta de Google',
          mensaje: desvincular
              ? 'Dejarás de poder iniciar sesión con Google y tendrás que iniciar sesión nuevamente.'
              : 'Confirma tu contraseña actual antes de elegir tu cuenta de Google.',
          accion: desvincular ? 'Desvincular' : 'Vincular',
        ),
      );
      if (!mounted ||
          contrasena == null ||
          !_auth.isAuthenticated ||
          _auth.revisionSesion != revision ||
          _auth.googleVinculado != desvincular) {
        return;
      }

      setState(() => _ocupada = true);
      if (desvincular) {
        await _auth.desvincularGoogle(contrasena);
      } else if (await _auth.vincularGoogle(contrasena)) {
        await _actualizarEstado();
      }
    } on ApiException catch (error) {
      _avisar(error.message, TipoMensaje.error);
    } catch (_) {
      _avisar(
        'No se pudo completar la operación con Google.',
        TipoMensaje.error,
      );
    } finally {
      _pidiendoContrasena = false;
      if (mounted && _ocupada) setState(() => _ocupada = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _auth,
    builder: (context, _) {
      if (!_auth.googleDisponible || !_auth.isAuthenticated) {
        return const SizedBox.shrink();
      }

      final p = context.pal;
      final vinculado = _auth.googleVinculado;
      final (estado, detalle, accion, icono) = switch (vinculado) {
        true => (
          'Vinculada',
          null,
          'Desvincular cuenta',
          Icons.check_circle_outline,
        ),
        false => (
          'No vinculada',
          'Vincula Google para usarlo al iniciar sesión.',
          'Vincular cuenta de Google',
          Icons.link_off,
        ),
        null => (
          'Estado no disponible',
          _auth.vinculoGooglePendiente
              ? 'Actualiza el perfil para confirmar la vinculación.'
              : 'No pudimos determinar si tu cuenta está vinculada.',
          'Actualizar perfil',
          Icons.info_outline,
        ),
      };
      final colorEstado = vinculado == true
          ? p.exitoTexto(AppColors.bannerGreenFg)
          : p.secundario(AppColors.muted);

      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Material(
          color: p.tarjeta(Colors.white),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(widget.radio),
            side: BorderSide(color: p.borde(AppColors.profileCardBorder)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Image.asset(
                        'assets/img/google_g.png',
                        width: 24,
                        height: 24,
                        excludeFromSemantics: true,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Cuenta de Google',
                            style: GoogleFonts.poppins(
                              color: p.texto(AppColors.ink),
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Icon(icono, color: colorEstado, size: 16),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  estado,
                                  style: GoogleFonts.poppins(
                                    color: colorEstado,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (detalle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      detalle,
                      style: GoogleFonts.poppins(
                        color: p.secundario(AppColors.muted),
                        fontSize: 12,
                      ),
                    ),
                  ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: !_puedeActuar
                        ? null
                        : vinculado == null
                        ? _actualizarDesdeTarjeta
                        : () => _gestionarVinculo(desvincular: vinculado),
                    style: TextButton.styleFrom(
                      foregroundColor: p.rojo(AppColors.red),
                      minimumSize: const Size(48, 48),
                      tapTargetSize: MaterialTapTargetSize.padded,
                    ),
                    child: _ocupada || _auth.cambioGoogleEnCurso
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              semanticsLabel: 'Operación con Google en curso',
                            ),
                          )
                        : Text(accion, textAlign: TextAlign.end),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class BotonRevocarSesiones extends StatefulWidget {
  const BotonRevocarSesiones({
    super.key,
    required this.bloqueado,
    this.sobreBarraPanel = true,
  });

  final bool bloqueado;
  final bool sobreBarraPanel;

  @override
  State<BotonRevocarSesiones> createState() => _BotonRevocarSesionesState();
}

class _BotonRevocarSesionesState extends State<BotonRevocarSesiones> {
  bool _ocupado = false;

  Future<void> _confirmar() async {
    final auth = AuthService.instance;
    final revision = auth.revisionSesion;
    setState(() => _ocupado = true);
    try {
      final contrasena = await showDialog<String>(
        context: context,
        builder: (_) => const _DialogoContrasena(
          titulo: 'Cerrar todas las sesiones',
          mensaje: 'Esta acción cierra tu sesión en todos los dispositivos.',
          accion: 'Cerrar todas',
        ),
      );
      if (!mounted || contrasena == null || auth.revisionSesion != revision) {
        return;
      }
      await auth.revocarSesiones(contrasena);
    } on ApiException catch (error) {
      if (mounted && auth.revisionSesion == revision) {
        ScaffoldMessenger.of(context).mostrarMensaje(
          error.message,
          tipo: TipoMensaje.error,
          sobreBarraPanel: widget.sobreBarraPanel,
        );
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ApiConfig.revocacionHabilitada ||
        !AuthService.instance.isAuthenticated) {
      return const SizedBox.shrink();
    }
    return TextButton(
      onPressed: widget.bloqueado || _ocupado ? null : _confirmar,
      child: const Text('Cerrar todas las sesiones'),
    );
  }
}

class _DialogoContrasena extends StatefulWidget {
  const _DialogoContrasena({
    required this.titulo,
    required this.mensaje,
    required this.accion,
  });

  final String titulo;
  final String mensaje;
  final String accion;

  @override
  State<_DialogoContrasena> createState() => _DialogoContrasenaState();
}

class _DialogoContrasenaState extends State<_DialogoContrasena> {
  final _formulario = GlobalKey<FormState>();
  final _contrasena = TextEditingController();
  bool _oculta = true;
  bool _cerrando = false;

  void _confirmar() {
    if (_cerrando || !_formulario.currentState!.validate()) return;
    _cerrando = true;
    final contrasena = _contrasena.text;
    _contrasena.clear();
    Navigator.of(context).pop(contrasena);
  }

  @override
  void dispose() {
    _contrasena.clear();
    _contrasena.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(
      colorScheme: Theme.of(context).colorScheme.copyWith(
        primary: context.pal.rojoBoton(AppColors.red),
        onPrimary: Colors.white,
      ),
    ),
    child: AlertDialog(
      backgroundColor: context.pal.tarjeta(Colors.white),
      title: Text(widget.titulo),
      scrollable: true,
      content: Form(
        key: _formulario,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.mensaje),
            const SizedBox(height: 12),
            TextFormField(
              controller: _contrasena,
              validator: loginPasswordValidator,
              obscureText: _oculta,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _confirmar(),
              decoration: InputDecoration(
                labelText: 'Contraseña actual',
                suffixIcon: IconButton(
                  tooltip: _oculta
                      ? 'Mostrar contraseña'
                      : 'Ocultar contraseña',
                  icon: Icon(
                    _oculta
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => _oculta = !_oculta),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _confirmar, child: Text(widget.accion)),
      ],
    ),
  );
}
