import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'gama_dispositivo.dart';

/// Conserva los IDs por pantalla, incluso cuando una búsqueda oculta una fila.
class EntradasTarjetas {
  final _conocidas = <Object>{};
  final _pendientes = <Object>{};

  void actualizar(Iterable<Object> todos, Iterable<Object> visibles) {
    final nuevos = todos.where(_conocidas.add).toSet();
    final mostrados = visibles.toSet();
    _pendientes
      ..retainAll(mostrados)
      ..addAll(nuevos.intersection(mostrados));
  }

  Widget tarjeta(Object id, int indice, Widget child) => TarjetaAnimada(
    key: ValueKey(id),
    indice: indice,
    entradas: this,
    id: id,
    child: child,
  );

  bool _tomar(Object id) => _pendientes.remove(id);
}

class TarjetaAnimada extends StatefulWidget {
  const TarjetaAnimada({
    super.key,
    required this.indice,
    required this.child,
    this.entradas,
    this.id,
    this.memoria,
    this.pasoCascada = 70,
  });

  final int indice;
  final Widget child;
  final EntradasTarjetas? entradas;
  final Object? id;
  final Object? memoria;
  final int pasoCascada;

  /// Tiempo hasta terminar la entrada de esta tarjeta, si es la primera.
  static Duration? finDeEntradaDe(BuildContext context) {
    final entrada = context
        .dependOnInheritedWidgetOfExactType<_EntradaOriginal>();
    if (entrada == null || !entrada.primera) return null;
    return Duration(
      milliseconds: entrada.demora + (GamaDispositivo.baja ? 250 : 450),
    );
  }

  @override
  State<TarjetaAnimada> createState() => _TarjetaAnimadaState();
}

class _TarjetaAnimadaState extends State<TarjetaAnimada> {
  bool? _entrada;
  bool _omitida = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _entrada ??= _registrarEntrada();
  }

  bool _registrarEntrada() {
    if (widget.entradas case final entradas?) {
      return entradas._tomar(widget.id!);
    }
    final clave = widget.memoria;
    if (clave == null) return true;
    final pagina = PageStorage.maybeOf(context);
    if (pagina?.readState(context, identifier: clave) == true) return false;
    pagina?.writeState(context, true, identifier: clave);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) _omitida = true;
    final entrada = _entrada! && !_omitida;
    final baja = GamaDispositivo.baja;
    final demora = !entrada || baja
        ? 0
        : math.min(widget.indice * widget.pasoCascada, 500);
    final child = _EntradaOriginal(
      primera: entrada,
      demora: demora,
      child: widget.child,
    );
    if (!entrada) return child;
    final duracion = demora + (baja ? 250 : 450);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: duracion),
      curve: Interval(demora / duracion, 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (context, avance, child) {
        return Opacity(
          opacity: avance,
          alwaysIncludeSemantics: true,
          child: baja
              ? child
              : Transform.translate(
                  offset: Offset(0, 20 * (1 - avance)),
                  transformHitTests: false,
                  child: Transform.scale(
                    scale: 0.96 + 0.04 * avance,
                    transformHitTests: false,
                    child: child,
                  ),
                ),
        );
      },
    );
  }
}

class _EntradaOriginal extends InheritedWidget {
  const _EntradaOriginal({
    required this.primera,
    required this.demora,
    required super.child,
  });

  final bool primera;
  final int demora;

  @override
  bool updateShouldNotify(_EntradaOriginal oldWidget) =>
      primera != oldWidget.primera || demora != oldWidget.demora;
}

/// Interpola desde cero en la primera entrada y desde el valor anterior después.
class ValorAnimadoTarjeta extends StatefulWidget {
  const ValorAnimadoTarjeta({
    super.key,
    required this.valor,
    required this.builder,
    this.duracion = const Duration(milliseconds: 700),
  });

  final double? valor;
  final Widget Function(BuildContext, double?) builder;
  final Duration duracion;

  @override
  State<ValorAnimadoTarjeta> createState() => _ValorAnimadoTarjetaState();
}

class _ValorAnimadoTarjetaState extends State<ValorAnimadoTarjeta> {
  Timer? _demora;
  double? _inicio;
  double? _ultimo;

  @override
  void dispose() {
    _demora?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final actual = widget.valor;
    final objetivo = actual ?? _ultimo;
    _ultimo = objetivo;
    if (objetivo == null ||
        GamaDispositivo.baja ||
        MediaQuery.disableAnimationsOf(context)) {
      _demora?.cancel();
      _demora = null;
      _inicio = objetivo;
      return widget.builder(context, actual);
    }

    if (_inicio == null) {
      final entrada = context
          .dependOnInheritedWidgetOfExactType<_EntradaOriginal>();
      _inicio = entrada?.primera == false ? objetivo : 0;
      final demora = entrada?.demora ?? 0;
      if (demora > 0) {
        _demora = Timer(Duration(milliseconds: demora), () {
          if (mounted) setState(() => _demora = null);
        });
      }
    }

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: _inicio, end: _demora == null ? objetivo : _inicio),
      duration: widget.duracion,
      curve: Curves.easeOutCubic,
      builder: (context, interpolado, _) =>
          widget.builder(context, actual == null ? null : interpolado),
    );
  }
}

/// Observa el puntero sin competir con los reconocedores de la tarjeta.
class ToqueTarjeta extends StatefulWidget {
  const ToqueTarjeta({super.key, required this.builder});

  final Widget Function(BuildContext, double) builder;

  @override
  State<ToqueTarjeta> createState() => _ToqueTarjetaState();
}

class _ToqueTarjetaState extends State<ToqueTarjeta> {
  final _punteros = <int>{};

  void _presionar(PointerDownEvent evento) {
    setState(() => _punteros.add(evento.pointer));
  }

  void _soltar(PointerEvent evento) {
    if (_punteros.contains(evento.pointer)) {
      setState(() => _punteros.remove(evento.pointer));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (GamaDispositivo.baja || MediaQuery.disableAnimationsOf(context)) {
      return widget.builder(context, 0);
    }
    final presionada = _punteros.isNotEmpty;
    return Listener(
      onPointerDown: _presionar,
      onPointerUp: _soltar,
      onPointerCancel: _soltar,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: presionada ? 1 : 0),
        duration: Duration(milliseconds: presionada ? 80 : 180),
        curve: presionada ? Curves.easeOutCubic : Curves.easeOutBack,
        builder: (context, avance, _) => Transform.scale(
          scale: 1 - avance * 0.03,
          transformHitTests: false,
          child: widget.builder(context, avance.clamp(0.0, 1.0)),
        ),
      ),
    );
  }
}

Color reducirSombra(Color color, double presion) =>
    color.withValues(alpha: color.a * (1 - presion * 0.25));
