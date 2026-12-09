import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../config/api_config.dart';
import '../network/api_client.dart';
import '../network/api_exception.dart';
import '../shared/validators.dart';
import 'models/usuario.dart';
import 'token_storage.dart';

export 'models/usuario.dart' show UserRole, Usuario, Permiso, RolAsignado;

typedef SolicitudCorreo = ({String correo, String id, DateTime vence});

/// Sesión activa respaldada por el backend.
///
/// Es la única fuente de verdad de identidad, rol y permisos. Conserva los
/// getters que ya usaban las pantallas (`currentName`, `currentEmail`,
/// `fromPanel`, etc.) para no romper la navegación existente.
class AuthService extends ChangeNotifier {
  AuthService._() {
    ApiClient.instance.tokenProvider = () => _token;
    ApiClient.instance.revisionProvider = () => _revisionSesion;
    ApiClient.instance.onSessionExpired = _manejarSesionExpirada;
  }

  static final AuthService instance = AuthService._();

  String? _token;
  Usuario? _usuario;
  bool _fromPanel = false;
  bool _sesionTradicional = false;
  int _revisionSesion = 0;
  int _revisionVinculoGoogle = 0;
  int _consultaPerfil = 0;
  int _ultimoPerfilAplicado = 0;
  bool _vinculoGooglePendiente = false;
  bool _cambioGoogleEnCurso = false;
  Future<void>? _inicioGoogle;
  bool _googleHabilitado = ApiConfig.googleSignInEnabled;
  Future<void> Function() _inicializarGoogle = _inicializarSdkGoogle;
  Future<String?> Function() _obtenerIdentidadGoogle = _obtenerTokenFirebase;
  final List<VoidCallback> _limpiezas = [];
  final List<Future<void> Function()> _limpiezasAntesDeSesion = [];

  /// Informa al gestor de navegación que una sesión activa terminó.
  void Function(String mensaje, {required bool confirmada})? onSesionTerminada;

  int get revisionSesion => _revisionSesion;
  bool _restauracionSuspendida = false;
  SolicitudCorreo? _solicitudCorreo;
  SolicitudCorreo? get solicitudCorreo => _solicitudCorreo;
  bool _operandoCorreo = false;

  Usuario? get usuario => _usuario;
  String? get currentEmail => _usuario?.correo;
  String? get currentName => _usuario?.nombre;

  /// Primer nombre del usuario en sesión (para saludos). Vacío sin sesión.
  String get currentFirstName {
    final nombre = (_usuario?.nombre ?? '').trim();
    if (nombre.isEmpty) return '';
    return nombre.split(RegExp(r'\s+')).first;
  }

  UserRole? get rol => _usuario?.userRole;
  bool get isAuthenticated => _usuario != null && _token != null;

  /// La tienda fue abierta desde el panel del empleado (sin cerrar sesión).
  bool get fromPanel => _fromPanel;

  void endStoreSession() => _fromPanel = false;

  /// Registra la limpieza de un estado ligado al usuario (por ejemplo, el
  /// carrito del cliente). Se ejecuta al terminar una sesión y al iniciar otra.
  void addSessionClearedListener(VoidCallback limpiar) =>
      _limpiezas.add(limpiar);

  /// Inicia desvinculaciones que necesitan el JWT antes de borrar la sesión.
  void addBeforeSessionClearedListener(Future<void> Function() limpiar) =>
      _limpiezasAntesDeSesion.add(limpiar);

  Future<void> _notificarAntesDeLimpiarSesion() async {
    for (final limpiar in _limpiezasAntesDeSesion) {
      try {
        await limpiar();
      } on Exception catch (error) {
        debugPrint('No se pudo iniciar la limpieza previa: ${error.runtimeType}');
      }
    }
  }

  void _ejecutarLimpiezas() {
    _solicitudCorreo = null;
    _operandoCorreo = false;
    for (final limpiar in _limpiezas) {
      limpiar();
    }
  }

  bool puedeVer(String modulo, String nombre, {String privilegio = 'Ver'}) {
    return _usuario?.puedeVer(modulo, nombre, privilegio: privilegio) ?? false;
  }

  static bool get admiteGoogle =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get googleDisponible => _googleHabilitado && admiteGoogle;
  bool get cambioGoogleEnCurso => _cambioGoogleEnCurso;
  bool get vinculoGooglePendiente => _vinculoGooglePendiente;

  /// Si el cambio fue aceptado, un valor anterior deja de ser utilizable.
  bool? get googleVinculado =>
      _vinculoGooglePendiente ? null : _usuario?.googleVinculado;

  static Future<void> inicializarFirebase() async {
    if (!admiteGoogle || Firebase.apps.isNotEmpty) return;

    // Android carga las opciones generadas desde google-services.json.
    await Firebase.initializeApp();
    // Descarta una identidad temporal si la app se cerró durante el flujo.
    final autenticacion = FirebaseAuth.instance;
    if (autenticacion.currentUser != null) await autenticacion.signOut();
  }

  @visibleForTesting
  void configurarGoogleParaPruebas({
    Future<void> Function()? inicializar,
    Future<String?> Function()? obtenerToken,
    bool habilitado = ApiConfig.googleSignInEnabled,
  }) {
    _inicializarGoogle = inicializar ?? _inicializarSdkGoogle;
    _obtenerIdentidadGoogle = obtenerToken ?? _obtenerTokenFirebase;
    _googleHabilitado = habilitado;
    _inicioGoogle = null;
  }

  static Future<void> _inicializarSdkGoogle() async {
    await inicializarFirebase();
    await GoogleSignIn.instance.initialize();
  }

  static Future<String> _obtenerTokenFirebase() async {
    final cuenta = await GoogleSignIn.instance.authenticate();
    final tokenGoogle = cuenta.authentication.idToken;
    if (tokenGoogle == null || tokenGoogle.isEmpty) {
      throw const ApiException(
        'Google no devolvió una credencial válida. Inténtalo de nuevo.',
      );
    }

    final autenticacion = FirebaseAuth.instance;
    final resultado = await autenticacion.signInWithCredential(
      GoogleAuthProvider.credential(idToken: tokenGoogle),
    );
    try {
      final tokenFirebase = await resultado.user?.getIdToken();
      if (tokenFirebase == null || tokenFirebase.isEmpty) {
        throw const ApiException(
          'No se pudo obtener la credencial de Google. Inténtalo de nuevo.',
        );
      }
      return tokenFirebase;
    } finally {
      await autenticacion.signOut();
    }
  }

  /// Obtiene un Firebase ID token temporal para la validación del backend.
  Future<String?> verificarIdentidadConGoogle() async {
    _exigirGoogleHabilitado();
    try {
      final inicio = _inicioGoogle ??= _inicializarGoogle();
      try {
        await inicio;
      } catch (_) {
        if (identical(_inicioGoogle, inicio)) _inicioGoogle = null;
        rethrow;
      }
      return await _obtenerIdentidadGoogle();
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;

      throw ApiException(switch (error.code) {
        GoogleSignInExceptionCode.clientConfigurationError =>
          'La configuración de Google Sign-In no está disponible. Contacta con soporte.',
        GoogleSignInExceptionCode.providerConfigurationError =>
          'Google Sign-In no está disponible en este dispositivo.',
        GoogleSignInExceptionCode.interrupted ||
        GoogleSignInExceptionCode.uiUnavailable =>
          'No se completó la selección de cuenta. Inténtalo de nuevo.',
        _ =>
          'No se pudo conectar con Google. Revisa tu conexión e inténtalo de nuevo.',
      });
    } on FirebaseAuthException catch (error) {
      throw ApiException(switch (error.code) {
        'network-request-failed' =>
          'Sin conexión. Revisa tu conexión a internet e inténtalo de nuevo.',
        'operation-not-allowed' ||
        'invalid-credential' ||
        'invalid-api-key' ||
        'app-not-authorized' =>
          'El acceso con Google no está disponible. Contacta con soporte.',
        'account-exists-with-different-credential' =>
          'Esta identidad usa otro método de acceso. Continúa con tu método habitual.',
        'user-disabled' =>
          'Esta cuenta de Google no puede usarse para acceder.',
        'too-many-requests' =>
          'Demasiados intentos. Espera e inténtalo de nuevo.',
        _ =>
          'No se pudo verificar tu identidad con Google. Inténtalo de nuevo.',
      });
    } on FirebaseException {
      throw const ApiException(
        'El acceso con Google no está disponible. Contacta con soporte.',
      );
    }
  }

  Future<Usuario?> loginConGoogle() async {
    final revision = _revisionSesion;
    final idToken = await verificarIdentidadConGoogle();
    if (idToken == null) return null;
    _exigirMismaSesion(revision);

    final api = ApiClient.instance;
    final datos = await _conErroresGoogle(
      () => api.postConFirebase('/auth/google', idToken),
    );
    final (token, usuario) = _leerRespuestaLogin(datos);

    // El JWT solo se publica y persiste después de validar el perfil.
    final datosPerfil = await _conErroresGoogle(
      () => api.getConJwtProvisional('/auth/me', token),
    );
    final perfil = _usuarioDeRespuesta(datosPerfil);
    if (perfil.id <= 0 ||
        perfil.id != usuario.id ||
        perfil.nombre.trim().isEmpty ||
        perfil.correo.trim().isEmpty) {
      throw const ApiException('No se pudo validar tu perfil de SIVPRO.');
    }
    if (perfil.userRole == null) {
      throw const ApiException('Tu cuenta no tiene un rol habilitado.');
    }
    _exigirMismaSesion(revision);
    return _guardarSesion(token, perfil, tradicional: false);
  }

  /// Devuelve false si el usuario cancela la selección de cuenta.
  Future<bool> vincularGoogle(String contrasena) =>
      _cambiarVinculoGoogle(contrasena, (revision) async {
        if (!_sesionTradicional) {
          throw const ApiException(
            'Inicia sesión con tu correo y contraseña para vincular Google.',
            code: 'SESION_TRADICIONAL_REQUERIDA',
          );
        }
        final idToken = await verificarIdentidadConGoogle();
        if (idToken == null) return false;

        _exigirMismaSesion(revision);
        await _conErroresGoogle(
          () => ApiClient.instance.post(
            '/auth/google/vincular',
            body: {'contrasena': contrasena, 'firebaseIdToken': idToken},
            soloCodigosDeSesion: true,
          ),
          vinculando: true,
        );
        _exigirMismaSesion(revision);
        _vinculoGooglePendiente = true;
        _revisionVinculoGoogle++;
        return true;
      });

  Future<void> desvincularGoogle(String contrasena) =>
      _cambiarVinculoGoogle(contrasena, (revision) async {
        await _conErroresGoogle(
          () => ApiClient.instance.post(
            '/auth/google/desvincular',
            body: {'contrasena': contrasena},
            soloCodigosDeSesion: true,
          ),
        );
        // El servidor invalida la sesión que realizó la desvinculación.
        if (_revisionSesion == revision) {
          await _invalidarSesion(
            'Desvinculaste tu cuenta de Google. Inicia sesión nuevamente.',
            confirmada: true,
          );
        }
      });

  Future<T> _cambiarVinculoGoogle<T>(
    String contrasena,
    Future<T> Function(int revision) cambiar,
  ) async {
    final revision = _confirmarSesionParaGoogle(contrasena);
    if (_cambioGoogleEnCurso) {
      throw const ApiException('Ya hay una operación con Google en curso.');
    }
    if (_vinculoGooglePendiente) {
      throw const ApiException('Actualiza el perfil antes de continuar.');
    }
    _cambioGoogleEnCurso = true;
    notifyListeners();
    try {
      return await cambiar(revision);
    } finally {
      if (_revisionSesion == revision) {
        _cambioGoogleEnCurso = false;
        notifyListeners();
      }
    }
  }

  void _exigirGoogleHabilitado() {
    if (!googleDisponible) {
      throw const ApiException(
        'El acceso con Google no está disponible. Inicia sesión con tu correo y contraseña.',
        code: 'GOOGLE_SIGN_IN_DESHABILITADO',
      );
    }
  }

  int _confirmarSesionParaGoogle(String contrasena) {
    _exigirGoogleHabilitado();
    if (!isAuthenticated) {
      throw const ApiException('Inicia sesión nuevamente para continuar.');
    }
    if (contrasena.isEmpty) {
      throw const ApiException('Ingresa tu contraseña actual para continuar.');
    }
    return _revisionSesion;
  }

  void _exigirMismaSesion(int revision) {
    if (revision != _revisionSesion) {
      throw ApiException.sesionCambiada;
    }
  }

  Future<T> _conErroresGoogle<T>(
    Future<T> Function() solicitar, {
    bool vinculando = false,
  }) async {
    try {
      return await solicitar();
    } on ApiException catch (error) {
      final statusCode = error.statusCode;
      if (statusCode == null) rethrow;
      final mensaje = switch (error.code) {
        'GOOGLE_TOKEN_INVALIDO' || 'GOOGLE_TOKEN_REVOCADO' =>
          'Tu credencial de Google ya no es válida. Vuelve a seleccionar tu cuenta.',
        'GOOGLE_TOKEN_EXPIRADO' || 'GOOGLE_AUTENTICACION_REQUERIDA' =>
          'Vuelve a autenticarte con Google para continuar.',
        'ACCESO_GOOGLE_NO_HABILITADO' =>
          vinculando
              ? 'Usa una cuenta de Google con el mismo correo verificado de SIVPRO.'
              : 'Esta cuenta no tiene acceso con Google. Inicia sesión con tu correo y contraseña y vincula Google cuando la opción esté disponible.',
        'GOOGLE_SIGN_IN_DESHABILITADO' =>
          'El acceso con Google no está disponible. Inicia sesión con tu correo y contraseña.',
        'GOOGLE_VINCULO_EN_CONFLICTO' =>
          'No se pudo vincular esta cuenta de Google. Revisa la cuenta seleccionada.',
        'CONFIRMACION_LOCAL_RECHAZADA' =>
          'No se pudo confirmar tu cuenta. Revisa tu contraseña actual.',
        'CONFIRMACION_GOOGLE_INVALIDA' =>
          'No se pudieron validar los datos de confirmación. Inténtalo de nuevo.',
        'SESION_TRADICIONAL_REQUERIDA' =>
          'Inicia sesión con tu correo y contraseña para vincular Google.',
        'DEMASIADOS_INTENTOS' =>
          'Demasiados intentos. Espera unos minutos e inténtalo de nuevo.',
        'FIREBASE_NO_DISPONIBLE' || 'AUTENTICACION_NO_DISPONIBLE' =>
          'La autenticación con Google no está disponible en este momento. Inténtalo más tarde.',
        _ when error.hasSessionCode => ApiException.sessionMessageFor(
          error.code,
        ),
        _ when statusCode == 429 =>
          'Demasiados intentos. Espera unos minutos e inténtalo de nuevo.',
        _ =>
          'No se pudo completar la operación con Google. Inténtalo de nuevo.',
      };
      throw ApiException(mensaje, statusCode: statusCode, code: error.code);
    }
  }

  Future<Usuario> login(String correo, String contrasena) async {
    final revision = _revisionSesion;
    final data = await ApiClient.instance.post(
      '/auth/login',
      auth: false,
      body: {'correo': correo.trim(), 'contrasena': contrasena},
    );
    _exigirMismaSesion(revision);
    final (token, usuario) = _leerRespuestaLogin(data);
    return _guardarSesion(token, usuario, tradicional: true);
  }

  (String, Usuario) _leerRespuestaLogin(dynamic data) {
    if (data is! Map<String, dynamic>) {
      throw const ApiException('Respuesta inesperada del servidor.');
    }
    final token = data['token'];
    final usuarioJson = data['usuario'];
    if (token is! String ||
        token.trim().isEmpty ||
        usuarioJson is! Map<String, dynamic>) {
      throw const ApiException('Respuesta inesperada del servidor.');
    }
    return (token, Usuario.fromJson(usuarioJson));
  }

  Future<Usuario> _guardarSesion(
    String token,
    Usuario usuario, {
    required bool tradicional,
  }) async {
    if (isAuthenticated) await _notificarAntesDeLimpiarSesion();
    final revision = ++_revisionSesion;
    _ejecutarLimpiezas();
    _token = token;
    _usuario = usuario;
    _fromPanel = false;
    _sesionTradicional = tradicional;
    _vinculoGooglePendiente = false;
    _cambioGoogleEnCurso = false;
    _restauracionSuspendida = true;
    final persistencia = TokenStorage.instance.write(token);
    notifyListeners();
    try {
      await persistencia;
      if (_revisionSesion == revision) _restauracionSuspendida = false;
    } catch (_) {
      // La sesión actual puede seguir en memoria.
    }
    _exigirMismaSesion(revision);
    return usuario;
  }

  /// Intenta reabrir la sesión guardada.
  ///
  /// Devuelve `false` cuando no hay token o el backend lo rechazó. Si falla la
  /// red lanza [ApiException] para que el arranque ofrezca reintentar.
  Future<bool> restoreSession() async {
    if (isAuthenticated) return true;
    if (_restauracionSuspendida) return false;
    final revision = _revisionSesion;
    final String? token;
    try {
      token = await TokenStorage.instance.read();
    } catch (_) {
      return false;
    }
    if (token == null || token.isEmpty || revision != _revisionSesion) {
      return false;
    }

    try {
      final data = await ApiClient.instance.getConJwtProvisional(
        '/auth/me',
        token,
      );
      if (revision != _revisionSesion) return false;
      final usuario = _usuarioDeRespuesta(data);
      _revisionSesion++;
      _usuario = usuario;
      _token = token;
      _sesionTradicional = _tieneOrigenTradicional(token);
      _vinculoGooglePendiente = false;
      notifyListeners();
      return true;
    } on ApiException catch (error) {
      if (revision != _revisionSesion) return false;
      if (error.statusCode == 401 || error.statusCode == 403) {
        await _limpiarSesion();
        return false;
      }
      rethrow;
    }
  }

  /// El backend ya validó el JWT con /me. El origen solo permite evitar
  /// mostrar el selector cuando ese JWT no sirve para vincular Google.
  bool _tieneOrigenTradicional(String token) {
    final partes = token.split('.');
    if (partes.length != 3) return false;
    try {
      final contenido = utf8.decode(
        base64Url.decode(base64Url.normalize(partes[1])),
      );
      final datos = jsonDecode(contenido);
      // El backend considera de contraseña los JWT antiguos sin origen.
      return datos is Map<String, dynamic> &&
          (datos['origen'] == null || datos['origen'] == 'contrasena');
    } on FormatException {
      return false;
    }
  }

  Future<Usuario> actualizarTelefono(String telefono) async {
    final revision = _revisionSesion;
    final data = await ApiClient.instance.put(
      '/auth/perfil',
      body: {'telefono': telefono.trim()},
    );
    _exigirMismaSesion(revision);
    final usuario = _usuarioDeRespuesta(data);
    _ultimoPerfilAplicado = _consultaPerfil;
    _usuario = usuario;
    notifyListeners();
    return usuario;
  }

  Future<SolicitudCorreo> solicitarCambioCorreo(
    String correo,
    String contrasena,
  ) async {
    final revision = _revisionSesion;
    if (!isAuthenticated) throw ApiException.sesionCambiada;
    final destino = correo.trim().toLowerCase();
    final error = emailValidator(destino) ?? loginPasswordValidator(contrasena);
    if (error != null) throw ApiException(error);
    if (_operandoCorreo) {
      throw const ApiException('Hay una solicitud en curso.');
    }
    _operandoCorreo = true;
    final momentoSolicitud = DateTime.now();
    try {
      final data = await ApiClient.instance.post(
        '/auth/perfil/correo/solicitar',
        body: {'correo': destino, 'contrasena': contrasena},
        exigirEstado: 202,
      );
      _exigirMismaSesion(revision);
      final id = data is Map<String, dynamic> ? data['solicitud'] : null;
      final minutos = data is Map<String, dynamic>
          ? data['minutos_vigencia']
          : null;
      if (id is! String ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(id) ||
          minutos is! int ||
          minutos <= 0 ||
          minutos > 1440) {
        throw const ApiException(
          'El servidor no confirmó el envío del código.',
        );
      }
      final solicitud = (
        correo: destino,
        id: id,
        vence: momentoSolicitud.add(Duration(minutes: minutos)),
      );
      _solicitudCorreo = solicitud;
      notifyListeners();
      return solicitud;
    } on ApiException catch (error) {
      if (_revisionSesion == revision &&
          error.code == 'CAMBIO_CORREO_ENVIO_FALLIDO') {
        _solicitudCorreo = null;
        notifyListeners();
      }
      rethrow;
    } finally {
      if (_revisionSesion == revision) _operandoCorreo = false;
    }
  }

  Future<void> confirmarCambioCorreo(
    SolicitudCorreo solicitud,
    String codigo,
  ) async {
    final revision = _revisionSesion;
    if (!isAuthenticated) throw ApiException.sesionCambiada;
    if (solicitud != _solicitudCorreo || !RegExp(r'^\d{6}$').hasMatch(codigo)) {
      throw const ApiException('Revisa el código o solicita uno nuevo.');
    }
    if (_operandoCorreo) {
      throw const ApiException('Hay una solicitud en curso.');
    }
    _operandoCorreo = true;
    try {
      await ApiClient.instance.post(
        '/auth/perfil/correo/confirmar',
        body: {'solicitud': solicitud.id, 'codigo': codigo},
        exigir204Vacio: true,
      );
      if (_revisionSesion == revision) {
        await _invalidarSesion(
          'Correo actualizado. Inicia sesión con tu nuevo correo.',
          confirmada: true,
        );
      }
    } finally {
      if (_revisionSesion == revision) _operandoCorreo = false;
    }
  }

  /// Refresca el usuario de la sesión con `GET /auth/me`.
  Future<Usuario> refrescarPerfil() async {
    final sesion = _revisionSesion;
    final vinculo = _revisionVinculoGoogle;
    final consulta = ++_consultaPerfil;
    final dynamic data;
    try {
      data = await ApiClient.instance.get('/auth/me');
    } on ApiException catch (error) {
      if ((error.statusCode ?? 0) < 500) rethrow;
      throw ApiException(
        'No se pudo actualizar el perfil. Inténtalo de nuevo.',
        statusCode: error.statusCode,
        code: error.code,
      );
    }
    _exigirMismaSesion(sesion);
    // Una respuesta tardía no puede restituir permisos ni un vínculo anterior.
    if (_revisionVinculoGoogle != vinculo ||
        consulta <= _ultimoPerfilAplicado) {
      return _usuario!;
    }
    final usuario = _usuarioDeRespuesta(data);
    _ultimoPerfilAplicado = consulta;
    if (_vinculoGooglePendiente && usuario.googleVinculado == true) {
      _vinculoGooglePendiente = false;
      _revisionVinculoGoogle++;
    }
    _usuario = usuario;
    notifyListeners();
    return usuario;
  }

  /// Pide un código de recuperación. No lleva token: el usuario no está
  /// autenticado. Devuelve el mensaje genérico del backend.
  Future<String> solicitarCodigoRecuperacion(String correo) async {
    final data = await ApiClient.instance.post(
      '/auth/recuperar/solicitar',
      auth: false,
      body: {'correo': correo.trim()},
    );
    return _mensajeDeRespuesta(
      data,
      'Si el correo está registrado, enviamos un código de verificación.',
    );
  }

  /// Verifica el código de 6 dígitos contra el backend. No lleva token.
  Future<void> verificarCodigoRecuperacion(String correo, String codigo) async {
    final data = await ApiClient.instance.post(
      '/auth/recuperar/verificar',
      auth: false,
      body: {'correo': correo.trim(), 'codigo': codigo},
    );
    if (data is Map<String, dynamic> && data['valido'] == false) {
      throw ApiException(
        _mensajeDeRespuesta(
          data,
          'El código no es válido o venció. Solicita uno nuevo.',
        ),
      );
    }
  }

  /// Aplica la contraseña nueva con el código ya verificado. No lleva token.
  Future<String> restablecerContrasena(
    String correo,
    String codigo,
    String contrasena,
  ) async {
    final data = await ApiClient.instance.post(
      '/auth/recuperar/restablecer',
      auth: false,
      body: {
        'correo': correo.trim(),
        'codigo': codigo,
        'contrasena': contrasena,
      },
    );
    return _mensajeDeRespuesta(
      data,
      'Tu contraseña fue actualizada correctamente.',
    );
  }

  /// Crea una cuenta de Cliente con `POST /auth/register`, enviando solo los
  /// seis campos que acepta el backend. La cuenta queda pendiente de
  /// confirmar el correo: no inicia sesión ni guarda token.
  Future<({String correo, bool correoEnviado})> registrar({
    required String tipoDocumento,
    required String numeroDocumento,
    required String nombre,
    required String correo,
    required String telefono,
    required String contrasena,
  }) async {
    final correoLimpio = correo.trim().toLowerCase();
    final data = await ApiClient.instance.post(
      '/auth/register',
      auth: false,
      body: {
        'tipoDocumento': tipoDocumento,
        'numeroDocumento': numeroDocumento.trim(),
        'nombre': nombre.trim(),
        'correo': correoLimpio,
        'telefono': telefono.replaceAll(RegExp(r'\s+'), ''),
        'contrasena': contrasena,
      },
    );
    return (
      correo: correoLimpio,
      correoEnviado:
          data is! Map<String, dynamic> || data['correoEnviado'] != false,
    );
  }

  /// Pide otro correo de confirmación para una cuenta pendiente. No lleva
  /// token; el backend responde igual exista o no la cuenta.
  Future<String> reenviarVerificacion(String correo) async {
    final data = await ApiClient.instance.post(
      '/auth/verificacion/reenviar',
      auth: false,
      body: {'correo': correo.trim()},
    );
    return _mensajeDeRespuesta(
      data,
      'Si tu cuenta está pendiente, te enviamos un nuevo correo de confirmación.',
    );
  }

  Usuario _usuarioDeRespuesta(dynamic data) {
    dynamic json = data;
    if (data is Map<String, dynamic> &&
        data['usuario'] is Map<String, dynamic>) {
      json = data['usuario'];
    }
    if (json is! Map<String, dynamic>) {
      throw const ApiException('Respuesta inesperada del servidor.');
    }
    return Usuario.fromJson(json);
  }

  String _mensajeDeRespuesta(dynamic data, String porDefecto) {
    if (data is Map<String, dynamic>) {
      final mensaje = data['mensaje'];
      if (mensaje is String && mensaje.trim().isNotEmpty) return mensaje;
    }
    return porDefecto;
  }

  Future<void> logout() => _limpiarSesion();

  /// Invalida todos los JWT de la cuenta mediante confirmación del titular.
  Future<void> revocarSesiones(String contrasena) async {
    final revision = _revisionSesion;
    if (!isAuthenticated || contrasena.isEmpty) {
      throw const ApiException('Ingresa tu contraseña actual para continuar.');
    }
    await ApiClient.instance.post(
      '/auth/sesiones/revocar',
      body: {'contrasena': contrasena},
      exigir204Vacio: true,
    );
    if (_revisionSesion == revision) {
      await _invalidarSesion(
        'Cerraste todas las sesiones de tu cuenta.',
        confirmada: true,
      );
    }
  }

  /// Cierre de sesión local: no existe endpoint de logout en el backend.
  ///
  /// Limpia primero la memoria (usuario y permisos) y siempre notifica, aunque
  /// falle el borrado del token, para que la app pueda volver al login.
  Future<void> _limpiarSesion() async {
    if (isAuthenticated) await _notificarAntesDeLimpiarSesion();
    final revision = ++_revisionSesion;
    _token = null;
    _usuario = null;
    _fromPanel = false;
    _sesionTradicional = false;
    _vinculoGooglePendiente = false;
    _cambioGoogleEnCurso = false;
    _restauracionSuspendida = true;
    final borrado = TokenStorage.instance.delete();
    _ejecutarLimpiezas();
    notifyListeners();
    try {
      await borrado;
      if (_revisionSesion == revision) _restauracionSuspendida = false;
    } catch (_) {
      // El bloqueo de restauración sigue activo si falla el borrado.
    }
  }

  Future<void> _manejarSesionExpirada(ApiException error) {
    // Con código de sesión conocido se muestra el texto del backend; un 401
    // sin código (p. ej. "Token no proporcionado.") usa el mensaje genérico.
    final mensaje = error.hasSessionCode && error.message.isNotEmpty
        ? error.message
        : ApiException.sessionMessageFor(error.code);
    return _invalidarSesion(mensaje);
  }

  Future<void> _invalidarSesion(
    String mensaje, {
    bool confirmada = false,
  }) async {
    if (_usuario == null) return;
    final revisionCierre = _revisionSesion + 1;
    await _limpiarSesion();
    if (_revisionSesion == revisionCierre) {
      onSesionTerminada?.call(mensaje, confirmada: confirmada);
    }
  }
}
