import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../admin/screens/purchases_screen.dart' show adminHomeScreen;
import '../client/screens/home_screen.dart';
import '../config/api_config.dart';
import '../network/api_client.dart';
import '../network/api_exception.dart';
import '../shared/mensaje_app.dart';
import '../shared/tiempo_real.dart';
import 'auth_service.dart';
import 'login_screen.dart';

/// Cierra la sesión tras 15 minutos sin actividad y reacciona cuando el
/// backend invalida el token.
class SessionManager with WidgetsBindingObserver {
  SessionManager._();

  static final SessionManager instance = SessionManager._();

  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  Timer? _timer;
  Timer? _timerPermisos;
  StreamSubscription<CambioTiempoReal>? _suscripcionPermisos;
  int? _revisionConsultada;
  Usuario? _perfilAnterior;
  DateTime? _ultimaActividad;
  bool _iniciado = false;
  bool _sesionActiva = false;

  void start() {
    if (_iniciado) return;
    _iniciado = true;
    AuthService.instance.onSesionTerminada = _sesionTerminada;
    ApiClient.instance.onAccessDenied = () => unawaited(_validarAcceso());
    AuthService.instance.addListener(_alCambiarSesion);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addObserver(TiempoReal.instance);
    _suscripcionPermisos ??= TiempoReal.instance.cambios.listen((cambio) {
      if (cambio.recurso == 'permisos') unawaited(_validarAcceso());
    });
    AuthService.instance.addSessionClearedListener(_alCerrarSesion);
    _alCambiarSesion();
  }

  /// Las pantallas raíz llaman a este método en cada toque.
  void registerActivity() {
    if (!AuthService.instance.isAuthenticated) return;
    _ultimaActividad = DateTime.now();
    _reiniciarTemporizador();
  }

  void _alCambiarSesion() {
    final auth = AuthService.instance;
    if (!auth.isAuthenticated) return;
    final perfil = auth.usuario!;
    final anterior = _perfilAnterior;
    _perfilAnterior = perfil;
    if (_sesionActiva) {
      if (anterior != null && _perdioAcceso(anterior, perfil)) {
        _volverAlInicio(perfil.userRole);
        _programarPermisos();
      }
      return;
    }
    _sesionActiva = true;
    _programarPermisos();
    TiempoReal.instance.iniciarSesion();
    _ultimaActividad = DateTime.now();
    _reiniciarTemporizador();
  }

  void _alCerrarSesion() {
    _sesionActiva = false;
    TiempoReal.instance.cerrarSesion();
    _perfilAnterior = null;
    _timerPermisos?.cancel();
    _timerPermisos = null;
    messengerKey.currentState?.clearSnackBars();
    messengerKey.currentState?.removeCurrentSnackBar();
    _timer?.cancel();
    _ultimaActividad = null;
  }

  bool _perdioAcceso(Usuario anterior, Usuario actual) =>
      anterior.userRole != actual.userRole ||
      (anterior.esSuperAdmin && !actual.esSuperAdmin) ||
      anterior.permisos.any(
        (permiso) => permiso.privilegios.any(
          (privilegio) => !actual.puedeVer(
            permiso.modulo,
            permiso.nombre,
            privilegio: privilegio,
          ),
        ),
      );

  void _volverAlInicio(UserRole? rol) {
    final inicio = switch (rol) {
      UserRole.admin || UserRole.empleado => adminHomeScreen(),
      UserRole.cliente => const HomeScreen(),
      null => const LoginScreen(),
    };
    messengerKey.currentState?.clearSnackBars();
    messengerKey.currentState?.removeCurrentSnackBar();
    navigatorKey.currentState?.pushAndRemoveUntil(
      PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => inicio,
      ),
      (_) => false,
    );
  }

  void _programarPermisos() {
    _timerPermisos?.cancel();
    _timerPermisos = null;
    final auth = AuthService.instance;
    if (!auth.isAuthenticated || auth.rol == UserRole.cliente) return;
    _timerPermisos = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_validarAcceso()),
    );
  }

  Future<void> _validarAcceso() async {
    final auth = AuthService.instance;
    final revision = auth.revisionSesion;
    if (!auth.isAuthenticated ||
        auth.rol == UserRole.cliente ||
        _revisionConsultada == revision) {
      return;
    }
    _revisionConsultada = revision;
    try {
      await auth.refrescarPerfil();
    } on ApiException catch (error) {
      if (error.statusCode == 403 && auth.revisionSesion == revision) {
        final cierre = auth.logout();
        _irAlLogin(error.message);
        await cierre;
      }
    } finally {
      if (_revisionConsultada == revision) _revisionConsultada = null;
    }
  }

  void _reiniciarTemporizador() {
    _timer?.cancel();
    _timer = Timer(ApiConfig.inactivityTimeout, _cerrarPorInactividad);
  }

  Future<void> _cerrarPorInactividad() async {
    if (!AuthService.instance.isAuthenticated) return;
    // El cliente no se desconecta por inactividad: su sesión dura lo que el token.
    if (AuthService.instance.rol == UserRole.cliente) return;
    final auth = AuthService.instance;
    final revisionCierre = auth.revisionSesion + 1;
    await auth.logout();
    if (auth.revisionSesion == revisionCierre) {
      _irAlLogin(
        'Tu sesión se cerró por inactividad. Inicia sesión nuevamente.',
      );
    }
  }

  void _sesionTerminada(String mensaje, {required bool confirmada}) {
    _timer?.cancel();
    _irAlLogin(
      mensaje,
      tipo: confirmada ? TipoMensaje.exito : TipoMensaje.error,
    );
  }

  void _irAlLogin(String mensaje, {TipoMensaje tipo = TipoMensaje.error}) {
    final navigator = navigatorKey.currentState;
    if (navigator == null) return;

    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      messengerKey.currentState?.mostrarMensaje(
        mensaje,
        tipo: tipo,
        sobreBarraPanel: false,
      );
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!AuthService.instance.isAuthenticated) return;

    if (state == AppLifecycleState.resumed) {
      final ultima = _ultimaActividad;
      if (ultima != null &&
          DateTime.now().difference(ultima) >= ApiConfig.inactivityTimeout) {
        _cerrarPorInactividad();
      } else {
        _reiniciarTemporizador();
        _programarPermisos();
        unawaited(_validarAcceso());
      }
      return;
    }

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _timerPermisos?.cancel();
      _timerPermisos = null;
      _timer?.cancel();
    }
  }
}
