import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../screens/purchases_screen.dart' show PurchasesScreen;
import '../../shared/gama_dispositivo.dart';
import '../../shared/tarjeta_animada.dart';
import '../../theme/paleta_app.dart';

/// Tarjeta grande de módulo de los hubs (Compras, Producción e Inicio):
/// ícono en cuadro gris, cuarto de círculo rosado decorativo, título en
/// negrita y descripción en gris.
///
/// Mide 288 de alto como mínimo; si el texto no cabe (letra del sistema
/// ampliada o pantalla angosta) crece en lugar de desbordar.
class ModuleCard extends StatelessWidget {
  const ModuleCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.onTap,
    this.conOndas = false,
    this.indiceEntrada,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback? onTap;

  /// Diseño con ondas, puntos y flecha (las tarjetas de la pantalla Compras).
  final bool conOndas;
  final int? indiceEntrada;

  static const double altoMinimo = 288;
  static const double altoMinimoConOndas = 282;

  /// Margen lateral de las pantallas con tarjetas de la variante y espacio
  /// entre ellas: iguales en todas, así las tarjetas miden lo mismo de ancho.
  static const double margenLateral = 20;
  static const double separacion = 24;

  static BoxDecoration decoracionIconoConOndas(BuildContext context) =>
      BoxDecoration(
        color: context.pal.campo(const Color(0xFFFADFDB)),
        borderRadius: BorderRadius.circular(13),
      );

  static Color colorIconoConOndas(BuildContext context) => context.pal.oscuro
      ? context.pal.texto(Colors.black87)
      : context.pal.rojo(const Color(0xFFA7282D));

  @override
  Widget build(BuildContext context) {
    final tarjeta = conOndas
        ? _ModuloEnMovimiento(tarjeta: this)
        : _buildTarjeta(context);
    final indice = indiceEntrada ?? (conOndas ? 0 : null);
    return indice == null
        ? tarjeta
        : TarjetaAnimada(
            indice: indice,
            pasoCascada: conOndas ? 80 : 70,
            memoria: (ModuleCard, title, conOndas),
            child: tarjeta,
          );
  }

  Widget _buildTarjeta(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: IntrinsicHeight(
        child: Container(
          constraints: const BoxConstraints(minHeight: altoMinimo),
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(25, 25, 18, 20),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: context.pal.tarjeta(PurchasesScreen.page),
            borderRadius: BorderRadius.circular(17),
            border: Border.all(
              color: context.pal.borde(Color(0xFFE8C7C4)),
              width: 1.5,
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                top: -72,
                right: -58,
                child: Container(
                  width: 164,
                  height: 164,
                  decoration: BoxDecoration(
                    color: context.pal.rojoSuave(Color(0xFFF2C9CA)),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: context.pal.campo(Color(0xFFEDE9E8)),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      icon,
                      color: context.pal.texto(Colors.black87),
                      size: 38,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    title,
                    style: GoogleFonts.poppins(
                      color: context.pal.texto(PurchasesScreen.ink),
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    description,
                    style: GoogleFonts.poppins(
                      color: context.pal.secundario(PurchasesScreen.muted),
                      fontSize: 19,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Variante con degradado, ondas, puntos, barra junto al título y flecha.
  Widget _buildConOndas(
    BuildContext context,
    _ModuloEnMovimientoState movimiento,
  ) {
    final pal = context.pal;
    final rojo = pal.rojo(const Color(0xFFA7282D));
    final sangria = _anchoBarra + _separacionBarra;
    final alto = altoComun(context);
    final texto = _distribuirTexto(context, title, description, alto);
    return IntrinsicHeight(
      child: Container(
        constraints: BoxConstraints(minHeight: alto),
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        // Compensa el borde claro más fino para conservar la posición del contenido.
        padding: pal.oscuro ? null : const EdgeInsets.all(_borde - 1),
        decoration: BoxDecoration(
          color: pal.oscuro ? null : const Color(0xFFFDF4EF),
          gradient: pal.oscuro
              ? const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [PaletaApp.tarjetaOscura, Color(0xFF2B1A1F)],
                )
              : null,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(
            color: pal.borde(const Color(0xFFF3D9D0)),
            width: pal.oscuro ? _borde : 1,
          ),
          boxShadow: pal.oscuro
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x1CB4655A),
                    blurRadius: 16,
                    offset: Offset(0, 6),
                  ),
                ],
        ),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _OndasPainter(
                    tenue: pal.oscuro,
                    ondas: movimiento.ondas,
                    puntos: movimiento.puntos,
                    reflejo: movimiento.reflejo,
                  ),
                ),
              ),
            ),
            Padding(
              // Márgenes iguales a los lados: la flecha queda al centro.
              padding: const EdgeInsets.fromLTRB(
                _relleno,
                _rellenoSuperior,
                _relleno,
                _rellenoInferior,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ScaleTransition(
                    scale: movimiento.icono,
                    child: Container(
                      width: _cuadroIcono,
                      height: _cuadroIcono,
                      decoration: decoracionIconoConOndas(context),
                      child: Icon(
                        icon,
                        color: colorIconoConOndas(context),
                        size: 38,
                      ),
                    ),
                  ),
                  const Spacer(),
                  SizedBox(height: _espacioIconoTitulo + texto.bajadaTitulo),
                  Row(
                    children: [
                      Container(
                        key: const ValueKey('barra-titulo'),
                        width: _anchoBarra,
                        height: 32,
                        decoration: BoxDecoration(
                          color: pal.rojo(const Color(0xFFBD1920)),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: _separacionBarra),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: texto.reservaTitulo),
                          child: Semantics(
                            container: true,
                            child: _titulo(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: _espacioTituloDescripcion),
                  Padding(
                    padding: EdgeInsets.only(
                      left: sangria,
                      right: texto.reservaDescripcion,
                    ),
                    child: Semantics(
                      container: true,
                      child: Text(
                        description,
                        style: _estiloDescripcion(context),
                      ),
                    ),
                  ),
                  const Spacer(),
                  const SizedBox(height: _espacioDescripcionFlecha),
                  _filaFlecha(
                    context,
                    rojo,
                    onTap == null ? null : movimiento.abrir,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Ancho disponible para el título y la descripción: la pantalla menos los
  /// márgenes de la lista y de la tarjeta, el borde y la barra.
  static double _anchoLienzo(BuildContext context) =>
      MediaQuery.sizeOf(context).width - 2 * margenLateral - 2 * _borde;

  static double _anchoTexto(BuildContext context) =>
      _anchoLienzo(context) - 2 * _relleno - _anchoBarra - _separacionBarra;

  /// Tamaño de [texto] como lo pintará [Text]: con el estilo que hereda del
  /// tema y la letra del sistema.
  static Size _medir(
    BuildContext context,
    String texto,
    TextStyle estilo, [
    double ancho = double.infinity,
  ]) {
    final medida = TextPainter(
      text: TextSpan(
        text: texto,
        style: DefaultTextStyle.of(context).style.merge(estilo),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: ancho);
    final tamano = medida.size;
    medida.dispose();
    return tamano;
  }

  /// Estilo del título; con varias palabras, si la más larga no cabe la letra
  /// se reduce lo necesario para no partirla.
  static TextStyle _estiloTitulo(BuildContext context, String titulo) {
    final estilo = GoogleFonts.poppins(
      color: context.pal.texto(PurchasesScreen.ink),
      fontSize: 28,
      fontWeight: FontWeight.w700,
      height: 1.25,
    );
    if (!titulo.contains(' ')) return estilo;
    final larga = titulo
        .split(' ')
        .reduce((a, b) => a.length >= b.length ? a : b);
    final ancho = _medir(context, larga, estilo).width;
    final disponible = _anchoTexto(context);
    if (ancho <= disponible) return estilo;
    // El 3 % de margen cubre el espaciado, que no se reduce con la letra.
    return estilo.copyWith(fontSize: 28 * disponible / ancho * 0.97);
  }

  static TextStyle _estiloDescripcion(BuildContext context) =>
      GoogleFonts.poppins(
        color: context.pal.secundario(PurchasesScreen.muted),
        fontSize: 18,
        height: 1.35,
      );

  /// Alto de TODAS las tarjetas de la variante en este celular (Compras,
  /// Producción y Ventas): el que necesita la de más texto. Depende del ancho
  /// de la pantalla y de la letra, no de cuántas tarjetas haya.
  static double altoComun(BuildContext context) {
    var alto = 0.0;
    for (final (titulo, descripcion) in _textosConOndas) {
      alto = math.max(
        alto,
        _distribuirTexto(
          context,
          titulo,
          descripcion,
          altoMinimoConOndas,
        ).altoNecesario,
      );
    }
    return alto > altoMinimoConOndas
        ? alto.ceilToDouble() + 2
        : altoMinimoConOndas;
  }

  static ({
    double reservaTitulo,
    double reservaDescripcion,
    double bajadaTitulo,
    double altoNecesario,
  })
  _distribuirTexto(
    BuildContext context,
    String titulo,
    String descripcion,
    double alto,
  ) {
    final lienzo = Size(_anchoLienzo(context), alto - 2 * _borde);
    final puntos = _OndasPainter.limitesPuntos(lienzo);
    final anchoTexto = _anchoTexto(context);
    final reserva = math.max(0.0, lienzo.width - _relleno - puntos.left + 12);
    final anchoReservado = anchoTexto - reserva;
    final estiloTitulo = _estiloTitulo(context, titulo);
    final variasPalabras = titulo.contains(' ');
    final medidaNatural = _medir(context, titulo, estiloTitulo);
    final medidaReservada = _medir(
      context,
      titulo,
      estiloTitulo,
      anchoReservado,
    );
    final medidaCompleta = variasPalabras
        ? _medir(context, titulo, estiloTitulo, anchoTexto)
        : medidaNatural;
    // Si el hueco fuerza tres líneas y el ancho completo admite dos,
    // el título puede bajar debajo de los puntos sin reducir la letra.
    final cabeTitulo =
        titulo
            .split(' ')
            .every(
              (palabra) =>
                  _medir(context, palabra, estiloTitulo).width <=
                  anchoReservado,
            ) &&
        (medidaReservada.height <= 2 * medidaNatural.height ||
            medidaCompleta.height > 2 * medidaNatural.height);
    final medidaTitulo = cabeTitulo ? medidaReservada : medidaCompleta;
    final altoFilaTitulo = math.max(32.0, medidaTitulo.height);

    const inicioTitulo = _rellenoSuperior + _cuadroIcono + _espacioIconoTitulo;
    final bajadaTitulo = cabeTitulo
        ? 0.0
        : math.max(0.0, puntos.bottom - inicioTitulo + 1);
    final inicioDescripcion =
        inicioTitulo +
        bajadaTitulo +
        altoFilaTitulo +
        _espacioTituloDescripcion;
    const pie = _espacioDescripcionFlecha + _ladoFlecha + _rellenoInferior;
    final estiloDescripcion = _estiloDescripcion(context);
    final altoDescripcionCompleta = _medir(
      context,
      descripcion,
      estiloDescripcion,
      anchoTexto,
    ).height;
    // Los dos Spacer se reparten el sobrante por igual.
    final sobrante = math.max(
      0.0,
      lienzo.height - inicioDescripcion - altoDescripcionCompleta - pie,
    );
    final reservaDescripcion = inicioDescripcion + sobrante / 2 < puntos.bottom
        ? reserva
        : 0.0;
    final altoCompleto = inicioDescripcion + altoDescripcionCompleta + pie;
    final distanciaPuntos = math.max(0.0, puntos.bottom - inicioDescripcion);
    // Con ancho completo, la mitad del espacio adicional queda sobre el título.
    final altoNecesario = distanciaPuntos == 0
        ? altoCompleto
        : math.min(
            altoCompleto + 2 * distanciaPuntos,
            inicioDescripcion +
                _medir(
                  context,
                  descripcion,
                  estiloDescripcion,
                  anchoReservado,
                ).height +
                pie,
          );
    return (
      reservaTitulo: cabeTitulo ? reserva : 0,
      reservaDescripcion: reservaDescripcion,
      bajadaTitulo: bajadaTitulo,
      altoNecesario: 2 * _borde + altoNecesario,
    );
  }

  /// Pares de texto de los tres hubs para medir cada tarjeta completa.
  static const _textosConOndas = [
    ('Compras', 'Consultar compras'),
    (
      'Insumos',
      'Control de inventario, stock bajo y actualización de unidades.',
    ),
    (
      'Proveedores',
      'Directorio de contactos, estados e historial de distribuidores.',
    ),
    (
      'Órdenes de producción',
      'Consultar, actualizar y cambiar estado de órdenes.',
    ),
    ('Productos', 'Consultar y actualizar productos.'),
    ('Gestión Clientes', 'Administrar base de clientes'),
    ('Gestión Ventas', 'Consulta y cambio de estado de pedidos'),
  ];

  /// Título de la variante: con varias palabras baja de línea; una sola se
  /// reduce si no cabe.
  Widget _titulo(BuildContext context) {
    final estilo = _estiloTitulo(context, title);
    if (title.contains(' ')) return Text(title, style: estilo);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      // Una línea también al calcular el alto, no solo al pintar.
      child: Text(title, style: estilo, maxLines: 1, softWrap: false),
    );
  }

  static const double _borde = 1.2;
  static const double _relleno = 16;
  static const double _rellenoSuperior = 18;
  static const double _rellenoInferior = 14;
  static const double _cuadroIcono = 54;
  static const double _espacioIconoTitulo = 6;
  static const double _espacioTituloDescripcion = 8;
  static const double _espacioDescripcionFlecha = 6;
  static const double _ladoFlecha = 54;

  static const double _anchoBarra = 4;
  static const double _separacionBarra = 14;

  /// Botón circular con la flecha entre dos líneas finas.
  Widget _filaFlecha(BuildContext context, Color rojo, VoidCallback? abrir) {
    final pal = context.pal;
    Widget linea() => Expanded(
      flex: 3,
      child: Container(
        height: 1.4,
        color: pal.oscuro ? const Color(0x66F27E98) : const Color(0xFFDCA29E),
      ),
    );
    return Row(
      children: [
        const Spacer(),
        linea(),
        const SizedBox(width: 14),
        _FlechaModulo(etiqueta: 'Abrir $title', rojo: rojo, onTap: abrir),
        const SizedBox(width: 14),
        linea(),
        const Spacer(),
      ],
    );
  }
}

class _ModuloEnMovimiento extends StatefulWidget {
  const _ModuloEnMovimiento({required this.tarjeta});

  final ModuleCard tarjeta;

  @override
  State<_ModuloEnMovimiento> createState() => _ModuloEnMovimientoState();
}

class _ModuloEnMovimientoState extends State<_ModuloEnMovimiento>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final _ondas = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );
  late final _puntos = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );
  late final _entrada = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: GamaDispositivo.baja ? 400 : 900),
  );
  late final _presion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );

  static final _pop = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.8,
        end: 1.08,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 65,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.08,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 35,
    ),
  ]);
  static final _rebote = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 0.98,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 35,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 0.98,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 65,
    ),
  ]);
  static const _quieto = AlwaysStoppedAnimation<double>(1);
  late final _escalaIcono = _entrada
      .drive(
        CurveTween(curve: Interval(0, GamaDispositivo.baja ? 1 : 400 / 900)),
      )
      .drive(_pop);
  late final _escalaTarjeta = _presion.drive(_rebote);

  Animation<double>? get ondas => _decoracion ? _ondas : null;
  Animation<double>? get puntos => _decoracion ? _puntos : null;
  Animation<double>? get reflejo => _decoracion ? _entrada : null;
  Animation<double> get icono =>
      _reducidas || !_programada ? _quieto : _escalaIcono;

  bool _rutaActiva = false;
  bool _primerPlano = true;
  bool _reducidas = false;
  bool _visible = false;
  bool _revisionPendiente = false;
  bool _programada = false;
  bool _abriendo = false;
  ScrollPosition? _scroll;
  Timer? _esperaEntrada;
  bool get _decoracion => !_reducidas && !GamaDispositivo.baja;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    final estado = binding.lifecycleState;
    _primerPlano = estado == null || estado == AppLifecycleState.resumed;
    binding.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducidas = MediaQuery.disableAnimationsOf(context);
    _rutaActiva =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        TickerMode.valuesOf(context).enabled;
    final scroll = Scrollable.maybeOf(context)?.position;
    if (scroll != _scroll) {
      _scroll?.removeListener(_revisarVisibilidad);
      _scroll = scroll?..addListener(_revisarVisibilidad);
    }
    final fin = TarjetaAnimada.finDeEntradaDe(context);
    if (!_reducidas && !_programada && fin != null) {
      _programada = true;
      _esperaEntrada = Timer(fin, () {
        if (!mounted) return;
        _esperaEntrada = null;
        if (_visible && _rutaActiva && _primerPlano && !_reducidas) {
          _entrada.forward();
        } else {
          _entrada.value = 1;
        }
      });
    }
    if (_reducidas && _programada) {
      _esperaEntrada?.cancel();
      _entrada.value = 1;
    }
    _sincronizarBucles();
    _revisarVisibilidad();
  }

  @override
  void didChangeMetrics() => _revisarVisibilidad();

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    _primerPlano = estado == AppLifecycleState.resumed;
    _sincronizarBucles();
    if (_primerPlano) _revisarVisibilidad();
  }

  void _revisarVisibilidad() {
    if (_revisionPendiente) return;
    _revisionPendiente = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _revisionPendiente = false;
      if (!mounted) return;
      final caja = context.findRenderObject();
      if (caja is RenderBox && caja.attached && caja.hasSize) {
        final RenderObject? viewport = RenderAbstractViewport.maybeOf(caja);
        final tieneViewport = viewport is RenderBox && viewport.hasSize;
        final origen = caja.localToGlobal(
          Offset.zero,
          ancestor: tieneViewport ? viewport : null,
        );
        final limites = tieneViewport
            ? viewport.size
            : MediaQuery.sizeOf(context);
        _visible =
            origen.isFinite &&
            (origen & caja.size).overlaps(Offset.zero & limites);
        _sincronizarBucles();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _sincronizarBucles() {
    if (_decoracion && _visible && _rutaActiva && _primerPlano) {
      if (!_ondas.isAnimating) _ondas.repeat();
      if (!_puntos.isAnimating) _puntos.repeat();
    } else {
      _ondas.stop();
      _puntos.stop();
    }
  }

  Future<void> abrir() async {
    if (_abriendo) return;
    if (!_decoracion) {
      widget.tarjeta.onTap?.call();
      return;
    }
    _abriendo = true;
    try {
      await _presion.forward(from: 0).orCancel;
    } on TickerCanceled {
      return;
    } finally {
      _abriendo = false;
    }
    if (mounted && _rutaActiva && _primerPlano) widget.tarjeta.onTap?.call();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll?.removeListener(_revisarVisibilidad);
    _esperaEntrada?.cancel();
    _ondas.dispose();
    _puntos.dispose();
    _entrada.dispose();
    _presion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
    scale: _decoracion ? _escalaTarjeta : _quieto,
    child: widget.tarjeta._buildConOndas(context, this),
  );
}

class _FlechaModulo extends StatefulWidget {
  const _FlechaModulo({
    required this.etiqueta,
    required this.rojo,
    required this.onTap,
  });

  final String etiqueta;
  final Color rojo;
  final VoidCallback? onTap;

  @override
  State<_FlechaModulo> createState() => _FlechaModuloState();
}

class _FlechaModuloState extends State<_FlechaModulo>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static final _dosSaltos = TweenSequence<double>([
    _salto(0, 5),
    _salto(5, 0),
    _salto(0, 5),
    _salto(5, 0),
  ]);

  static TweenSequenceItem<double> _salto(double desde, double hasta) =>
      TweenSequenceItem(
        tween: Tween(
          begin: desde,
          end: hasta,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      );

  late final _animacion =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 640),
      )..addStatusListener((estado) {
        if (estado == AnimationStatus.completed) _programarSalto();
      });
  Timer? _pausa;
  bool _visible = false;
  bool _primerPlano = true;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    final estado = binding.lifecycleState;
    _primerPlano = estado == null || estado == AppLifecycleState.resumed;
    binding.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final rutaVisible = ModalRoute.isCurrentOf(context) ?? true;
    final tickerActivo = TickerMode.valuesOf(context).enabled;
    _visible =
        rutaVisible &&
        tickerActivo &&
        !GamaDispositivo.baja &&
        !MediaQuery.disableAnimationsOf(context);
    _sincronizar();
  }

  @override
  void didUpdateWidget(covariant _FlechaModulo oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sincronizar();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _primerPlano = state == AppLifecycleState.resumed;
    _sincronizar();
  }

  void _sincronizar() {
    if (_visible && _primerPlano && widget.onTap != null) {
      if (!_animacion.isAnimating) _programarSalto();
    } else {
      _pausa?.cancel();
      _pausa = null;
      _animacion.reset();
    }
  }

  void _programarSalto() {
    _pausa ??= Timer(const Duration(milliseconds: 1800), () {
      _pausa = null;
      _animacion.forward(from: 0);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pausa?.cancel();
    _animacion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final circulo = Container(
      width: ModuleCard._ladoFlecha,
      height: ModuleCard._ladoFlecha,
      decoration: BoxDecoration(
        color: pal.superficie(Colors.white),
        shape: BoxShape.circle,
        border: Border.all(color: pal.borde(const Color(0xFFF3D9D0))),
        boxShadow: [
          BoxShadow(
            color: pal.sombra(const Color(0x33B4655A)),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          customBorder: const CircleBorder(),
          excludeFromSemantics: true,
          onTap: widget.onTap,
          highlightColor: widget.rojo.withValues(alpha: 0.12),
          splashColor: widget.rojo.withValues(alpha: 0.12),
          child: Center(
            child: AnimatedBuilder(
              animation: _animacion,
              child: Icon(Icons.arrow_forward, color: widget.rojo, size: 26),
              builder: (_, flecha) => Transform.translate(
                offset: Offset(_dosSaltos.evaluate(_animacion), 0),
                child: flecha,
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.onTap == null) return circulo;
    return Semantics(
      container: true,
      button: true,
      label: widget.etiqueta,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: Tooltip(message: widget.etiqueta, child: circulo),
    );
  }
}

/// Decoración de la variante con ondas: curvas rosadas en las esquinas y una
/// cuadrícula de puntos (3 × 4). Las medidas van en proporción al ancho.
class _OndasPainter extends CustomPainter {
  _OndasPainter({required this.tenue, this.ondas, this.puntos, this.reflejo})
    : super(repaint: Listenable.merge([ondas, puntos, reflejo]));

  final Animation<double>? ondas;
  final Animation<double>? puntos;
  final Animation<double>? reflejo;

  /// Modo oscuro: mismos dibujos, mucho más suaves.
  final bool tenue;

  Color get _claro => tenue ? const Color(0xFFFFC9D5) : const Color(0xFFF8D7D2);
  Color get _medio => tenue ? const Color(0xFFFF98AE) : const Color(0xFFF6CFCA);
  static const Color _fuerteOscuro = Color(0xFFF65F80);
  static const double _xPuntos = 0.765;
  static const double _yPuntos = 0.265;
  static const double _pasoPuntos = 0.047;
  static const double _radioPunto = 0.0085;

  static Rect limitesPuntos(Size size) => Rect.fromLTRB(
    size.width * (_xPuntos - _radioPunto),
    size.width * _yPuntos - size.width * _radioPunto,
    size.width * (_xPuntos + 3 * _pasoPuntos + _radioPunto),
    size.width * (_yPuntos + 2 * _pasoPuntos) + size.width * _radioPunto,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    var capa = 0;
    void onda(Color color, double opacidad, Path camino) {
      final esquina = switch (capa) {
        < 3 => Offset(w, 0),
        < 6 => Offset(0, h),
        _ => Offset(w, h),
      };
      final fase = (ondas?.value ?? 0) * 2 * math.pi;
      final ajuste = ondas == null ? 0.0 : math.sin(fase + capa * 0.65) * 0.018;
      capa++;
      canvas.save();
      canvas.translate(esquina.dx, esquina.dy);
      canvas.scale(1 + ajuste, 1 - ajuste);
      canvas.translate(-esquina.dx, -esquina.dy);
      canvas.drawPath(
        camino,
        Paint()
          ..isAntiAlias = true
          ..color = color.withValues(alpha: opacidad * (tenue ? 0.22 : 1)),
      );
      canvas.restore();
    }

    // Esquina superior derecha: tres capas, cada una más intensa.
    onda(
      _claro,
      0.55,
      Path()
        ..moveTo(w * 0.48, 0)
        ..cubicTo(w * 0.66, w * 0.15, w * 0.77, w * 0.01, w * 0.87, w * 0.19)
        ..cubicTo(w * 0.93, w * 0.31, w * 0.95, w * 0.35, w, w * 0.44)
        ..lineTo(w, 0)
        ..close(),
    );
    onda(
      _medio,
      0.6,
      Path()
        ..moveTo(w * 0.61, 0)
        ..cubicTo(w * 0.72, w * 0.11, w * 0.82, w * 0.01, w * 0.89, w * 0.13)
        ..cubicTo(w * 0.93, w * 0.21, w * 0.96, w * 0.23, w, w * 0.29)
        ..lineTo(w, 0)
        ..close(),
    );
    onda(
      tenue ? _fuerteOscuro : const Color(0xFFCB4441),
      tenue ? 0.85 : 1,
      Path()
        ..moveTo(w * 0.76, 0)
        ..cubicTo(w * 0.85, w * 0.03, w * 0.86, w * 0.10, w, w * 0.17)
        ..lineTo(w, 0)
        ..close(),
    );

    // Esquina inferior izquierda.
    onda(
      _claro,
      0.6,
      Path()
        ..moveTo(0, h - w * 0.34)
        ..cubicTo(
          w * 0.09,
          h - w * 0.23,
          w * 0.17,
          h - w * 0.23,
          w * 0.25,
          h - w * 0.13,
        )
        ..cubicTo(w * 0.33, h - w * 0.04, w * 0.41, h - w * 0.05, w * 0.50, h)
        ..lineTo(0, h)
        ..close(),
    );
    onda(
      _medio,
      0.65,
      Path()
        ..moveTo(0, h - w * 0.23)
        ..cubicTo(
          w * 0.10,
          h - w * 0.14,
          w * 0.17,
          h - w * 0.12,
          w * 0.23,
          h - w * 0.07,
        )
        ..cubicTo(w * 0.28, h - w * 0.03, w * 0.31, h - w * 0.01, w * 0.35, h)
        ..lineTo(0, h)
        ..close(),
    );
    onda(
      tenue ? _fuerteOscuro : const Color(0xFFF3C4BD),
      tenue ? 0.7 : 1,
      Path()
        ..moveTo(0, h - w * 0.12)
        ..cubicTo(w * 0.07, h - w * 0.09, w * 0.11, h - w * 0.03, w * 0.19, h)
        ..lineTo(0, h)
        ..close(),
    );

    // Remate pequeño abajo a la derecha, como en la referencia.
    onda(
      _claro,
      0.6,
      Path()
        ..moveTo(w, h - w * 0.23)
        ..cubicTo(
          w * 0.93,
          h - w * 0.13,
          w * 0.87,
          h - w * 0.12,
          w * 0.81,
          h - w * 0.05,
        )
        ..cubicTo(w * 0.78, h - w * 0.01, w * 0.74, h, w * 0.70, h)
        ..lineTo(w, h)
        ..close(),
    );
    onda(
      _medio,
      0.6,
      Path()
        ..moveTo(w, h - w * 0.13)
        ..cubicTo(w * 0.95, h - w * 0.07, w * 0.91, h - w * 0.05, w * 0.86, h)
        ..lineTo(w, h)
        ..close(),
    );

    _pintarReflejo(canvas, size);

    // Puntos: 3 filas por 4 columnas, bajo la onda de arriba.
    final punto = Paint()..isAntiAlias = true;
    final color = tenue
        ? _fuerteOscuro.withValues(alpha: 0.35)
        : const Color(0xFFCA5350);
    for (var fila = 0; fila < 3; fila++) {
      for (var columna = 0; columna < 4; columna++) {
        final fase =
            ((puntos?.value ?? 0) - (fila + columna) * 0.09) * 2 * math.pi;
        final brillo = math.pow(math.max(0, math.cos(fase)), 4).toDouble();
        punto.color = color.withValues(
          alpha: color.a * (puntos == null ? 1 : 0.82 + 0.18 * brillo),
        );
        canvas.drawCircle(
          Offset(
            w * _xPuntos + columna * w * _pasoPuntos,
            w * _yPuntos + fila * w * _pasoPuntos,
          ),
          w * _radioPunto,
          punto,
        );
      }
    }
  }

  void _pintarReflejo(Canvas canvas, Size size) {
    final avance = reflejo?.value ?? 0;
    if (avance <= 0 || avance >= 1) return;
    final ancho = size.width * 0.34;
    final inclinacion = size.height * 0.45;
    final x =
        -ancho - inclinacion + avance * (size.width + 2 * ancho + inclinacion);
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipRect(rect);
    canvas.transform((Matrix4.identity()..setEntry(0, 1, -0.45)).storage);
    final franja = Rect.fromLTWH(x + inclinacion, 0, ancho, size.height);
    canvas.drawRect(
      franja,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            Colors.white.withValues(alpha: tenue ? 0.18 : 0.35),
            Colors.transparent,
          ],
        ).createShader(franja),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OndasPainter oldDelegate) =>
      oldDelegate.tenue != tenue ||
      oldDelegate.ondas != ondas ||
      oldDelegate.puntos != puntos ||
      oldDelegate.reflejo != reflejo;
}
