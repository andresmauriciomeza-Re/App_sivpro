import 'package:material_ui/material_ui.dart';
import '../../shared/tarjeta_animada.dart';
import '../../shared/tiempo_real.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../auth/auth_service.dart';
import '../../auth/permisos.dart';
import '../../network/api_exception.dart';
import '../../shared/app_header.dart';
import '../../shared/cuerpo_con_encabezado.dart';
import '../../shared/initials.dart';
import '../../shared/gama_dispositivo.dart';
import '../../shared/pending_sales_service.dart';
import '../../theme/app_colors.dart';
import '../services/indicators_service.dart';
import '../services/insumos_repository.dart';
import '../../shared/formato.dart';
import '../services/ventas_repository.dart';
import '../widgets/production_summary_card.dart';
import '../widgets/summary_cards_grid.dart';
import 'purchases_screen.dart';
import '../../theme/paleta_app.dart';

/// Saludo de las dos variantes de Inicio del panel.
class SaludoInicioPanel extends StatefulWidget {
  const SaludoInicioPanel({super.key});

  @visibleForTesting
  static DateTime Function() reloj = DateTime.now;

  @override
  State<SaludoInicioPanel> createState() => _SaludoInicioPanelState();
}

class _SaludoInicioPanelState extends State<SaludoInicioPanel>
    with
        SingleTickerProviderStateMixin,
        WidgetsBindingObserver,
        AutomaticKeepAliveClientMixin<SaludoInicioPanel> {
  late final _entrada = AnimationController(vsync: this, value: 1);
  static final _mano = TweenSequence<double>([
    for (final (desde, hasta) in [
      (0.0, 0.24),
      (0.24, -0.20),
      (-0.20, 0.24),
      (0.24, -0.20),
      (-0.20, 0.16),
      (0.16, 0.0),
    ])
      TweenSequenceItem(
        tween: Tween(
          begin: desde,
          end: hasta,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
  ]);

  bool _visible = false;
  bool _primerPlano = true;
  bool _pendiente = false;
  bool _soloFade = false;
  late String _saludo;

  @override
  bool get wantKeepAlive => true;

  String _saludoLocal() {
    final hora = SaludoInicioPanel.reloj().hour;
    return switch (hora) {
      >= 5 && < 12 => 'Buenos días',
      >= 12 && < 19 => 'Buenas tardes',
      _ => 'Buenas noches',
    };
  }

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    final estado = binding.lifecycleState;
    _primerPlano = estado == null || estado == AppLifecycleState.resumed;
    _saludo = _saludoLocal();
    binding.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _soloFade = GamaDispositivo.baja || MediaQuery.disableAnimationsOf(context);
    // Un menú emergente deja Inicio visible y no cuenta como otra entrada.
    final visible = TickerMode.valuesOf(context).enabled;
    if (_visible == visible) return;
    _visible = visible;
    _pendiente = visible;
    if (visible) {
      _saludo = _saludoLocal();
      _animarEntrada();
    } else {
      _entrada.value = 1;
    }
  }

  void _animarEntrada() {
    if (!_pendiente || !_primerPlano) return;
    _pendiente = false;
    _entrada.duration = Duration(milliseconds: _soloFade ? 180 : 1550);
    _entrada.forward(from: 0);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _primerPlano = state == AppLifecycleState.resumed;
    if (!_visible) return;
    if (_primerPlano) {
      final saludo = _saludoLocal();
      if (_saludo != saludo) setState(() => _saludo = saludo);
      _animarEntrada();
    } else {
      _entrada.value = 1;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _entrada.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final nombre = AuthService.instance.currentFirstName;
    final texto = nombre.isEmpty ? '¡$_saludo!' : '¡$_saludo, $nombre!';
    final estilo = GoogleFonts.montserrat(
      color: context.pal.texto(AppColors.ink),
      fontSize: 25,
    );
    const finFade = 400 / 1550;
    return Semantics(
      label: '$texto 👋',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: AnimatedBuilder(
          animation: _entrada,
          builder: (context, _) {
            final progreso = _entrada.value;
            final fade = Interval(
              0,
              _soloFade ? 1 : finFade,
              curve: Curves.easeOut,
            ).transform(progreso);
            final onda = _soloFade
                ? 0.0
                : _mano.transform(
                    const Interval(finFade, 1).transform(progreso),
                  );
            return Opacity(
              opacity: fade,
              child: Transform.translate(
                offset: Offset(0, _soloFade ? 0 : 8 * (1 - fade)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(texto, maxLines: 1, style: estilo),
                    const SizedBox(width: 6),
                    Transform.rotate(
                      angle: onda,
                      alignment: Alignment.bottomCenter,
                      child: Text('👋', style: estilo),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  static const Color red = AppColors.red;
  static const Color ink = AppColors.ink;
  static const Color muted = AppColors.muted;
  static const Color page = AppColors.page;

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen>
    with VistaTiempoReal<AdminDashboardScreen> {
  List<Venta> _ventas = const [];
  bool _ventasLoading = false;
  String? _ventasError;
  bool _ventasProhibidas = false;

  List<Insumo> _insumos = const [];
  bool _insumosLoading = false;
  String? _insumosError;
  bool _insumosProhibidos = false;

  /// Cambia al refrescar para que la tarjeta de producción se vuelva a cargar.
  int _refreshTick = 0;
  final _entradasRecientes = EntradasTarjetas();

  Color get red => AdminDashboardScreen.red;
  Color get ink => AdminDashboardScreen.ink;
  Color get muted => AdminDashboardScreen.muted;
  Color get page => AdminDashboardScreen.page;

  final _auth = AuthService.instance;
  late var _fuentes = _permisosVigentes;
  ({bool ventas, bool insumos, bool produccion, bool indicadores})
  get _permisosVigentes => (
    ventas: Permisos.ventas,
    insumos: Permisos.comprasInsumos,
    produccion: Permisos.produccionOrdenes,
    indicadores: Permisos.indicadores,
  );

  bool get _puedeVentas => _fuentes.ventas;
  bool get _puedeInsumos => _fuentes.insumos;
  bool get _hayFuentes =>
      _fuentes.indicadores || _fuentes.insumos || _fuentes.produccion;

  @override
  void initState() {
    super.initState();
    _auth.addListener(_actualizarPermisos);
    _loadAll();
    escucharCambios({'ventas', 'insumos'}, () => _loadAll(silenciosa: true));
  }

  void _actualizarPermisos() {
    final nuevas = _permisosVigentes;
    final anteriores = _fuentes;
    if (nuevas == anteriores) return;
    final cambioVentas = nuevas.ventas != anteriores.ventas;
    final cambioInsumos = nuevas.insumos != anteriores.insumos;
    setState(() {
      _fuentes = nuevas;
      if (cambioVentas) {
        _ventas = const [];
        _ventasLoading = nuevas.ventas;
        _ventasError = null;
        _ventasProhibidas = false;
      }
      if (cambioInsumos) {
        _insumos = const [];
        _insumosLoading = nuevas.insumos;
        _insumosError = null;
        _insumosProhibidos = false;
      }
    });
    if ((cambioVentas && nuevas.ventas) || (cambioInsumos && nuevas.insumos)) {
      consultarUnaVez(
        () => Future.wait([
          if (cambioVentas && nuevas.ventas) _loadVentas(),
          if (cambioInsumos && nuevas.insumos) _loadInsumos(),
        ]),
      );
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_actualizarPermisos);
    super.dispose();
  }

  Future<void> _loadAll({bool silenciosa = false}) => consultarUnaVez(
    () => Future.wait([
      _loadVentas(silenciosa: silenciosa),
      _loadInsumos(silenciosa: silenciosa),
    ]),
  );

  Future<void> _refresh() async {
    setState(() => _refreshTick++);
    await _loadAll();
  }

  Future<void> _loadVentas({bool silenciosa = false}) async {
    if (!_puedeVentas) return;
    if (!silenciosa) {
      setState(() {
        _ventasLoading = true;
        _ventasError = null;
      });
    }
    try {
      final ventas = await VentasRepository.instance.listar();
      if (!_puedeVentas || !aceptarRecarga(silenciosa)) return;
      PendingSalesService.instance.actualizarDesde(ventas);
      setState(() {
        _ventas = ventas;
        _ventasProhibidas = false;
        _ventasLoading = false;
        _ventasError = null;
      });
    } catch (error) {
      if (!_puedeVentas || !aceptarRecarga(silenciosa)) return;
      final prohibidas = error is ApiException && error.statusCode == 403;
      setState(() {
        _ventasLoading = false;
        _ventasProhibidas = prohibidas;
        _ventasError = prohibidas
            ? 'No tienes autorización para consultar las ventas.'
            : error is ApiException
            ? error.message
            : 'No se pudieron cargar las ventas.';
      });
    }
  }

  Future<void> _loadInsumos({bool silenciosa = false}) async {
    if (!_puedeInsumos) return;
    if (!silenciosa) {
      setState(() {
        _insumosLoading = true;
        _insumosError = null;
      });
    }
    try {
      final insumos = await InsumosRepository.instance.listar(estado: true);
      if (!_puedeInsumos || !aceptarRecarga(silenciosa)) return;
      setState(() {
        _insumos = insumos;
        _insumosProhibidos = false;
        _insumosLoading = false;
        _insumosError = null;
      });
    } catch (error) {
      if (!_puedeInsumos || !aceptarRecarga(silenciosa)) return;
      final prohibidos = error is ApiException && error.statusCode == 403;
      setState(() {
        _insumosLoading = false;
        _insumosProhibidos = prohibidos;
        _insumosError = prohibidos
            ? 'No tienes autorización para consultar los insumos.'
            : error is ApiException
            ? error.message
            : 'No se pudieron cargar los insumos.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pal.fondoPanel,
      bottomNavigationBar: _buildBottomNavigation(context),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: CuerpoConEncabezado(
                encabezado: _buildHeader(),
                child: RefreshIndicator(
                  onRefresh: _refresh,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(18, 26, 18, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SaludoInicioPanel(),
                        const SizedBox(height: 4),
                        Text(
                          'Resumen del día — ${fechaLargaBogota()}',
                          style: GoogleFonts.poppins(
                            color: context.pal.secundario(muted),
                            fontSize: 15,
                          ),
                        ),
                        if (!_hayFuentes)
                          _avisoSinFuentes()
                        else if (_fuentes.indicadores) ...[
                          const SizedBox(height: 22),
                          TarjetaAnimada(
                            key: const ValueKey('indicadores'),
                            indice: 0,
                            child: _buildIndicatorsButton(),
                          ),
                        ],
                        ..._buildSummarySection(),
                        // Solo con Producción › Orden de Producción › Ver: sin
                        // permiso no se monta la tarjeta ni se llama al backend.
                        if (_fuentes.produccion)
                          TarjetaAnimada(
                            key: const ValueKey('resumen-produccion'),
                            indice:
                                (_fuentes.indicadores ? 1 : 0) +
                                _cantidadTarjetasResumen,
                            child: ProductionSummaryCard(recarga: _refreshTick),
                          ),
                        ..._buildRecentSection(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avisoSinFuentes() => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 22),
    padding: const EdgeInsets.all(18),
    decoration: _cardDecoration(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Resumen del día',
          style: GoogleFonts.poppins(
            color: context.pal.texto(ink),
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        _mensajeResumen(
          'No tienes indicadores disponibles con los permisos asignados.',
        ),
      ],
    ),
  );

  Widget _mensajeResumen(String texto) => Text(
    texto,
    style: GoogleFonts.poppins(
      color: context.pal.secundario(muted),
      fontSize: 14,
    ),
  );

  /// Acceso a la pantalla de Indicadores.
  Widget _buildIndicatorsButton() => ToqueTarjeta(
    builder: (_, _) => _buildAccesoButton(
      Icons.insights_outlined,
      'Ver indicadores',
      () => openIndicators(context),
    ),
  );

  /// Botón de acceso a una pantalla desde el Dashboard.
  Widget _buildAccesoButton(IconData icono, String texto, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          color: context.pal.tarjeta(page),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.pal.borde(Color(0xFFE5BDB9))),
        ),
        child: Row(
          children: [
            Icon(icono, color: context.pal.rojo(red), size: 30),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                texto,
                style: GoogleFonts.poppins(
                  color: context.pal.texto(ink),
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Icon(
              Icons.arrow_forward_ios,
              color: context.pal.secundario(muted),
              size: 18,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() =>
      AppHeader(title: 'La Sirena Pizza', initials: currentUserInitials());

  // ------------------------------------------------------------ resumen

  int get _cantidadTarjetasResumen =>
      (_puedeVentas && !_ventasProhibidas ? 3 : 0) +
      (_puedeInsumos && !_insumosProhibidos ? 1 : 0);

  /// Tarjetas con datos reales. Cada fuente solo aparece si el usuario tiene
  /// su permiso de lectura; no hay cifras de ejemplo.
  List<Widget> _buildSummarySection() {
    final mostrarVentas = _puedeVentas && !_ventasProhibidas;
    final mostrarInsumos = _puedeInsumos && !_insumosProhibidos;
    if (!_puedeVentas && !_puedeInsumos) return const [];

    final hoy = diaBogotaTexto();
    final completadasHoy = ventasCompletadas(
      _ventas,
    ).where((v) => fechaDeVenta(v) == hoy).toList();
    final totalHoy = completadasHoy.fold<double>(0, (s, v) => s + v.monto);
    final bajoMinimo = _insumos.where((i) => i.estado && i.bajoMinimo).length;

    final ventasListas = !_ventasLoading && _ventasError == null;
    final insumosListos = !_insumosLoading && _insumosError == null;

    // Tocar abre el módulo con el mismo mecanismo del menú. Ventas exige
    // Ventas › Ventas › Ver e Insumos, Compras › Insumos › Ver; sin permiso la
    // tarjeta queda sin efecto de toque.
    VoidCallback? abrirVentas(EstadoVenta estado) => Permisos.ventas
        ? () => openSalesManagement(context, estado: estado)
        : null;
    final VoidCallback? abrirInsumos = Permisos.comprasInsumos
        ? () => openSupplies(context)
        : null;

    final cards = <Widget>[
      if (mostrarVentas) ...[
        SummaryCard(
          key: const ValueKey('ventas'),
          icon: Icons.attach_money,
          title: 'Ventas completadas hoy',
          value: ventasListas ? formatCop(totalHoy.round()) : '—',
          numero: ventasListas ? totalHoy.round() : null,
          formatearNumero: formatCop,
          highlight: true,
          onTap: abrirVentas(EstadoVenta.completado),
        ),
        SummaryCard(
          key: const ValueKey('pedidos'),
          icon: Icons.local_pizza_outlined,
          title: 'Pedidos completados hoy',
          value: ventasListas ? '${completadasHoy.length}' : '—',
          numero: ventasListas ? completadasHoy.length : null,
          onTap: abrirVentas(EstadoVenta.completado),
        ),
        ValueListenableBuilder<int>(
          key: const ValueKey('por-verificar'),
          valueListenable: PendingSalesService.instance.count,
          builder: (context, count, _) => SummaryCard(
            icon: Icons.schedule_outlined,
            title: 'Ventas por verificar',
            value: ventasListas ? '$count' : '—',
            numero: ventasListas ? count : null,
            onTap: abrirVentas(EstadoVenta.porVerificar),
          ),
        ),
      ],
      if (mostrarInsumos)
        SummaryCard(
          key: const ValueKey('insumos'),
          icon: Icons.inventory_2_outlined,
          title: 'Insumos en nivel mínimo',
          value: insumosListos ? '$bajoMinimo' : '—',
          numero: insumosListos ? bajoMinimo : null,
          warning: insumosListos && bajoMinimo > 0,
          onTap: abrirInsumos,
        ),
    ];

    return [
      const SizedBox(height: 28),
      if ((_puedeVentas && _ventasLoading) ||
          (_puedeInsumos && _insumosLoading))
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: LinearProgressIndicator(minHeight: 2),
        ),
      if (_puedeVentas && _ventasError != null)
        _errorRow(_ventasError!, () => consultarUnaVez(_loadVentas)),
      if (_puedeInsumos && _insumosError != null)
        _errorRow(_insumosError!, () => consultarUnaVez(_loadInsumos)),
      if (mostrarVentas && ventasListas && _ventas.isEmpty)
        _mensajeResumen('No hay registros de ventas.'),
      if (mostrarInsumos && insumosListos && _insumos.isEmpty)
        _mensajeResumen('No hay insumos disponibles.'),
      if (cards.isNotEmpty)
        SummaryCardsGrid(
          key: const ValueKey('resumen'),
          cards: cards,
          indiceEntrada: _fuentes.indicadores ? 1 : 0,
        ),
    ];
  }

  Widget _errorRow(String message, VoidCallback onRetry) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.poppins(
                color: context.pal.rojo(red),
                fontSize: 14,
              ),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Reintentar')),
        ],
      ),
    );
  }

  // --------------------------------------------------- actividad reciente

  /// Las 5 ventas más recientes (el backend las entrega de la más nueva a la
  /// más antigua). Solo con permiso de ventas.
  List<Widget> _buildRecentSection() {
    if (!_puedeVentas || _ventasError != null || _ventas.isEmpty) {
      return const [];
    }
    final recientes = _ventas.take(5).toList();
    _entradasRecientes.actualizar(
      _ventas.map((v) => v.id),
      recientes.map((v) => v.id),
    );
    final indice =
        (_fuentes.indicadores ? 1 : 0) +
        _cantidadTarjetasResumen +
        (_fuentes.produccion ? 1 : 0);
    return [
      const SizedBox(height: 34),
      // "Ver todos" baja a otra línea si no cabe junto al título.
      SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(
              'Actividad reciente',
              style: GoogleFonts.poppins(
                color: context.pal.texto(ink),
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            GestureDetector(
              onTap: () => openSalesManagement(context),
              child: Text(
                'Ver todos  →',
                style: GoogleFonts.poppins(
                  color: context.pal.texto(ink),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      for (final (i, venta) in recientes.indexed)
        _entradasRecientes.tarjeta(
          venta.id,
          indice + i,
          _buildRecentSale(venta),
        ),
    ];
  }

  Widget _buildRecentSale(Venta sale) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sale.codigo,
                  style: GoogleFonts.poppins(
                    color: context.pal.texto(ink),
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  sale.clienteNombre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: context.pal.secundario(muted),
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatCop(sale.monto.round()),
                style: GoogleFonts.poppins(
                  color: context.pal.texto(ink),
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                sale.estadoLabel,
                style: GoogleFonts.poppins(
                  color: context.pal.secundario(muted),
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNavigation(BuildContext context) =>
      const ModuleBottomNav(selected: 0);

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: context.pal.tarjeta(page),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: context.pal.borde(Color(0xFFE8DDDB))),
      boxShadow: [
        BoxShadow(
          color: context.pal.sombra(Color(0x0A000000)),
          blurRadius: 3,
          offset: Offset(0, 1),
        ),
      ],
    );
  }
}
