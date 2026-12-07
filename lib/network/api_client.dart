import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show kDebugMode, kReleaseMode, visibleForTesting;
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import 'api_exception.dart';

typedef TokenProvider = String? Function();
typedef SessionExpiredHandler = Future<void> Function(ApiException error);

/// Cliente HTTP único de la app.
///
/// Agrega el token Bearer, traduce los errores del backend a [ApiException]
/// y avisa cuando una petición autenticada pierde la sesión.
class ApiClient {
  ApiClient._();

  static final ApiClient instance = ApiClient._();

  http.Client _client = http.Client();

  /// Permite a las pruebas responder sin llamar al backend real.
  @visibleForTesting
  set clienteHttp(http.Client cliente) => _client = cliente;

  TokenProvider? tokenProvider;
  int Function()? revisionProvider;
  int? get revisionSesion => revisionProvider?.call();

  void comprobarSesion(int? revision) {
    if (revision != revisionSesion) throw ApiException.sesionCambiada;
  }

  SessionExpiredHandler? onSessionExpired;
  void Function()? onAccessDenied;

  /// Abre un GET SSE con el cliente dedicado que controla la conexión.
  Future<http.StreamedResponse> getEnFlujo(String path, http.Client cliente) {
    final uri = _rutaApi(path);
    final headers = _cabeceras('text/event-stream');
    _agregarToken(headers, true);
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers.addAll(headers);
    return cliente.send(request);
  }

  Future<dynamic> get(String path, {bool auth = true}) {
    return _send('GET', path, auth: auth);
  }

  Future<dynamic> post(
    String path, {
    Object? body,
    bool auth = true,
    bool soloCodigosDeSesion = false,
    bool exigir204Vacio = false,
    int? exigirEstado,
    String? claveIdempotencia,
  }) {
    return _send(
      'POST',
      path,
      body: body,
      auth: auth,
      soloCodigosDeSesion: soloCodigosDeSesion,
      exigir204Vacio: exigir204Vacio,
      exigirEstado: exigirEstado,
      claveIdempotencia: claveIdempotencia,
    );
  }

  Future<dynamic> postConFirebase(String path, String firebaseIdToken) {
    return _send('POST', path, auth: false, bearerExplicito: firebaseIdToken);
  }

  /// Valida el JWT recién emitido antes de incorporarlo a la sesión activa.
  Future<dynamic> getConJwtProvisional(String path, String tokenSivpro) {
    return _send('GET', path, auth: false, bearerExplicito: tokenSivpro);
  }

  Future<dynamic> put(String path, {Object? body, bool auth = true}) {
    return _send('PUT', path, body: body, auth: auth);
  }

  Future<dynamic> patch(String path, {Object? body, bool auth = true}) {
    return _send('PATCH', path, body: body, auth: auth);
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Object? body,
    bool auth = true,
    String? bearerExplicito,
    bool soloCodigosDeSesion = false,
    bool exigir204Vacio = false,
    int? exigirEstado,
    String? claveIdempotencia,
  }) async {
    final protegerSesion = auth || bearerExplicito != null;
    final revision = revisionSesion;
    final uri = _rutaApi(path);
    final headers = _cabeceras('application/json');
    if (claveIdempotencia != null) {
      headers['Idempotency-Key'] = claveIdempotencia;
    }
    if (body != null) {
      headers['Content-Type'] = 'application/json';
    }

    final tokenSesion = _agregarToken(headers, auth);
    if (bearerExplicito != null) {
      headers['Authorization'] = 'Bearer $bearerExplicito';
    }
    final request = http.Request(method, uri)
      ..followRedirects = false
      ..headers.addAll(headers);
    if (body != null) {
      request.body = jsonEncode(body);
    }
    return _enviar(
      request,
      path,
      tokenSesion,
      ApiConfig.timeout,
      protegerSesion: protegerSesion,
      revision: revision,
      soloCodigosDeSesion: soloCodigosDeSesion,
      exigir204Vacio: exigir204Vacio,
      exigirEstado: exigirEstado,
    );
  }

  /// Sube un archivo como `multipart/form-data` (siempre con token). El
  /// [tipoContenido] del archivo debe ser el real: el backend lo compara con
  /// los primeros bytes.
  Future<dynamic> postMultipart(
    String path, {
    required Map<String, String> campos,
    required String campoArchivo,
    required List<int> bytes,
    required String nombreArchivo,
    required String tipoContenido,
  }) {
    final revision = revisionSesion;
    final uri = _rutaApi(path);
    final limite = 'sivpro-${DateTime.now().microsecondsSinceEpoch}';
    final headers = _cabeceras('application/json')
      ..['Content-Type'] = 'multipart/form-data; boundary=$limite';
    final tokenSesion = _agregarToken(headers, true);
    // Nombre seguro para la cabecera (sin comillas ni caracteres raros).
    final nombre = nombreArchivo.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final cuerpo = BytesBuilder()
      ..add(
        utf8.encode(
          [
            for (final campo in campos.entries)
              '--$limite\r\n'
                  'Content-Disposition: form-data; name="${campo.key}"\r\n\r\n'
                  '${campo.value}\r\n',
            '--$limite\r\n'
                'Content-Disposition: form-data; name="$campoArchivo"; '
                'filename="$nombre"\r\n'
                'Content-Type: $tipoContenido\r\n\r\n',
          ].join(),
        ),
      )
      ..add(bytes)
      ..add(utf8.encode('\r\n--$limite--\r\n'));
    final request = http.Request('POST', uri)
      ..followRedirects = false
      ..headers.addAll(headers)
      ..bodyBytes = cuerpo.takeBytes();
    return _enviar(
      request,
      path,
      tokenSesion,
      tiempoSubida,
      protegerSesion: true,
      revision: revision,
    );
  }

  Future<({Uint8List bytes, String? mime})> descargarArchivo(
    String path, {
    required int maximoBytes,
  }) async {
    final revision = revisionSesion;
    final headers = _cabeceras(
      'image/jpeg, image/png, image/webp, application/pdf, application/json',
    );
    final token = _agregarToken(headers, true);
    final request = http.Request('GET', _rutaApi(path))
      ..followRedirects = false
      ..headers.addAll(headers);
    final response =
        await _enviar(
              request,
              path,
              token,
              ApiConfig.timeout,
              protegerSesion: true,
              revision: revision,
              maximoArchivo: maximoBytes,
              exigirEstado: 200,
            )
            as http.Response;
    return (
      bytes: response.bodyBytes,
      mime: response.headers['content-type']
          ?.split(';')
          .first
          .trim()
          .toLowerCase(),
    );
  }

  Uri _rutaApi(String path) {
    final base = Uri.tryParse(ApiConfig.baseUrl);
    final uri = Uri.tryParse('${ApiConfig.baseUrl}$path');
    if (base == null ||
        uri == null ||
        !base.hasAuthority ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        (base.scheme != 'http' && base.scheme != 'https') ||
        base.path != '/api' ||
        base.hasQuery ||
        base.hasFragment ||
        (kReleaseMode && ApiConfig.baseUrl != ApiConfig.produccion) ||
        !path.startsWith('/') ||
        path.startsWith('//') ||
        uri.origin != base.origin ||
        !uri.path.startsWith('/api/') ||
        uri.hasFragment) {
      throw const ApiException('El destino de la API no está autorizado.');
    }
    return uri;
  }

  Map<String, String> _cabeceras(String accept) => {
    'Accept': accept,
    if (kDebugMode && ApiConfig.esPilotoLocal)
      'X-SIVPRO-Piloto': ApiConfig.encabezadoPiloto,
  };

  /// Las subidas pesan más (hasta 5 MB): esperan más que el resto.
  static const Duration tiempoSubida = Duration(seconds: 60);

  String? _agregarToken(Map<String, String> headers, bool auth) {
    if (!auth) return null;
    final token = tokenProvider?.call();
    if (token == null || token.isEmpty) return null;
    headers['Authorization'] = 'Bearer $token';
    return token;
  }

  Future<dynamic> _enviar(
    http.BaseRequest request,
    String path,
    String? tokenSesion,
    Duration tiempo, {
    required bool protegerSesion,
    required int? revision,
    bool soloCodigosDeSesion = false,
    bool exigir204Vacio = false,
    int? exigirEstado,
    int? maximoArchivo,
  }) async {
    http.Response response;
    try {
      // Un solo límite para el envío y la lectura del cuerpo. Sin reintentos.
      response = await _client
          .send(request)
          .then(
            (stream) => maximoArchivo == null
                ? http.Response.fromStream(stream)
                : _leerLimitado(stream, maximoArchivo),
          )
          .timeout(tiempo);
    } on TimeoutException {
      throw const ApiException(
        'El servidor tardó demasiado en responder. Inténtalo de nuevo.',
      );
    } on SocketException {
      throw const ApiException(
        'No se pudo conectar con el servidor. Verifica tu conexión e inténtalo de nuevo.',
      );
    } on http.ClientException {
      throw const ApiException(
        'No se pudo conectar con el servidor. Verifica tu conexión e inténtalo de nuevo.',
      );
    } finally {
      if (protegerSesion) comprobarSesion(revision);
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (exigirEstado != null && response.statusCode != exigirEstado) {
        throw ApiException(
          'El servidor no confirmó la operación.',
          statusCode: response.statusCode,
        );
      }
      if (maximoArchivo != null) return response;
      if (exigir204Vacio &&
          (response.statusCode != 204 || response.bodyBytes.isNotEmpty)) {
        throw ApiException(
          'El servidor no confirmó la operación.',
          statusCode: response.statusCode,
        );
      }
      return _decode(response.body);
    }

    final error = _buildError(
      response.statusCode,
      _decode(response.body),
      path: path,
    );
    // Un Bearer explícito no representa la sesión activa. En las operaciones
    // con Google, un 401 puede referirse también a la credencial de Firebase.
    if (tokenSesion != null &&
        tokenSesion == tokenProvider?.call() &&
        path != '/auth/login' &&
        error.isSessionExpired &&
        (!soloCodigosDeSesion || error.hasSessionCode)) {
      await onSessionExpired?.call(error);
    }
    if (tokenSesion != null &&
        !path.startsWith('/auth/') &&
        error.statusCode == 403) {
      onAccessDenied?.call();
    }
    throw error;
  }

  Future<http.Response> _leerLimitado(
    http.StreamedResponse response,
    int maximo,
  ) async {
    final contenido = BytesBuilder(copy: false);
    await for (final bloque in response.stream) {
      if (bloque.length > maximo - contenido.length) {
        throw const ApiException('El comprobante supera el tamaño permitido.');
      }
      contenido.add(bloque);
    }
    return http.Response.bytes(
      contenido.takeBytes(),
      response.statusCode,
      headers: response.headers,
      request: response.request,
    );
  }

  dynamic _decode(String body) {
    if (body.trim().isEmpty) return null;
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }

  /// Forma esperada: `{ error: { message, statusCode, code? } }`. También se
  /// toleran `{ error: "texto" }` y `{ message: "texto" }`. El `message` del
  /// backend siempre tiene prioridad sobre los textos genéricos.
  ApiException _buildError(int statusCode, dynamic data, {String? path}) {
    String? message;
    String? code;
    Map<String, dynamic>? errorData;
    if (data is Map<String, dynamic>) {
      final error = data['error'];
      if (error is Map<String, dynamic>) {
        errorData = error;
        final texto = error['message'];
        if (texto is String) message = texto;
        final codigo = error['code'];
        if (codigo is String) code = codigo;
      } else if (error is String) {
        message = error;
      } else if (data['message'] is String) {
        message = data['message'] as String;
      }
    }
    if (message != null && message.trim().isEmpty) message = null;
    return ApiException(
      message ?? _fallbackMessage(statusCode, code: code, path: path),
      statusCode: statusCode,
      code: code,
      data: errorData,
    );
  }

  /// Textos de respaldo por ruta, solo cuando el backend no manda mensaje.
  static const Map<String, Map<int, String>> _respaldoPorRuta = {
    '/auth/sesiones/revocar': {
      400: 'Revisa la contraseña actual.',
      403: 'No se pudo confirmar tu cuenta. Revisa tu contraseña actual.',
      429: 'Demasiados intentos. Espera unos minutos e inténtalo de nuevo.',
    },
    '/uploads': {
      400: 'No se pudo enviar el archivo. Vuelve a seleccionarlo.',
      413: 'El archivo supera el máximo de 5 MB.',
      415: 'El formato o el contenido del archivo no es válido.',
      502: 'No se pudo guardar el archivo. Inténtalo de nuevo.',
    },
    '/auth/recuperar/solicitar': {
      429: 'Espera un momento antes de pedir otro código.',
    },
    '/auth/recuperar/verificar': {400: 'El código es incorrecto o venció.'},
    '/auth/register': {
      400: 'Revisa los datos del formulario.',
      409: 'Este correo o documento ya está registrado.',
      429:
          'Alcanzaste el límite de registros desde esta conexión. '
          'Intenta de nuevo más tarde.',
      503: 'El servicio no está disponible. Inténtalo de nuevo más tarde.',
    },
    '/auth/verificacion/reenviar': {
      429: 'Espera un momento antes de pedir otro correo de confirmación.',
      503: 'El servicio no está disponible. Inténtalo de nuevo más tarde.',
    },
  };

  String _fallbackMessage(int statusCode, {String? code, String? path}) {
    final porRuta = _respaldoPorRuta[path]?[statusCode];
    if (porRuta != null) return porRuta;
    if (statusCode == 401) {
      if (path == '/auth/login') return 'Correo o contraseña incorrectos.';
      return ApiException.sessionMessageFor(code);
    }
    if (statusCode == 403 && path == '/auth/login') {
      return 'Tu cuenta aún no está activada. Revisa tu correo.';
    }
    if (statusCode == 429 && path == '/auth/login') {
      return 'Demasiados intentos de inicio de sesión. '
          'Inténtalo de nuevo en unos minutos.';
    }
    return switch (statusCode) {
      400 => 'La solicitud no es válida.',
      401 => 'Tu sesión ha expirado. Inicia sesión nuevamente.',
      403 => 'No tienes permiso para realizar esta acción.',
      404 => 'No se encontró la información solicitada.',
      409 => 'La operación entra en conflicto con los datos actuales.',
      429 => 'Demasiadas solicitudes. Inténtalo de nuevo más tarde.',
      503 => 'El servicio no está disponible. Inténtalo de nuevo más tarde.',
      >= 500 => 'Ocurrió un error en el servidor. Inténtalo de nuevo.',
      _ => 'No se pudo completar la solicitud.',
    };
  }
}
