import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../config/api_config.dart';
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
  DateTime? _ultimaActividad;
  bool _iniciado = false;
  bool _sesionActiva = false;

  void start() {
    if (_iniciado) return;
    _iniciado = true;
    AuthService.instance.onSesionTerminada = _sesionTerminada;
    AuthService.instance.addListener(_alCambiarSesion);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addObserver(TiempoReal.instance);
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
    if (_sesionActiva || !AuthService.instance.isAuthenticated) return;
    _sesionActiva = true;
    TiempoReal.instance.iniciarSesion();
    _ultimaActividad = DateTime.now();
    _reiniciarTemporizador();
  }

  void _alCerrarSesion() {
    _sesionActiva = false;
    TiempoReal.instance.cerrarSesion();
    _timer?.cancel();
    _ultimaActividad = null;
  }

  void _reiniciarTemporizador() {
    _timer?.cancel();
    _timer = Timer(ApiConfig.inactivityTimeout, _cerrarPorInactividad);
  }

  Future<void> _cerrarPorInactividad() async {
    if (!AuthService.instance.isAuthenticated) return;
    // El cliente no se desconecta por inactividad: su sesión dura lo que el token.
    if (AuthService.instance.rol == UserRole.cliente) return;
    await AuthService.instance.logout();
    _irAlLogin('Tu sesión se cerró por inactividad. Inicia sesión nuevamente.');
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
      }
      return;
    }

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _timer?.cancel();
    }
  }
}
