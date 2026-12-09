import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../admin/screens/notificaciones_screen.dart';
import '../auth/auth_service.dart';
import '../auth/models/usuario.dart';
import '../auth/session_manager.dart';
import '../client/screens/my_orders_screen.dart';
import '../network/api_client.dart';
import '../network/api_exception.dart';
import 'low_stock_notification_service.dart';

@pragma('vm:entry-point')
Future<void> manejarMensajePushEnSegundoPlano(RemoteMessage _) async {
  // Los mensajes con bloque `notification` se muestran nativamente por FCM.
  if (Firebase.apps.isEmpty) await Firebase.initializeApp();
}

class PushNotificationService with WidgetsBindingObserver {
  PushNotificationService._();

  static final PushNotificationService instance = PushNotificationService._();

  late final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final Set<String> _mensajesAbiertos = {};
  RemoteMessage? _pendiente;
  String? _token;
  String? _tokenRegistrado;
  bool _iniciado = false;
  bool _preparando = false;
  bool _escuchandoToken = false;
  bool _abriendo = false;

  /// Token FCM actual del dispositivo.
  String? get token => _token;

  bool get _esAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void start() {
    if (_iniciado || !_esAndroid || Firebase.apps.isEmpty) return;
    _iniciado = true;
    FirebaseMessaging.onBackgroundMessage(manejarMensajePushEnSegundoPlano);
    WidgetsBinding.instance.addObserver(this);
    AuthService.instance.addListener(_alCambiarSesion);
    AuthService.instance.addBeforeSessionClearedListener(
      _desvincularAntesDeCerrarSesion,
    );
    FirebaseMessaging.onMessageOpenedApp.listen(_recibirApertura);
    unawaited(_leerMensajeInicial());
    _alCambiarSesion();
  }

  Future<void> _leerMensajeInicial() async {
    try {
      final mensaje = await _messaging.getInitialMessage();
      if (mensaje != null) _recibirApertura(mensaje);
    } on FirebaseException catch (error) {
      debugPrint('No se pudo leer el mensaje inicial de FCM: ${error.code}');
    }
  }

  void _alCambiarSesion() {
    if (!AuthService.instance.isAuthenticated) {
      _token = null;
      _tokenRegistrado = null;
      return;
    }
    unawaited(_prepararDispositivo());
    unawaited(_abrirPendiente());
  }

  Future<void> _prepararDispositivo() async {
    if (_preparando || (_token != null && _tokenRegistrado == _token)) return;
    _preparando = true;
    final revision = AuthService.instance.revisionSesion;
    try {
      await LowStockNotificationService.instance.permitirAvisos();
      final permiso = await _messaging.getNotificationSettings();
      if (permiso.authorizationStatus != AuthorizationStatus.authorized &&
          permiso.authorizationStatus != AuthorizationStatus.provisional) {
        final token = await _messaging.getToken();
        final auth = AuthService.instance;
        if (auth.isAuthenticated && auth.revisionSesion == revision) {
          _token = token;
        }
        return;
      }
      if (!_escuchandoToken) {
        _escuchandoToken = true;
        _messaging.onTokenRefresh.listen(
          (token) {
            final auth = AuthService.instance;
            if (auth.isAuthenticated) {
              unawaited(_actualizarToken(token, auth.revisionSesion));
            }
          },
          onError: (Object error) {
            debugPrint(
              'No se pudo actualizar el token FCM: ${error.runtimeType}',
            );
          },
        );
      }
      final token = await _messaging.getToken();
      if (!AuthService.instance.isAuthenticated ||
          AuthService.instance.revisionSesion != revision) {
        return;
      }
      if (token != null) await _actualizarToken(token, revision);
    } on FirebaseException catch (error) {
      debugPrint('No se pudo preparar FCM: ${error.code}');
    } on Exception catch (error) {
      debugPrint('No se pudo preparar FCM: ${error.runtimeType}');
    } finally {
      _preparando = false;
      final auth = AuthService.instance;
      if (auth.isAuthenticated && auth.revisionSesion != revision) {
        unawaited(_prepararDispositivo());
      }
    }
  }

  Future<void> _actualizarToken(String token, int revision) async {
    final auth = AuthService.instance;
    if (token.isEmpty ||
        !auth.isAuthenticated ||
        auth.revisionSesion != revision ||
        _tokenRegistrado == token) {
      return;
    }

    final anterior = _token;
    if (anterior != null && anterior != token) {
      await _desvincularToken(anterior);
    }
    if (!auth.isAuthenticated || auth.revisionSesion != revision) return;

    _token = token;
    try {
      await ApiClient.instance.post(
        '/auth/dispositivos/fcm',
        body: {'token': token, 'plataforma': 'android'},
        exigir204Vacio: true,
      );
      if (auth.isAuthenticated && auth.revisionSesion == revision) {
        _tokenRegistrado = token;
      }
    } on ApiException catch (error) {
      debugPrint('No se pudo registrar el dispositivo FCM: ${error.code}');
    } on Exception catch (error) {
      debugPrint('No se pudo registrar el dispositivo FCM: ${error.runtimeType}');
    }
  }

  Future<void> _desvincularAntesDeCerrarSesion() async {
    final token = _token;
    _token = null;
    _tokenRegistrado = null;
    if (token != null) await _desvincularToken(token);
  }

  Future<void> _desvincularToken(String token) async {
    try {
      await ApiClient.instance.post(
        '/auth/dispositivos/fcm/desvincular',
        body: {'token': token, 'plataforma': 'android'},
        exigir204Vacio: true,
      );
    } on ApiException catch (error) {
      debugPrint('No se pudo desvincular el dispositivo FCM: ${error.code}');
    } on Exception catch (error) {
      debugPrint('No se pudo desvincular el dispositivo FCM: ${error.runtimeType}');
    }
  }

  void _recibirApertura(RemoteMessage mensaje) {
    final tipo = mensaje.data['type'];
    if (tipo is! String || !_tipoPermitido(tipo)) return;
    final eventId = mensaje.data['eventId'];
    final id = eventId is String && eventId.isNotEmpty
        ? '$tipo:$eventId'
        : mensaje.messageId;
    if (id != null && !_mensajesAbiertos.add(id)) return;
    if (_mensajesAbiertos.length > 128) {
      _mensajesAbiertos.remove(_mensajesAbiertos.first);
    }
    _pendiente = mensaje;
    unawaited(_abrirPendiente());
  }

  bool _tipoPermitido(String tipo) => const {
    'stock_minimo',
    'stock_agotado',
    'pedido_nuevo',
    'pedido_cancelado_cliente',
    'pedido_confirmado',
    'pago_verificado',
    'pago_rechazado',
    'pedido_estado',
    'pedido_preparacion',
    'pedido_listo',
    'pedido_entregado',
    'pedido_cancelado_admin',
    'pedido_cancelado',
  }.contains(tipo);

  Future<void> _abrirPendiente() async {
    final mensaje = _pendiente;
    final auth = AuthService.instance;
    if (_abriendo || mensaje == null || !auth.isAuthenticated) return;
    _abriendo = true;
    final revision = auth.revisionSesion;
    try {
      final usuario = await auth.refrescarPerfil();
      if (!auth.isAuthenticated || auth.revisionSesion != revision) return;
      final destino = _destino(mensaje.data['type'] as String, usuario);
      if (destino == null) {
        _pendiente = null;
        return;
      }
      final navigator = SessionManager.instance.navigatorKey.currentState;
      if (navigator == null) return;
      _pendiente = null;
      navigator.pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => destino),
        (_) => false,
      );
    } on ApiException {
      _pendiente = null;
      debugPrint('Se descartó el push porque no se pudo validar la sesión.');
    } on FirebaseException catch (error) {
      debugPrint('No se pudo procesar la notificación FCM: ${error.code}');
    } finally {
      _abriendo = false;
    }
  }

  Widget? _destino(String tipo, Usuario usuario) {
    final rol = usuario.userRole;
    if (tipo.startsWith('stock_')) {
      if ((rol != UserRole.admin && rol != UserRole.empleado) ||
          !usuario.puedeVer('Compras', 'Insumos')) {
        return null;
      }
      return const NotificacionesScreen();
    }
    if (tipo == 'pedido_nuevo' || tipo == 'pedido_cancelado_cliente') {
      if ((rol != UserRole.admin && rol != UserRole.empleado) ||
          !usuario.puedeVer('Ventas', 'Ventas')) {
        return null;
      }
      return const NotificacionesScreen();
    }
    if (rol != UserRole.cliente) return null;
    return const MyOrdersScreen();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_prepararDispositivo());
      unawaited(_abrirPendiente());
    }
  }
}
