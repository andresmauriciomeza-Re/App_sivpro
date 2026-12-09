import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../network/api_client.dart';
import '../network/api_exception.dart';

class CambioTiempoReal {
  const CambioTiempoReal(this.recurso, this.id);
  const CambioTiempoReal.refrescar() : recurso = null, id = null;

  final String? recurso;
  final String? id;
}

class TiempoReal with WidgetsBindingObserver {
  TiempoReal({http.Client Function()? crearCliente})
    : _crearCliente = crearCliente ?? http.Client.new;

  static final instance = TiempoReal();

  http.Client Function() _crearCliente;

  @visibleForTesting
  set crearClienteParaPruebas(http.Client Function()? crear) =>
      _crearCliente = crear ?? http.Client.new;
  final _cambios =
      StreamController<({int generacion, CambioTiempoReal cambio})>.broadcast();
  Stream<CambioTiempoReal> get cambios => _cambios.stream
      .where((aviso) => _enUso && aviso.generacion == _generacionSesion)
      .map((aviso) => aviso.cambio);

  void _publicar(CambioTiempoReal cambio) =>
      _cambios.add((generacion: _generacionSesion, cambio: cambio));

  http.Client? _cliente;
  StreamSubscription<({String evento, String datos})>? _lectura;
  Timer? _reintento;
  bool _esperaDelServidor = false;
  Timer? _respaldo;
  bool _sesion = false;
  bool _visible = true;
  bool _conectado = false;
  bool _denegado = false;
  int _espera = 2;
  bool get _enUso => _sesion && _visible;
  int _generacionSesion = 0;

  void iniciarSesion() {
    if (_sesion) return;
    _sesion = true;
    _denegado = false;
    _conectar();
  }

  void cerrarSesion() {
    _sesion = false;
    _generacionSesion++;
    _desconectar();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    _visible = state == AppLifecycleState.resumed;
    if (_visible) {
      _conectar();
    } else {
      _desconectar(enSegundoPlano: true);
    }
  }

  void _desconectar({bool enSegundoPlano = false}) {
    if (!enSegundoPlano || !_esperaDelServidor) {
      _reintento?.cancel();
      _reintento = null;
      _esperaDelServidor = false;
    }
    _respaldo?.cancel();
    _respaldo = null;
    _espera = 2;
    _cerrarConexion();
  }

  void _cerrarConexion() {
    _conectado = false;
    _cliente?.close();
    _cliente = null;
    unawaited(_lectura?.cancel());
    _lectura = null;
  }

  Future<void> _conectar() async {
    if (!_enUso || _cliente != null) return;
    _programarRespaldo();
    if (_denegado || _reintento != null) return;
    final api = ApiClient.instance;
    final revision = api.revisionSesion;
    final cliente = _cliente = _crearCliente();
    try {
      final respuesta = await api
          .getEnFlujo('/eventos', cliente)
          .timeout(ApiConfig.timeout);
      if (_cliente != cliente || api.revisionSesion != revision) return;
      final estado = respuesta.statusCode;
      if (estado == 401) {
        await _invalidarSesion(
          ApiException(
            ApiException.sessionMessageFor(null),
            statusCode: estado,
          ),
        );
        return;
      }
      if (estado >= 300 && estado < 500 && estado != 408 && estado != 429) {
        _denegado = true;
        _cerrarConexion();
        _publicar(const CambioTiempoReal.refrescar());
        return;
      }
      if (estado != 200) {
        final reintento = respuesta.headers.entries
            .where((cabecera) => cabecera.key.toLowerCase() == 'retry-after')
            .firstOrNull
            ?.value;
        final espera = int.tryParse(reintento?.trim() ?? '');
        _reconectar(cliente, esperaMinima: espera);
        return;
      }
      _lectura =
          separarEventos(
            respuesta.stream.timeout(const Duration(seconds: 65)),
          ).listen(
            (evento) {
              if (_cliente != cliente || api.revisionSesion != revision) {
                return;
              }
              if (evento.evento == 'conectado') {
                _conectado = true;
                _respaldo?.cancel();
                _respaldo = null;
                _espera = 2;
                _publicar(const CambioTiempoReal.refrescar());
              } else if (evento.evento == 'cambio') {
                _emitirCambio(evento.datos);
              } else if (evento.evento == 'sesion-cerrada') {
                unawaited(
                  _invalidarSesion(
                    const ApiException(
                      'Tu sesión terminó. Inicia sesión de nuevo.',
                      statusCode: 401,
                      code: 'SESION_INVALIDADA',
                    ),
                  ),
                );
              }
            },
            onError: (Object _) => _reconectar(cliente),
            onDone: () => _reconectar(cliente),
            cancelOnError: true,
          );
    } catch (_) {
      _reconectar(cliente);
    }
  }

  Future<void> _invalidarSesion(ApiException error) async {
    cerrarSesion();
    await ApiClient.instance.onSessionExpired?.call(error);
  }

  void _emitirCambio(String texto) {
    try {
      final datos = jsonDecode(texto);
      if (datos is Map && datos['recurso'] is String) {
        // Un id nulo indica una recarga del recurso completo.
        _publicar(
          CambioTiempoReal(datos['recurso'] as String, datos['id']?.toString()),
        );
      }
    } on FormatException {
      // Un evento incompleto no interrumpe la conexión.
    }
  }

  void _programarRespaldo() {
    _respaldo ??= Timer.periodic(const Duration(seconds: 30), (_) {
      if (!_conectado) _publicar(const CambioTiempoReal.refrescar());
    });
  }

  void _reconectar(http.Client cliente, {int? esperaMinima}) {
    if (_cliente != cliente) return;
    _cerrarConexion();
    _programarRespaldo();
    final espera = (esperaMinima ?? _espera).clamp(_espera, 120).toInt();
    _esperaDelServidor = esperaMinima != null && esperaMinima > 0;
    _reintento = Timer(Duration(seconds: espera), () {
      _reintento = null;
      _esperaDelServidor = false;
      unawaited(_conectar());
    });
    _espera = (_espera * 2).clamp(2, 30);
  }

  static Stream<({String evento, String datos})> separarEventos(
    Stream<List<int>> bytes,
  ) {
    var evento = 'message';
    final datos = <String>[];
    return bytes
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .transform(
          StreamTransformer.fromHandlers(
            handleData: (linea, salida) {
              if (linea.isEmpty) {
                if (datos.isNotEmpty ||
                    evento == 'conectado' ||
                    evento == 'sesion-cerrada') {
                  salida.add((evento: evento, datos: datos.join('\n')));
                }
                evento = 'message';
                datos.clear();
              } else if (linea.startsWith('event:')) {
                evento = linea.substring(6).trim();
              } else if (linea.startsWith('data:')) {
                final valor = linea.substring(5);
                datos.add(valor.startsWith(' ') ? valor.substring(1) : valor);
              }
            },
          ),
        );
  }
}

/// Difiere la consulta mientras otra ruta (incluido un diálogo) cubre la vista.
mixin VistaTiempoReal<T extends StatefulWidget> on State<T> {
  StreamSubscription<CambioTiempoReal>? _suscripcionTiempoReal;
  Timer? _avisoTiempoReal;
  bool _consultandoTiempoReal = false;
  bool _pendienteTiempoReal = false;
  Future<void>? _cargaEnCurso;
  bool Function()? _ocupada;
  int? _generacionAviso;
  int? _generacionConsulta;

  bool _aunqueCubierta = false;
  VoidCallback? _programarAlMostrar;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_programarAlMostrar == null) return;
    if (ModalRoute.isCurrentOf(context) == false) {
      _avisoTiempoReal?.cancel();
    } else if (_pendienteTiempoReal) {
      _programarAlMostrar!();
    }
  }

  String? _errorAcceso;

  bool retirarContenidoDenegado(
    Object error, {
    bool incluirNoEncontrado = false,
  }) {
    if (!mounted ||
        error is! ApiException ||
        (error.statusCode != 403 &&
            !(incluirNoEncontrado && error.statusCode == 404))) {
      return false;
    }
    setState(() => _errorAcceso = error.message);
    final vista = ModalRoute.of(context);
    if (vista != null && vista.isActive && !vista.isCurrent) {
      Navigator.of(context).popUntil((ruta) => ruta == vista || ruta.isFirst);
    }
    return true;
  }

  Widget? get vistaDenegada {
    final mensaje = _errorAcceso;
    if (mensaje == null) return null;
    return Scaffold(
      appBar: AppBar(title: const Text('Acceso no disponible')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(mensaje, textAlign: TextAlign.center),
        ),
      ),
    );
  }

  bool get _vistaOcupada =>
      (!_aunqueCubierta && ModalRoute.isCurrentOf(context) == false) ||
      _ocupada?.call() == true;

  bool aceptarRecarga(bool silenciosa) {
    if (!mounted) return false;
    if (!silenciosa) return true;
    final servicio = TiempoReal.instance;
    if (!servicio._sesion ||
        _generacionConsulta != servicio._generacionSesion) {
      return false;
    }
    if (servicio._enUso && !_vistaOcupada) return true;
    _pendienteTiempoReal = true;
    return false;
  }

  bool _vigente(TiempoReal servicio) =>
      _generacionAviso == servicio._generacionSesion && servicio._sesion;

  Future<void> consultarUnaVez(Future<void> Function() consultar) async {
    while (mounted && _cargaEnCurso != null) {
      try {
        await _cargaEnCurso;
      } catch (_) {
        // La carga anterior entrega su propio error.
      }
    }
    if (!mounted) return;
    final carga = _cargaEnCurso = consultar();
    try {
      await carga;
    } finally {
      _cargaEnCurso = null;
    }
  }

  void escucharCambios(
    Set<String> recursos,
    Future<void> Function() recargar, {
    bool Function()? ocupada,
    bool aunqueCubierta = false,
    bool soloVisible = false,
  }) {
    _ocupada = ocupada;
    _aunqueCubierta = aunqueCubierta;
    final servicio = TiempoReal.instance;
    void programar() {
      _avisoTiempoReal?.cancel();
      if (soloVisible && _vistaOcupada) return;
      _avisoTiempoReal = Timer(const Duration(milliseconds: 700), () async {
        if (!mounted || !_pendienteTiempoReal || _consultandoTiempoReal) return;
        if (!_vigente(servicio)) {
          _pendienteTiempoReal = false;
          return;
        }
        if (!servicio._enUso) return;
        if (_cargaEnCurso != null || _vistaOcupada) {
          programar();
          return;
        }
        _pendienteTiempoReal = false;
        _consultandoTiempoReal = true;
        _generacionConsulta = _generacionAviso;
        try {
          await recargar();
        } catch (_) {
          // La próxima actualización volverá a intentarlo.
        } finally {
          _consultandoTiempoReal = false;
          if (mounted && _pendienteTiempoReal) programar();
        }
      });
    }

    if (soloVisible) _programarAlMostrar = programar;
    _suscripcionTiempoReal = servicio.cambios.listen((cambio) {
      if (cambio.recurso == null || recursos.contains(cambio.recurso)) {
        _generacionAviso = servicio._generacionSesion;
        _pendienteTiempoReal = true;
        programar();
      }
    });
  }

  @override
  void dispose() {
    _avisoTiempoReal?.cancel();
    unawaited(_suscripcionTiempoReal?.cancel());
    super.dispose();
  }
}
