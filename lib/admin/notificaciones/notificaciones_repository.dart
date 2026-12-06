import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/auth_service.dart';
import '../../auth/permisos.dart';
import '../services/indicators_service.dart';
import '../services/insumos_repository.dart';
import '../services/ventas_repository.dart';
import 'barra_telefono.dart';
import 'notificacion.dart';

/// Fuente de las notificaciones del panel. Las pantallas solo usan esta
/// interfaz: en la fase 2 se cambia [instance] por la del backend.
abstract class NotificacionesRepository extends ChangeNotifier {
  /// Fuente activa (hoy, la local).
  static NotificacionesRepository instance = NotificacionesLocal.instance;

  /// De la más reciente a la más antigua.
  Future<List<Notificacion>> listar();

  ValueListenable<int> get conteoNoLeidas;

  Future<void> marcarLeida(String id);

  Future<void> marcarTodasLeidas();

  /// Quita una notificación; no vuelve mientras el dato no cambie.
  Future<void> eliminar(String id);

  Future<void> eliminarTodas();

  Future<void> refrescar();
}

/// Notificaciones guardadas en el teléfono, por usuario.
///
/// Se generan con los datos que ya consultan [PendingSalesService]
/// (`desdeVentas`) y [LowStockNotificationService] (`desdeInsumos`): no hace
/// peticiones propias. La primera vez de cada usuario solo crea resúmenes y
/// guarda la línea base; después avisa de lo nuevo.
///
/// La barra del teléfono ([barra]) sale de aquí: solo se muestra algo cuando
/// nace una notificación, así que reabrir la app sin cambios no avisa nada.
class NotificacionesLocal extends NotificacionesRepository {
  NotificacionesLocal._();

  static final NotificacionesLocal instance = NotificacionesLocal._();

  static const int maximo = 50;

  /// null = sin barra del teléfono (pruebas que no la usan).
  static BarraTelefono? barra;

  /// Lo que hay puesto en la barra: id de Android → ids de la lista. Se guarda
  /// para poder quitarlo aunque la app se haya cerrado entre tanto.
  static const String _claveBarra = 'notificaciones_panel_barra';

  /// Ventas ya vistas que se recuerdan (las más recientes).
  static const int _maximoVentasVistas = 500;

  /// Hora de Bogotá de las notificaciones nuevas; las pruebas la fijan.
  @visibleForTesting
  static DateTime Function() reloj = ahoraBogota;

  @visibleForTesting
  static DateTime Function() relojCampana = DateTime.now;

  final _pulsosCampana = StreamController<void>.broadcast();
  Stream<void> get pulsosCampana => _pulsosCampana.stream;
  DateTime? _ultimaNovedadCampana;
  bool _ventasConsultadas = false;
  bool _insumosConsultados = false;

  static bool get _enPrimerPlano {
    final estado = WidgetsBinding.instance.lifecycleState;
    return estado == null || estado == AppLifecycleState.resumed;
  }

  static SonidoAviso get _sonidoPrimeraConsulta =>
      _enPrimerPlano ? SonidoAviso.silencio : SonidoAviso.sistema;

  SonidoAviso _anunciarNovedad({required bool primeraConsulta}) {
    if (!_enPrimerPlano) return SonidoAviso.sistema;
    if (primeraConsulta ||
        _lista.where((n) => !n.leida).length <= _conteo.value) {
      return SonidoAviso.silencio;
    }
    final ahora = relojCampana();
    final ultima = _ultimaNovedadCampana;
    _ultimaNovedadCampana = ahora;
    if (ultima != null &&
        !ahora.isBefore(ultima) &&
        ahora.difference(ultima) < const Duration(seconds: 2)) {
      return SonidoAviso.silencio;
    }
    _pulsosCampana.add(null);
    return SonidoAviso.novedadEnPrimerPlano;
  }

  final ValueNotifier<int> _conteo = ValueNotifier<int>(0);
  List<Notificacion> _lista = const [];
  int? _usuario;
  Future<void>? _cargando;

  /// Ids de ventas por verificar ya vistas; null = sin línea base.
  Set<int>? _ventasVistas;

  /// Último estado de cada insumo activo; null = sin línea base.
  Map<int, String>? _estadosInsumos;

  /// En la barra sale como máximo un resumen de primera vez por usuario.
  bool _resumenEnBarra = false;

  bool _iniciado = false;
  int _revision = 0;
  bool _ventasDenegadas = false;
  bool _insumosDenegados = false;

  @override
  ValueListenable<int> get conteoNoLeidas => _conteo;

  /// Se llama una vez en `main()`.
  void start() {
    if (_iniciado) return;
    _iniciado = true;
    AuthService.instance.addListener(_alCambiarSesion);
    AuthService.instance.addSessionClearedListener(limpiar);
    _alCambiarSesion();
  }

  bool get _personal {
    final rol = AuthService.instance.rol;
    return AuthService.instance.isAuthenticated &&
        (rol == UserRole.admin || rol == UserRole.empleado);
  }

  void _alCambiarSesion() {
    final id = _personal ? AuthService.instance.usuario?.id : null;
    if (id == null) {
      if (_usuario != null) limpiar();
      return;
    }
    if (id == _usuario) {
      if (!Permisos.ventas) invalidarVentas();
      if (!Permisos.comprasInsumos) invalidarInsumos();
      return;
    }
    _usuario = id;
    _cargando = _cargar(id, _revision);
  }

  /// Al cerrar sesión (o iniciar otra): se vacía la memoria y se quita de la
  /// barra del teléfono. Lo guardado de cada usuario se queda en su clave.
  void limpiar() {
    _revision++;
    _ventasDenegadas = false;
    _insumosDenegados = false;
    unawaited(_vaciarBarra());
    _resumenEnBarra = false;
    _ventasConsultadas = false;
    _insumosConsultados = false;
    _ultimaNovedadCampana = null;
    _usuario = null;
    _cargando = null;
    _lista = const [];
    _ventasVistas = null;
    _estadosInsumos = null;
    _conteo.value = 0;
    notifyListeners();
  }

  void invalidarVentas() {
    if (_usuario == null || _ventasDenegadas) return;
    _ventasDenegadas = true;
    _ventasVistas = null;
    _ventasConsultadas = false;
    _resumenEnBarra = false;
    _retirar(DestinoNotificacion.ventas);
    unawaited(
      _quitarDeBarra(
        (ids) =>
            ids.any((id) => id.startsWith('venta:') || id == 'resumen:ventas'),
        ademas: const [IdsBarra.resumenVentas],
      ),
    );
  }

  void invalidarInsumos() {
    if (_usuario == null || _insumosDenegados) return;
    _insumosDenegados = true;
    _estadosInsumos = null;
    _insumosConsultados = false;
    _retirar(DestinoNotificacion.insumos);
    unawaited(
      _quitarDeBarra(
        (ids) => ids.any(
          (id) => id.startsWith('insumo:') || id == 'resumen:insumos',
        ),
        ademas: const [IdsBarra.insumos],
      ),
    );
  }

  void _retirar(DestinoNotificacion destino) {
    _lista = _lista.where((aviso) => aviso.destino != destino).toList();
    _ultimaNovedadCampana = null;
    _publicar();
    unawaited(_guardar());
  }

  String _claveLista(int id) => 'notificaciones_panel_$id';
  String _claveBase(int id) => 'notificaciones_panel_base_$id';

  Future<void> _cargar(int id, int revision) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (revision != _revision) return;
      final lista = jsonDecode(prefs.getString(_claveLista(id)) ?? '[]');
      final base = jsonDecode(prefs.getString(_claveBase(id)) ?? '{}');
      _lista = [
        if (lista is List)
          for (final item in lista) ?Notificacion.fromJson(item),
      ]..sort((a, b) => b.fecha.compareTo(a.fecha));
      if (base is Map) {
        _resumenEnBarra = base['resumenEnBarra'] == true;
        final ventas = base['ventas'];
        final insumos = base['insumos'];
        if (ventas is List) {
          _ventasVistas = {
            for (final v in ventas)
              if (v is int) v,
          };
        }
        if (insumos is Map) {
          _estadosInsumos = {
            for (final MapEntry(:key, :value) in insumos.entries)
              if (int.tryParse('$key') != null && value is String)
                int.parse('$key'): value,
          };
        }
      }
    } catch (_) {
      // Sin almacenamiento legible: se empieza de cero (con línea base).
    }
    if (revision != _revision) return;
    if (!Permisos.ventas || _ventasDenegadas) {
      _ventasDenegadas = false;
      invalidarVentas();
    }
    if (!Permisos.comprasInsumos || _insumosDenegados) {
      _insumosDenegados = false;
      invalidarInsumos();
    }
    _publicar();
  }

  Future<void> _guardar() async {
    final id = _usuario;
    if (id == null) return;
    final revision = _revision;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (revision != _revision) return;
      await prefs.setString(
        _claveLista(id),
        jsonEncode([for (final n in _lista) n.toJson()]),
      );
      if (revision != _revision) return;
      await prefs.setString(
        _claveBase(id),
        jsonEncode({
          'ventas': ?_ventasVistas?.toList(),
          'insumos': ?_estadosInsumos?.map((k, v) => MapEntry('$k', v)),
          if (_resumenEnBarra) 'resumenEnBarra': true,
        }),
      );
    } catch (_) {
      // Solo se pierde lo nuevo al reabrir la app.
    }
  }

  void _publicar() {
    _conteo.value = _lista.where((n) => !n.leida).length;
    notifyListeners();
  }

  /// Agrega (o reemplaza por id, como nueva) y recorta a [maximo]:
  /// primero salen las leídas más viejas.
  void _agregar(List<Notificacion> nuevas) {
    if (nuevas.isEmpty) return;
    final ids = {for (final n in nuevas) n.id};
    final lista = [...nuevas, ..._lista.where((n) => !ids.contains(n.id))]
      ..sort((a, b) => b.fecha.compareTo(a.fecha));
    while (lista.length > maximo) {
      final leida = lista.lastIndexWhere((n) => n.leida);
      lista.removeAt(leida >= 0 ? leida : lista.length - 1);
    }
    _lista = lista;
  }

  // --- Barra del teléfono ---------------------------------------------------

  static Map<String, List<String>> _leerBarra(SharedPreferences prefs) {
    final datos = jsonDecode(prefs.getString(_claveBarra) ?? '{}');
    return {
      if (datos is Map)
        for (final MapEntry(:key, :value) in datos.entries)
          if (value is List) '$key': [for (final v in value) '$v'],
    };
  }

  /// Anota qué avisos cubre el [id] y pide mostrarlo.
  Future<void> _ponerEnBarra(
    int id,
    List<String> avisos,
    Future<void> Function(BarraTelefono telefono) mostrar,
  ) async {
    final telefono = barra;
    if (telefono == null) return;
    final revision = _revision;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (revision != _revision) return;
      final puestas = _leerBarra(prefs)..['$id'] = avisos;
      await prefs.setString(_claveBarra, jsonEncode(puestas));
      if (revision != _revision) return;
      await mostrar(telefono);
      if (revision != _revision) await telefono.cancelar(id);
    } catch (_) {
      // Un aviso del teléfono que falle no debe afectar a la lista.
    }
  }

  /// Quita de la barra las entradas cuyos avisos cumplan [cuales]. Con
  /// [ademas] se cancelan también ids sin anotar (de versiones anteriores).
  Future<void> _quitarDeBarra(
    bool Function(List<String> avisos) cuales, {
    List<int> ademas = const [],
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final puestas = _leerBarra(prefs);
      final fuera = [
        for (final MapEntry(:key, :value) in puestas.entries)
          if (cuales(value)) key,
      ];
      if (fuera.isNotEmpty) {
        fuera.forEach(puestas.remove);
        await prefs.setString(_claveBarra, jsonEncode(puestas));
      }
      for (final id in {...fuera.map(int.tryParse).nonNulls, ...ademas}) {
        await barra?.cancelar(id);
      }
    } catch (_) {
      // Sin almacenamiento o sin plugin: la lista sigue funcionando.
    }
  }

  Future<void> _vaciarBarra() => _quitarDeBarra(
    (_) => true,
    ademas: const [IdsBarra.insumos, IdsBarra.resumenVentas],
  );

  /// Ventas cargadas por [PendingSalesService] o por una pantalla de ventas.
  Future<void> desdeVentas(List<Venta> ventas) async {
    final cargando = _cargando;
    if (cargando == null) return;
    final revision = _revision;
    await cargando;
    if (revision != _revision || _usuario == null || !Permisos.ventas) return;
    _ventasDenegadas = false;
    final porVerificar = [
      for (final v in ventas)
        if (v.estado == EstadoVenta.porVerificar) v,
    ];
    final primeraConsulta = !_ventasConsultadas;
    _ventasConsultadas = true;
    final vistas = _ventasVistas;
    final ahora = reloj();
    if (vistas == null) {
      final n = porVerificar.length;
      if (n > 0) {
        final resumen = Notificacion(
          id: 'resumen:ventas',
          tipo: TipoNotificacion.resumenVentasPorVerificar,
          titulo: n == 1
              ? 'Tienes 1 venta por verificar'
              : 'Tienes $n ventas por verificar',
          mensaje: 'Revísalas en Ventas.',
          fecha: ahora,
          destino: DestinoNotificacion.ventas,
        );
        _agregar([resumen]);
        if (!_resumenEnBarra) {
          _resumenEnBarra = true;
          final sonido = _sonidoPrimeraConsulta;
          unawaited(
            _ponerEnBarra(
              IdsBarra.resumenVentas,
              [resumen.id],
              (t) => t.avisarVenta(
                IdsBarra.resumenVentas,
                resumen.titulo,
                resumen.mensaje,
                sonido: sonido,
              ),
            ),
          );
        }
      }
    } else {
      final nuevas = [
        for (final v in porVerificar)
          if (!vistas.contains(v.id))
            Notificacion(
              id: 'venta:${v.id}',
              tipo: TipoNotificacion.ventaPorVerificar,
              titulo: 'Nueva venta por verificar',
              mensaje: '${v.codigo} · ${v.clienteNombre}',
              fecha: ahora,
              destino: DestinoNotificacion.ventas,
              referencia: '${v.id}',
            ),
      ];
      _agregar(nuevas);
      var sonido = nuevas.isEmpty
          ? SonidoAviso.silencio
          : _anunciarNovedad(primeraConsulta: primeraConsulta);
      for (final nueva in nuevas) {
        final id = IdsBarra.ventas + int.parse(nueva.referencia!);
        final sonidoDelAviso = sonido;
        if (sonido == SonidoAviso.novedadEnPrimerPlano) {
          sonido = SonidoAviso.silencio;
        }
        unawaited(
          _ponerEnBarra(
            id,
            [nueva.id],
            (t) => t.avisarVenta(
              id,
              nueva.titulo,
              nueva.mensaje,
              sonido: sonidoDelAviso,
            ),
          ),
        );
      }
    }
    final todas = [...?vistas, ...porVerificar.map((v) => v.id)];
    _ventasVistas = todas
        .skip(
          todas.length > _maximoVentasVistas
              ? todas.length - _maximoVentasVistas
              : 0,
        )
        .toSet();
    _publicar();
    await _guardar();
  }

  static String _estadoDe(Insumo insumo) => insumo.agotado
      ? 'agotado'
      : insumo.bajoMinimo
      ? 'bajo'
      : 'ok';

  static const Map<String, int> _gravedad = {'ok': 0, 'bajo': 1, 'agotado': 2};

  /// Insumos cargados por [LowStockNotificationService] o por Insumos.
  Future<void> desdeInsumos(List<Insumo> insumos) async {
    final cargando = _cargando;
    if (cargando == null) return;
    final revision = _revision;
    await cargando;
    if (revision != _revision || _usuario == null || !Permisos.comprasInsumos) {
      return;
    }
    _insumosDenegados = false;
    final activos = insumos.where((i) => i.estado);
    final primeraConsulta = !_insumosConsultados;
    _insumosConsultados = true;
    final anteriores = _estadosInsumos;
    final ahora = reloj();
    final actuales = {for (final i in activos) i.id: _estadoDe(i)};
    if (anteriores == null) {
      final bajos = [
        for (final i in activos)
          if (actuales[i.id] != 'ok') i,
      ];
      final n = bajos.length;
      if (n > 0) {
        if (!_resumenEnBarra) {
          _resumenEnBarra = true;
          final sonido = _sonidoPrimeraConsulta;
          unawaited(
            _ponerEnBarra(IdsBarra.insumos, const [
              'resumen:insumos',
            ], (t) => t.avisarInsumos(IdsBarra.insumos, bajos, sonido: sonido)),
          );
        }
        _agregar([
          Notificacion(
            id: 'resumen:insumos',
            tipo: TipoNotificacion.resumenInsumosBajoMinimo,
            titulo: n == 1
                ? '1 insumo en nivel mínimo'
                : '$n insumos en nivel mínimo',
            mensaje: 'Revísalos en Insumos.',
            fecha: ahora,
            destino: DestinoNotificacion.insumos,
          ),
        ]);
      }
    } else {
      final empeoraron = [
        for (final insumo in activos)
          if (_gravedad[actuales[insumo.id]]! >
              _gravedad[anteriores[insumo.id] ?? 'ok']!)
            insumo,
      ];
      final nuevas = [
        for (final insumo in empeoraron)
          _deInsumo(insumo, actuales[insumo.id]!, ahora),
      ];
      _agregar(nuevas);
      if (nuevas.isNotEmpty) {
        final sonido = _anunciarNovedad(primeraConsulta: primeraConsulta);
        unawaited(
          _ponerEnBarra(
            IdsBarra.insumos,
            [for (final nueva in nuevas) nueva.id],
            (t) =>
                t.avisarInsumos(IdsBarra.insumos, empeoraron, sonido: sonido),
          ),
        );
      }
    }
    // Los inactivos conservan su último estado conocido.
    _estadosInsumos = {...?anteriores, ...actuales};
    _publicar();
    await _guardar();
  }

  static Notificacion _deInsumo(Insumo insumo, String estado, DateTime fecha) {
    final agotado = estado == 'agotado';
    final unidad = insumo.unidadMedida.isEmpty ? '' : ' ${insumo.unidadMedida}';
    return Notificacion(
      id: 'insumo:${insumo.id}:$estado',
      tipo: agotado
          ? TipoNotificacion.insumoAgotado
          : TipoNotificacion.insumoBajoMinimo,
      titulo: agotado ? 'Insumo agotado' : 'Insumo bajo mínimo',
      mensaje: agotado
          ? '${insumo.nombre} se agotó.'
          : '${insumo.nombre}: ${_cantidad(insumo.stockActual)}$unidad '
                '(mínimo ${_cantidad(insumo.stockMinimo)}$unidad).',
      fecha: fecha,
      destino: DestinoNotificacion.insumos,
      referencia: '${insumo.id}',
    );
  }

  static String _cantidad(double valor) => valor == valor.roundToDouble()
      ? valor.toInt().toString()
      : valor.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');

  @override
  Future<List<Notificacion>> listar() async {
    await _cargando;
    return List.unmodifiable(_lista);
  }

  @override
  Future<void> marcarLeida(String id) async {
    await _cargando;
    if (!_lista.any((n) => n.id == id && !n.leida)) return;
    _lista = [for (final n in _lista) n.id == id ? n.copyWith(leida: true) : n];
    _publicar();
    await _guardar();
  }

  @override
  Future<void> marcarTodasLeidas() async {
    await _cargando;
    await _vaciarBarra();
    if (_lista.every((n) => n.leida)) return;
    _lista = [for (final n in _lista) n.copyWith(leida: true)];
    _publicar();
    await _guardar();
  }

  // Al eliminar solo se toca la lista: la línea base (ventas vistas y estado
  // de cada insumo) se conserva, así que lo eliminado no se vuelve a crear.
  @override
  Future<void> eliminar(String id) async {
    await _cargando;
    if (!_lista.any((n) => n.id == id)) return;
    await _quitarDeBarra((avisos) => avisos.contains(id));
    _lista = [
      for (final n in _lista)
        if (n.id != id) n,
    ];
    _publicar();
    await _guardar();
  }

  @override
  Future<void> eliminarTodas() async {
    await _cargando;
    await _vaciarBarra();
    if (_lista.isEmpty) return;
    _lista = const [];
    _publicar();
    await _guardar();
  }

  /// Hoy solo relee lo guardado del usuario en sesión.
  @override
  Future<void> refrescar() async {
    final id = _usuario;
    if (id == null) return;
    _cargando = _cargar(id, _revision);
    await _cargando;
  }
}
