import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../auth/auth_service.dart';
import '../../auth/token_storage.dart';
import '../../config/api_config.dart';

import '../../network/api_client.dart';
import '../../network/api_exception.dart';
import '../../shared/numeros.dart';
import '../models/pedido.dart';
import 'cart_service.dart';

/// Pedido recién creado (`POST /ventas` → 201).
class PedidoCreado {
  const PedidoCreado({
    required this.id,
    required this.monto,
    required this.horaRecogida,
  });

  final int id;

  /// Total real calculado por el servidor.
  final int monto;
  final String horaRecogida;
}

/// Tamaño que exige el backend: pizza Mediana/Grande, lasaña "Normal" y
/// bebidas (o adiciones) sin tamaño.
String? _tamanoDe(CartItem linea) => switch (linea.tamanoNombre) {
  'Mediana' || 'Grande' => linea.tamanoNombre,
  'Normal' => 'Normal',
  _ => null,
};

/// Cuerpo EXACTO de `POST /ventas`. Cada producto es una línea; cada bebida
/// adicional es una línea propia (sin tamaño) y se cobra. Las líneas con el
/// mismo producto y tamaño se consolidan (el servidor rechaza duplicados de
/// lasañas y bebidas).
Map<String, dynamic> cuerpoPedido({
  required List<CartItem> items,
  required String horaRecogida,
  required String metodoPago,
  required String comprobante,
}) {
  final cantidades = <(int, String?), int>{};
  void sumar(int? id, String? tamano, int cantidad) {
    if (id == null) {
      throw const ApiException(
        'Uno de los productos del carrito ya no está en el menú. Quítalo e '
        'inténtalo de nuevo.',
      );
    }
    if (cantidad <= 0) return;
    cantidades[(id, tamano)] = (cantidades[(id, tamano)] ?? 0) + cantidad;
  }

  for (final linea in items) {
    sumar(linea.idProducto, _tamanoDe(linea), linea.cantidad);
    for (final adicion in linea.adiciones) {
      sumar(adicion.idProducto, null, adicion.cantidad);
    }
  }
  return {
    'hora_recogida': horaRecogida,
    'productos': [
      for (final MapEntry(key: (id, tamano), value: cantidad)
          in cantidades.entries)
        {'id_producto': id, 'cantidad': cantidad, 'tamano': tamano},
    ],
    'pago': {'tipo': metodoPago, 'comprobante': comprobante},
  };
}

typedef _OperacionPedido = ({
  String clave,
  Map<String, dynamic> cuerpo,
  int? revisionCarrito,
});

/// Pedidos del cliente contra el backend (`/ventas/mias`, `/ventas`).
class PedidosRepository extends ChangeNotifier {
  PedidosRepository._();

  static final PedidosRepository instance = PedidosRepository._();

  static const Duration vigencia = Duration(seconds: 30);

  /// Reloj de la caché; las pruebas lo adelantan.
  @visibleForTesting
  DateTime Function() reloj = DateTime.now;

  List<Pedido>? _pedidos;
  DateTime? _cargadoEn;
  Future<List<Pedido>>? _cargando;
  int _generacionSesion = 0;
  _OperacionPedido? _pendiente;
  Future<PedidoCreado>? _enviando;

  bool get pedidoPendiente => _pendiente != null;
  bool get enviandoPedido => _enviando != null;

  String? get _cuenta {
    final usuario = AuthService.instance.usuario;
    if (usuario == null) return null;
    return '${ApiConfig.baseUrl}|${usuario.id}|${usuario.numeroDocumento}';
  }

  Future<void> recuperarPendiente() async {
    final cuenta = _cuenta;
    if (cuenta == null || _pendiente != null) return;
    final generacion = _generacionSesion;
    final revision = ApiClient.instance.revisionSesion;
    final String? registro;
    try {
      registro = await TokenStorage.instance.leerCheckout();
    } catch (_) {
      throw const ApiException(
        'No se pudo comprobar si hay un pedido pendiente.',
      );
    }
    ApiClient.instance.comprobarSesion(revision);
    if (registro == null ||
        generacion != _generacionSesion ||
        _pendiente != null) {
      return;
    }
    try {
      final datos = jsonDecode(registro);
      if (datos is! Map<String, dynamic> || datos['cuenta'] != cuenta) return;
      final clave = datos['clave'];
      final cuerpo = datos['cuerpo'];
      if (clave is! String ||
          !RegExp(r'^[a-f0-9]{32}$').hasMatch(clave) ||
          cuerpo is! Map<String, dynamic>) {
        throw const FormatException('Pedido pendiente inválido.');
      }
      _pendiente = (clave: clave, cuerpo: cuerpo, revisionCarrito: null);
      notifyListeners();
    } on FormatException {
      throw const ApiException(
        'No se pudo recuperar el pedido pendiente. Revisa Mis pedidos.',
      );
    }
  }

  /// Última lista cargada (null si aún no se pidió).
  List<Pedido>? get pedidos => _pedidos;

  /// `GET /ventas/mias` (más recientes primero). Usa la caché corta salvo
  /// con [recargar]; las consultas de una misma sesión se comparten.
  Future<List<Pedido>> listar({bool recargar = false}) {
    final guardados = _pedidos;
    final cargadoEn = _cargadoEn;
    if (!recargar &&
        guardados != null &&
        cargadoEn != null &&
        reloj().difference(cargadoEn) < vigencia) {
      return Future.value(guardados);
    }
    final generacion = _generacionSesion;
    return _cargando ??= _cargar(generacion).whenComplete(() {
      if (_generacionSesion == generacion) _cargando = null;
    });
  }

  Future<List<Pedido>> _cargar(int generacion) async {
    final dynamic data;
    try {
      data = await ApiClient.instance.get('/ventas/mias');
    } on ApiException catch (error) {
      if (_generacionSesion == generacion && error.statusCode == 403) limpiar();
      rethrow;
    }
    if (_generacionSesion != generacion) {
      throw const ApiException(
        'Tu sesión cambió. Vuelve a consultar tus pedidos.',
      );
    }
    final pedidos = <Pedido>[
      if (data is List)
        for (final fila in data)
          if (fila is Map<String, dynamic>) Pedido.desdeJson(fila),
    ];
    _pedidos = pedidos;
    _cargadoEn = reloj();
    notifyListeners();
    return pedidos;
  }

  /// `GET /ventas/mias/:id` (con la URL del comprobante de cada pago).
  Future<Pedido> obtener(int id) async {
    final data = await ApiClient.instance.get('/ventas/mias/$id');
    if (data is! Map<String, dynamic>) {
      throw const ApiException('Respuesta inesperada del servidor.');
    }
    return Pedido.desdeJson(data);
  }

  /// `GET /ventas/mias/:id/pagos`.
  Future<ResumenPagos> resumenPagos(int id) async {
    final data = await ApiClient.instance.get('/ventas/mias/$id/pagos');
    if (data is! Map<String, dynamic>) {
      throw const ApiException('Respuesta inesperada del servidor.');
    }
    return ResumenPagos.desdeJson(data);
  }

  /// Solo hay un envío por sesión. Un resultado incierto conserva clave y cuerpo.
  Future<PedidoCreado> crear(
    Map<String, dynamic> cuerpo, {
    required int revisionCarrito,
  }) => _enviarPedido(cuerpo: cuerpo, revisionCarrito: revisionCarrito);

  Future<PedidoCreado> reintentar() => _enviarPedido();

  Future<PedidoCreado> _enviarPedido({
    Map<String, dynamic>? cuerpo,
    int? revisionCarrito,
  }) {
    final enCurso = _enviando;
    if (enCurso != null) return enCurso;
    final generacion = _generacionSesion;
    final envio = _resolverPedido(cuerpo, revisionCarrito, generacion)
        .whenComplete(() {
          if (generacion == _generacionSesion) {
            _enviando = null;
            notifyListeners();
          }
        });
    _enviando = envio;
    notifyListeners();
    return envio;
  }

  Future<PedidoCreado> _resolverPedido(
    Map<String, dynamic>? cuerpo,
    int? revisionCarrito,
    int generacion,
  ) async {
    final cuenta = _cuenta;
    if (cuenta == null) throw ApiException.sesionCambiada;
    final api = ApiClient.instance;
    final revision = api.revisionSesion;
    await recuperarPendiente();
    api.comprobarSesion(revision);
    var operacion = _pendiente;
    if (operacion == null) {
      if (cuerpo == null) {
        throw const ApiException('No hay un pedido pendiente.');
      }
      final aleatorio = Random.secure();
      final clave = List.generate(
        16,
        (_) => aleatorio.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      final copia = jsonDecode(jsonEncode(cuerpo)) as Map<String, dynamic>;
      try {
        await TokenStorage.instance.guardarCheckout(
          jsonEncode({'cuenta': cuenta, 'clave': clave, 'cuerpo': copia}),
        );
      } catch (_) {
        throw const ApiException(
          'No se pudo preparar un reintento seguro. Inténtalo de nuevo.',
        );
      }
      api.comprobarSesion(revision);
      operacion = (
        clave: clave,
        cuerpo: copia,
        revisionCarrito: revisionCarrito,
      );
      _pendiente = operacion;
    } else if (cuerpo != null &&
        jsonEncode(cuerpo) != jsonEncode(operacion.cuerpo)) {
      throw const ApiException(
        'Primero confirma el pedido pendiente desde el carrito.',
        code: 'PEDIDO_PENDIENTE_LOCAL',
      );
    }
    final dynamic data;
    try {
      data = await api.post(
        '/ventas',
        body: operacion.cuerpo,
        claveIdempotencia: operacion.clave,
        exigirEstado: 201,
      );
    } on ApiException catch (error) {
      final status = error.statusCode;
      if (generacion == _generacionSesion &&
          revision == api.revisionSesion &&
          status != null &&
          status >= 400 &&
          status < 500 &&
          status != 408 &&
          status != 429) {
        await _retirarPendiente(revision);
      }
      rethrow;
    }
    final id = data is Map<String, dynamic>
        ? numeroTolerante(data['id_venta'])?.toInt()
        : null;
    final monto = data is Map<String, dynamic>
        ? numeroTolerante(data['monto'])?.round()
        : null;
    if (id == null || id <= 0 || monto == null || monto < 0) {
      throw const ApiException(
        'No pudimos confirmar el pedido. Reintenta la misma operación.',
      );
    }
    final hora =
        data['hora_recogida']?.toString() ??
        operacion.cuerpo['hora_recogida'].toString();
    await _retirarPendiente(revision);
    final carrito = CartService.instance;
    if (operacion.revisionCarrito == carrito.revision) carrito.clear();
    return PedidoCreado(id: id, monto: monto, horaRecogida: hora);
  }

  Future<void> _retirarPendiente(int? revision) async {
    try {
      await TokenStorage.instance.borrarCheckout();
    } catch (_) {
      // Si persiste el registro, repetirlo después de reiniciar sigue siendo seguro.
    }
    ApiClient.instance.comprobarSesion(revision);
    _pendiente = null;
  }

  /// `PATCH /ventas/:id/cancelar` (primeros 10 minutos).
  Future<void> cancelar(int id) =>
      ApiClient.instance.patch('/ventas/$id/cancelar');

  /// `POST /ventas/:id/comprobantes` para completar el pago "En espera".
  Future<void> enviarComprobante(
    int id, {
    required String tipo,
    required String comprobante,
    required int montoDeclarado,
  }) async {
    final api = ApiClient.instance;
    final revision = api.revisionSesion;
    try {
      await api.post(
        '/ventas/$id/comprobantes',
        body: {
          'tipo': tipo,
          'comprobante': comprobante,
          'monto_declarado': montoDeclarado,
        },
        exigirEstado: 201,
      );
    } on ApiException catch (error) {
      api.comprobarSesion(revision);
      // El servidor puede haber registrado el comprobante antes del corte.
      if (error.statusCode == null ||
          error.statusCode == 409 ||
          error.statusCode! >= 500) {
        try {
          final resumen = await resumenPagos(id);
          api.comprobarSesion(revision);
          if (resumen.pagos.any((pago) => pago.comprobante == comprobante)) {
            return;
          }
        } on ApiException {
          api.comprobarSesion(revision);
        }
      }
      rethrow;
    }
  }

  /// Se olvida al terminar la sesión.
  void limpiar() {
    _generacionSesion++;
    _cargando = null;
    _pendiente = null;
    _enviando = null;
    _pedidos = null;
    _cargadoEn = null;
    notifyListeners();
  }
}
