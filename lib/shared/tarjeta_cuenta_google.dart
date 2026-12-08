import 'dart:async';

import 'package:flutter/services.dart';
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
    this.integrada = false,
    this.sobreBarraPanel = true,
  });

  final bool bloqueada;
  final double radio;

  /// Integra el contenido en una tarjeta de preferencias del personal.
  final bool integrada;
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

      const fondoLogo = Color(0xFFFCE5E3);
      final logo = Image.asset(
        'assets/img/google_g.png',
        width: widget.integrada ? 21 : 24,
        height: widget.integrada ? 21 : 24,
        excludeFromSemantics: true,
      );
      final resumen = Row(
        crossAxisAlignment: widget.integrada
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          if (widget.integrada)
            CircleAvatar(
              radius: 17,
              backgroundColor: p.rojoSuave(fondoLogo),
              child: logo,
            )
          else
            Padding(padding: const EdgeInsets.only(top: 3), child: logo),
          SizedBox(width: widget.integrada ? 10 : 12),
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
      );
      final textoAccion = widget.integrada
          ? switch (vinculado) {
              true => 'Desvincular',
              false => 'Vincular',
              null => accion,
            }
          : accion;
      final boton = TextButton(
        onPressed: !_puedeActuar
            ? null
            : vinculado == null
            ? _actualizarDesdeTarjeta
            : () => _gestionarVinculo(desvincular: vinculado),
        style: TextButton.styleFrom(
          foregroundColor: p.rojo(
            widget.integrada ? const Color(0xFFC32828) : AppColors.red,
          ),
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
            : Text(textoAccion, textAlign: TextAlign.end),
      );
      final ayuda = Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          detalle ?? '',
          style: GoogleFonts.poppins(
            color: p.secundario(AppColors.muted),
            fontSize: 12,
          ),
        ),
      );
      if (widget.integrada) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Divider(height: 1, color: p.borde(const Color(0xFFF0E5E1))),
            const SizedBox(height: 5),
            LayoutBuilder(
              builder: (context, constraints) {
                final escala = MediaQuery.textScalerOf(context).scale(14) / 14;
                if (vinculado != null && constraints.maxWidth >= 260 * escala) {
                  return Row(
                    children: [
                      Expanded(child: resumen),
                      boton,
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    resumen,
                    if (vinculado == null) ayuda,
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: boton,
                    ),
                  ],
                );
              },
            ),
          ],
        );
      }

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
                resumen,
                if (detalle != null) ayuda,
                Align(alignment: AlignmentDirectional.centerEnd, child: boton),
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

/// Acción compartida por los perfiles para retomar la verificación pendiente.
class CorreoPendientePerfil extends StatelessWidget {
  const CorreoPendientePerfil({super.key, required this.bloqueado});
  final bool bloqueado;

  @override
  Widget build(BuildContext context) {
    final auth = AuthService.instance;
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        final solicitud = auth.solicitudCorreo;
        if (solicitud == null) return const SizedBox.shrink();
        return TextButton(
          onPressed: bloqueado
              ? null
              : () => mostrarCambioCorreo(context, solicitud.correo),
          child: const Text('Verificar correo pendiente'),
        );
      },
    );
  }
}

Future<void> mostrarCambioCorreo(BuildContext context, String correo) async {
  final auth = AuthService.instance;
  final revision = auth.revisionSesion;
  final destino = correo.trim().toLowerCase();
  final actual = auth.solicitudCorreo;
  if (actual?.correo != destino) {
    final contrasena = await _pedirClaveCorreo(context, reenviar: false);
    if (!context.mounted ||
        contrasena == null ||
        auth.revisionSesion != revision) {
      return;
    }
    await auth.solicitarCambioCorreo(destino, contrasena);
  }
  if (!context.mounted || auth.revisionSesion != revision) return;
  final solicitud = auth.solicitudCorreo;
  if (solicitud == null) return;
  final tema = Theme.of(context);
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => Theme(
      data: tema,
      child: _DialogoCodigoCorreo(solicitud: solicitud),
    ),
  );
}

Future<String?> _pedirClaveCorreo(
  BuildContext context, {
  required bool reenviar,
}) {
  final tema = Theme.of(context);
  return showDialog<String>(
    context: context,
    builder: (_) => Theme(
      data: tema,
      child: _DialogoContrasena(
        titulo: reenviar ? 'Reenviar código' : 'Cambiar correo electrónico',
        mensaje:
            'Confirma tu contraseña actual para enviar un código al nuevo correo.',
        accion: 'Enviar código',
      ),
    ),
  );
}

class _DialogoCodigoCorreo extends StatefulWidget {
  const _DialogoCodigoCorreo({required this.solicitud});
  final SolicitudCorreo solicitud;

  @override
  State<_DialogoCodigoCorreo> createState() => _DialogoCodigoCorreoState();
}

class _DialogoCodigoCorreoState extends State<_DialogoCodigoCorreo> {
  final _auth = AuthService.instance;
  late final int _revision = _auth.revisionSesion;
  late SolicitudCorreo _solicitud = widget.solicitud;
  final _formulario = GlobalKey<FormState>();
  final _codigo = TextEditingController();
  Timer? _temporizador;
  bool _ocupado = false;
  bool _reenviar = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _auth.addListener(_alCambiarSesion);
    _programarVencimiento();
  }

  void _programarVencimiento() {
    _temporizador?.cancel();
    final restante = _solicitud.vence.difference(DateTime.now());
    _reenviar = restante <= Duration.zero;
    if (!_reenviar) {
      _temporizador = Timer(restante, () => setState(() => _reenviar = true));
    }
  }

  void _alCambiarSesion() {
    if (_auth.revisionSesion == _revision) return;
    _codigo.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.isCurrentOf(context) == true) {
        Navigator.of(context).pop();
      }
    });
  }

  @override
  void dispose() {
    _auth.removeListener(_alCambiarSesion);
    _temporizador?.cancel();
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _confirmar() async {
    if (_ocupado ||
        _reenviar ||
        _auth.revisionSesion != _revision ||
        !_formulario.currentState!.validate()) {
      return;
    }
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      await _auth.confirmarCambioCorreo(_solicitud, _codigo.text);
    } on ApiException catch (error) {
      if (!mounted || _auth.revisionSesion != _revision) return;
      setState(() {
        _error = error.message;
        _reenviar =
            error.code == 'CAMBIO_CORREO_INTENTOS_AGOTADOS' || _reenviar;
      });
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _reenviarCodigo() async {
    if (_ocupado || _auth.revisionSesion != _revision) return;
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final contrasena = await _pedirClaveCorreo(context, reenviar: true);
      if (!mounted || contrasena == null || _auth.revisionSesion != _revision) {
        return;
      }
      final nueva = await _auth.solicitarCambioCorreo(
        _solicitud.correo,
        contrasena,
      );
      if (!mounted) return;
      setState(() {
        _solicitud = nueva;
        _codigo.clear();
        _programarVencimiento();
      });
    } on ApiException catch (error) {
      if (!mounted || _auth.revisionSesion != _revision) return;
      setState(() {
        _error = error.message;
        if (error.code == 'CAMBIO_CORREO_ENVIO_FALLIDO') _reenviar = true;
      });
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Verificar correo'),
    backgroundColor: context.pal.tarjeta(Colors.white),
    scrollable: true,
    content: Form(
      key: _formulario,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cambio pendiente a ${_solicitud.correo}. El correo actual sigue activo.',
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _codigo,
            enabled: !_ocupado && !_reenviar,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            decoration: const InputDecoration(
              labelText: 'Código de verificación',
            ),
            validator: (valor) =>
                valor?.length == 6 ? null : 'Ingresa los seis dígitos.',
            onFieldSubmitted: (_) => _confirmar(),
          ),
          if (_error != null || _reenviar)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error ?? 'El código venció. Solicita uno nuevo.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _ocupado ? null : () => Navigator.of(context).pop(),
        child: const Text('Más tarde'),
      ),
      TextButton(
        onPressed: _ocupado ? null : _reenviarCodigo,
        child: const Text('Reenviar código'),
      ),
      FilledButton(
        onPressed: _ocupado || _reenviar ? null : _confirmar,
        child: const Text('Confirmar correo'),
      ),
    ],
  );
}
