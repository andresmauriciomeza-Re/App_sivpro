part of '../purchases_screen.dart';

const _supplyTipos = <String>['Insumo', 'Producto insumo'];

/// Pantalla de Insumos para abrirla desde fuera de la biblioteca (por ejemplo
/// al tocar la notificación de stock mínimo).
Widget insumosScreen() => const _SupplyManagementScreen();

/// Insumos: consulta de existencias (solo lectura en el móvil).
class _SupplyManagementScreen extends StatefulWidget {
  const _SupplyManagementScreen();

  @override
  State<_SupplyManagementScreen> createState() =>
      _SupplyManagementScreenState();
}

class _SupplyManagementScreenState extends State<_SupplyManagementScreen>
    with VistaTiempoReal<_SupplyManagementScreen> {
  String _query = '';
  String? _tipoFilter; // null = todos
  bool? _estadoFilter; // null = todos
  List<Insumo> _supplies = const [];
  Map<int, _StockReading> _readings = const {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    escucharCambios(
      {'insumos'},
      () => _load(silent: true, silenciosa: true),
      soloVisible: true,
    );
  }

  Future<void> _load({bool silent = false, bool silenciosa = false}) =>
      consultarUnaVez(() async {
        if (!silent) {
          setState(() {
            _loading = true;
            _error = null;
          });
        }
        try {
          final supplies = await InsumosRepository.instance.listar();
          unawaited(NotificacionesLocal.instance.desdeInsumos(supplies));
          if (!aceptarRecarga(silenciosa)) return;
          setState(() {
            _readings = {
              for (final supply in supplies)
                supply.id: _StockReading(supply, _readings[supply.id]),
            };
            _supplies = supplies;
            _loading = false;
            _error = null;
          });
        } catch (error) {
          if (!mounted) return;
          if (error is ApiException && error.statusCode == 403) {
            setState(() {
              _supplies = const [];
              _readings = const {};
              _loading = false;
              _error = error.message;
            });
            return;
          }
          if (silenciosa) return;
          final message = error is ApiException
              ? error.message
              : 'No se pudieron cargar los insumos.';
          if (silent && _supplies.isNotEmpty) {
            ScaffoldMessenger.of(
              context,
            ).mostrarMensaje(message, tipo: TipoMensaje.error);
          } else {
            setState(() {
              _loading = false;
              _error = message;
            });
          }
        }
      });

  @override
  Widget build(BuildContext context) {
    final emptyCount = _supplies.where((s) => s.agotado).length;
    final lowCount = _supplies.where((s) => s.bajoMinimo && !s.agotado).length;

    final filteredSupplies = _supplies.where((supply) {
      if (_tipoFilter != null && supply.tipo != _tipoFilter) return false;
      if (_estadoFilter != null && supply.estado != _estadoFilter) {
        return false;
      }
      return matchesSearchQuery(_query, [
        supply.codigo,
        supply.nombre,
        supply.categoriaNombre ?? '',
      ]);
    }).toList();

    return Scaffold(
      backgroundColor: context.pal.fondoPanel,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: CuerpoConEncabezado(
                encabezado: _buildHeader(context),
                child: RefreshIndicator(
                  onRefresh: () => _load(silent: true),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(17, 20, 17, 24),
                    children: [
                      Text(
                        'Insumos',
                        style: GoogleFonts.montserrat(
                          color: context.pal.texto(PurchasesScreen.ink),
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: TarjetaAnimada(
                              indice: 0,
                              child: _summaryChip(
                                '${_supplies.length}',
                                'Total insumos',
                                context.pal.borde(Color(0xFFE8C7C4)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _summaryChip(
                              '$lowCount',
                              'En o bajo el mínimo',
                              context.pal.avisoFondo(Color(0xFFF5D9A5)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _summaryChip(
                              '$emptyCount',
                              'Agotados',
                              context.pal.errorFondo(Color(0xFFF4C8CF)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      AppSearchField(
                        hint: 'Buscar por código, nombre o categoría...',
                        onChanged: (value) => setState(() => _query = value),
                      ),
                      const SizedBox(height: 14),
                      _buildFilters(),
                      const SizedBox(height: 14),
                      const _StockBarLegend(),
                      const SizedBox(height: 16),
                      ..._buildContent(filteredSupplies),
                    ],
                  ),
                ),
              ),
            ),
            _suppliesBottomNavigation(context),
          ],
        ),
      ),
    );
  }

  final _entradas = EntradasTarjetas();

  List<Widget> _buildContent(List<Insumo> filtered) {
    _entradas.actualizar(_supplies.map((e) => e.id), filtered.map((e) => e.id));
    if (_loading) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_error != null) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: Column(
            children: [
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  color: context.pal.secundario(PurchasesScreen.muted),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _load,
                style: FilledButton.styleFrom(
                  backgroundColor: context.pal.rojoBoton(PurchasesScreen.red),
                ),
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      ];
    }
    if (filtered.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: Center(
            child: Text(
              'No se encontraron insumos',
              style: GoogleFonts.poppins(
                color: context.pal.secundario(PurchasesScreen.muted),
                fontSize: 14,
              ),
            ),
          ),
        ),
      ];
    }
    return [
      for (final (i, supply) in filtered.indexed) ...[
        _entradas.tarjeta(
          supply.id,
          i + 1,
          ToqueTarjeta(
            builder: (context, presion) =>
                _buildSupplyCard(context, supply, presion),
          ),
        ),
        const SizedBox(height: 16),
      ],
    ];
  }

  Widget _buildFilters() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _filterChip(
              'Todos los tipos',
              _tipoFilter == null,
              () => setState(() => _tipoFilter = null),
            ),
            for (final tipo in _supplyTipos)
              _filterChip(
                tipo,
                _tipoFilter == tipo,
                () => setState(() => _tipoFilter = tipo),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _filterChip(
              'Todos',
              _estadoFilter == null,
              () => setState(() => _estadoFilter = null),
            ),
            _filterChip(
              'Activos',
              _estadoFilter == true,
              () => setState(() => _estadoFilter = true),
            ),
            _filterChip(
              'Inactivos',
              _estadoFilter == false,
              () => setState(() => _estadoFilter = false),
            ),
          ],
        ),
      ],
    );
  }

  Widget _filterChip(String label, bool selected, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? context.pal.rojoBoton(PurchasesScreen.red)
              : context.pal.tarjeta(PurchasesScreen.page),
          border: Border.all(
            color: selected
                ? context.pal.rojo(PurchasesScreen.red)
                : context.pal.borde(AppColors.cardBorder),
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: GoogleFonts.poppins(
            color: selected
                ? Colors.white
                : context.pal.texto(PurchasesScreen.ink),
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return AppHeader(
      title: 'La Sirena Pizza',
      onBack: () => Navigator.of(context).pop(),
      initials: currentUserInitials(),
    );
  }

  Widget _summaryChip(String count, String label, Color borderColor) {
    final isWarning = label == 'En o bajo el mínimo';
    final isEmpty = label == 'Agotados';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: isWarning
            ? context.pal.avisoFondo(Color(0xFFFFF3DF))
            : isEmpty
            ? context.pal.errorFondo(Color(0xFFFFE8EB))
            : context.pal.tarjeta(PurchasesScreen.page),
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(24),
      ),
      child: RichText(
        text: TextSpan(
          style: GoogleFonts.poppins(
            color: isWarning
                ? context.pal.avisoTexto(Color(0xFFB65D0A))
                : isEmpty
                ? context.pal.rojo(PurchasesScreen.red)
                : context.pal.texto(PurchasesScreen.ink),
            fontSize: 12,
          ),
          children: [
            TextSpan(
              text: '$count ',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(text: label),
          ],
        ),
      ),
    );
  }

  Widget _buildSupplyCard(BuildContext context, Insumo supply, double presion) {
    final reading = _readings[supply.id]!;
    final level = _SupplyLevel.of(supply);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _SupplyDetailScreen(reading: reading),
        ),
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
        decoration: BoxDecoration(
          color: context.pal.tarjeta(Colors.white),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: context.pal.borde(Color(0xFFE1D8D6))),
          boxShadow: [
            BoxShadow(
              color: reducirSombra(
                context.pal.sombra(Color(0x0D000000)),
                presion,
              ),
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${supply.codigo} · ${supply.categoriaNombre ?? 'Sin categoría'}',
                  style: GoogleFonts.poppins(
                    color: context.pal.secundario(PurchasesScreen.muted),
                    fontSize: 12,
                  ),
                ),
                _SupplyLevelBadge(level: level),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              supply.nombre,
              style: GoogleFonts.poppins(
                color: context.pal.texto(PurchasesScreen.ink),
                fontSize: 19,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '${supply.tipo} • Unidad: ${supply.unidadMedida}'
              ' • ${supply.estado ? 'Activo' : 'Inactivo'}',
              style: GoogleFonts.poppins(
                color: context.pal.secundario(PurchasesScreen.muted),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 12),
            _StockSummary(reading: reading),
          ],
        ),
      ),
    );
  }
}

/// La lectura anterior vive en la vista, incluso si se filtra la tarjeta.
class _StockReading {
  factory _StockReading(Insumo supply, [_StockReading? previous]) {
    if (previous?.supply.unidadMedida != supply.unidadMedida) previous = null;
    final required = math.max(
      0.0,
      math.max(supply.stockActual, supply.stockMinimo),
    );
    final priorScale = previous?.limit ?? 0.0;
    final limit = priorScale > 0 && priorScale >= required
        ? priorScale
        : _roundedLimit(required);
    final difference = previous == null
        ? 0.0
        : supply.stockActual - previous.supply.stockActual;
    return _StockReading._(
      supply,
      limit,
      difference == 0 || !difference.isFinite ? null : difference,
    );
  }

  const _StockReading._(this.supply, this.limit, this.change);

  final Insumo supply;
  final double limit;
  final double? change;

  static double _roundedLimit(double required) {
    if (required == 0) return 1;
    final target = required * 1.1;
    if (!target.isFinite) return required;
    final magnitude = math
        .pow(10, (math.log(target) / math.ln10).floor())
        .toDouble();
    if (magnitude == 0) return target;
    for (final step in [1, 2, 2.5, 3, 4, 5, 6, 8, 10]) {
      final candidate = step * magnitude;
      if (candidate >= target) return candidate.isFinite ? candidate : target;
    }
    return target;
  }
}

enum _SupplyLevel {
  ok(
    'Sobre el mínimo',
    'sobre el mínimo',
    Color(0xFF2D713C),
    Color(0xFFE3F2E5),
  ),
  low('Bajo mínimo', 'bajo el mínimo', PurchasesScreen.red, Color(0xFFFFE8EB)),
  minimum(
    'En el mínimo',
    'en el mínimo',
    PurchasesScreen.red,
    Color(0xFFFFE8EB),
  ),
  empty('Agotado', 'agotado', PurchasesScreen.red, Color(0xFFFFE8EB));

  const _SupplyLevel(this.label, this.description, this.color, this.background);

  final String label;
  final String description;
  final Color color;
  final Color background;

  Color colorEn(PaletaApp p) =>
      this == ok ? p.exitoTexto(color) : p.rojo(color);

  Color fondoEn(PaletaApp p) =>
      this == ok ? p.exitoFondo(background) : p.errorFondo(background);

  static _SupplyLevel of(Insumo supply) {
    if (supply.agotado) return empty;
    if (supply.stockActual == supply.stockMinimo) return minimum;
    return supply.bajoMinimo ? low : ok;
  }
}

class _StockSummary extends StatelessWidget {
  const _StockSummary({required this.reading});

  final _StockReading reading;

  @override
  Widget build(BuildContext context) {
    final supply = reading.supply;
    final level = _SupplyLevel.of(supply);
    final pal = context.pal;
    final difference = _stockQuantity(
      (supply.stockActual - supply.stockMinimo).abs(),
      supply.unidadMedida,
    );
    final message = switch (level) {
      _SupplyLevel.ok => '$difference por encima del mínimo.',
      _SupplyLevel.low => 'Faltan $difference para alcanzar el mínimo.',
      _SupplyLevel.minimum => 'Insumo en el nivel mínimo.',
      _SupplyLevel.empty => 'Sin existencias disponibles.',
    };
    final change = reading.change;
    final labelStyle = GoogleFonts.poppins(
      color: pal.secundario(PurchasesScreen.muted),
      fontSize: 12,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Stock actual', style: labelStyle),
                  Text(
                    _stockQuantity(supply.stockActual, supply.unidadMedida),
                    style: GoogleFonts.poppins(
                      color: level.colorEn(pal),
                      fontSize: 23,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Mínimo ${_stockQuantity(supply.stockMinimo, supply.unidadMedida)}',
                style: labelStyle,
                textAlign: TextAlign.end,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _StockBar(reading: reading, level: level),
        Text('Escala visual', style: labelStyle),
        const SizedBox(height: 6),
        Text(message, style: labelStyle.copyWith(color: level.colorEn(pal))),
        if (change != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Icon(
                  change > 0 ? Icons.trending_up : Icons.trending_down,
                  size: 16,
                  color: pal.secundario(PurchasesScreen.muted),
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    '${change > 0 ? '+' : '−'}${_stockQuantity(change.abs(), supply.unidadMedida)} respecto al valor previo',
                    style: labelStyle,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SupplyLevelBadge extends StatelessWidget {
  const _SupplyLevelBadge({required this.level});

  final _SupplyLevel level;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: level.fondoEn(context.pal),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Text(
        level.label,
        style: GoogleFonts.poppins(
          color: level.colorEn(context.pal),
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// El relleno, la marca y las graduaciones comparten el mismo dominio.
class _StockBar extends StatelessWidget {
  const _StockBar({required this.reading, required this.level});

  final _StockReading reading;
  final _SupplyLevel level;

  static const double _markWidth = 3;

  @override
  Widget build(BuildContext context) {
    final supply = reading.supply;
    final limit = reading.limit;
    final proportion = (supply.stockActual / limit).clamp(0.0, 1.0);
    final mark = (supply.stockMinimo / limit).clamp(0.0, 1.0);
    final pal = context.pal;
    return Column(
      children: [
        Semantics(
          container: true,
          label:
              'Stock ${_formatAmount(supply.stockActual)} de mínimo '
              '${_formatAmount(supply.stockMinimo)}: ${level.description}',
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return SizedBox(
                height: 12,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(
                      width: width,
                      height: 8,
                      decoration: BoxDecoration(
                        color: pal.campo(const Color(0xFFE7E5E5)),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    ValorAnimadoTarjeta(
                      valor: width * proportion,
                      builder: (context, actual) => Container(
                        key: const ValueKey('relleno-stock'),
                        width: (actual ?? 0.0).clamp(0.0, width),
                        height: 8,
                        decoration: BoxDecoration(
                          color: level.colorEn(pal),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Positioned(
                      left: width * mark - _markWidth / 2,
                      top: -3,
                      child: const _MinimumMark(ancho: _markWidth, alto: 18),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 5),
        SizedBox(
          height: 5,
          child: Stack(
            children: [
              for (final alignment in [-1.0, -0.5, 0.0, 0.5, 1.0])
                Align(
                  alignment: Alignment(alignment, 0),
                  child: Container(
                    width: 1,
                    color: pal.secundario(PurchasesScreen.muted),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            for (final (value, alignment) in [
              (0.0, Alignment.centerLeft),
              (limit / 2, Alignment.center),
              (limit, Alignment.centerRight),
            ])
              Expanded(
                child: Align(
                  alignment: alignment,
                  child: Text(
                    _formatAmount(value),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: pal.secundario(PurchasesScreen.muted),
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Raya vertical del stock mínimo (en la barra y en su leyenda).
class _MinimumMark extends StatelessWidget {
  const _MinimumMark({this.ancho = 2, this.alto = 12});

  final double ancho;
  final double alto;

  @override
  Widget build(BuildContext context) => Container(
    width: ancho,
    height: alto,
    color: context.pal.texto(Colors.black),
  );
}

/// Explica la barra de existencias: la raya es el stock mínimo y el color
/// del relleno, el nivel frente a ese mínimo.
class _StockBarLegend extends StatelessWidget {
  const _StockBarLegend();

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    Widget swatch(Color color) => Container(
      width: 14,
      height: 8,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
    );
    Widget item(Widget marca, String texto) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        marca,
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            texto,
            style: GoogleFonts.poppins(
              color: pal.secundario(PurchasesScreen.muted),
              fontSize: 11.5,
            ),
          ),
        ),
      ],
    );
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        item(const _MinimumMark(), 'Stock mínimo'),
        item(swatch(_SupplyLevel.ok.colorEn(pal)), 'Sobre el mínimo'),
        item(swatch(_SupplyLevel.low.colorEn(pal)), 'En o bajo el mínimo'),
        item(swatch(pal.campo(const Color(0xFFE7E5E5))), 'Agotado'),
      ],
    );
  }
}

Widget _suppliesBottomNavigation(BuildContext context) =>
    const ModuleBottomNav(selected: 1);

String _formatAmount(double amount) {
  if (!amount.isFinite) return '—';
  final text = double.parse(amount.toStringAsPrecision(15)).toString();
  return text.replaceFirst(RegExp(r'\.0(?=e|$)'), '').replaceAll('.', ',');
}

String _stockQuantity(double quantity, String rawUnit) {
  final unit = switch (rawUnit.toLowerCase()) {
    'l' || 'lt' || 'lts' || 'litro' || 'litros' => 'L',
    'ml' || 'mililitro' || 'mililitros' => 'mL',
    'kg' || 'kilo' || 'kilos' || 'kilogramo' || 'kilogramos' => 'kg',
    'g' || 'gr' || 'gramo' || 'gramos' => 'g',
    'paquete' || 'paquetes' => quantity == 1 ? 'paquete' : 'paquetes',
    'und' ||
    'un' ||
    'unidad' ||
    'unidades' => quantity == 1 ? 'unidad' : 'unidades',
    _ => rawUnit,
  };
  return [_formatAmount(quantity), if (unit.isNotEmpty) unit].join(' ');
}

/// Detalle de solo lectura de un insumo.
class _SupplyDetailScreen extends StatefulWidget {
  const _SupplyDetailScreen({required this.reading});

  final _StockReading reading;

  @override
  State<_SupplyDetailScreen> createState() => _SupplyDetailScreenState();
}

class _SupplyDetailScreenState extends State<_SupplyDetailScreen>
    with VistaTiempoReal<_SupplyDetailScreen> {
  late _StockReading _reading = widget.reading;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
    escucharCambios(
      {'insumos'},
      () => _refresh(silenciosa: true),
      soloVisible: true,
    );
  }

  /// Muestra primero los datos de la lista y los reemplaza con `GET /:id`.
  Future<void> _refresh({bool silenciosa = false}) => consultarUnaVez(() async {
    if (!silenciosa) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final fresh = await InsumosRepository.instance.obtener(
        widget.reading.supply.id,
      );
      if (!aceptarRecarga(silenciosa)) return;
      setState(() {
        _reading = _StockReading(fresh, _reading);
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (retirarContenidoDenegado(error)) return;
      if (silenciosa) return;
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error is ApiException
            ? error.message
            : 'No se pudo actualizar el detalle.';
      });
    }
  });

  @override
  Widget build(BuildContext context) {
    final denegada = vistaDenegada;
    if (denegada != null) return denegada;
    final s = _reading.supply;
    final level = _SupplyLevel.of(s);
    final unidad = s.unidadMedida;
    return Scaffold(
      backgroundColor: context.pal.fondoPanel,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: CuerpoConEncabezado(
                encabezado: _buildHeader(context),
                child: Column(
                  children: [
                    if (_loading) const LinearProgressIndicator(minHeight: 2),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 26, 24, 30),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
                          decoration: BoxDecoration(
                            color: context.pal.tarjeta(PurchasesScreen.page),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: context.pal.borde(Color(0xFFE1D8D6)),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: context.pal.sombra(Color(0x0A000000)),
                                blurRadius: 3,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // La etiqueta de nivel baja a otra línea si no cabe.
                              SizedBox(
                                width: double.infinity,
                                child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 12,
                                  runSpacing: 4,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Detalle',
                                          style: GoogleFonts.montserrat(
                                            color: context.pal.texto(
                                              PurchasesScreen.ink,
                                            ),
                                            fontSize: 32,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Flexible(
                                          child: Text(
                                            s.codigo,
                                            style: GoogleFonts.poppins(
                                              color: context.pal.secundario(
                                                PurchasesScreen.muted,
                                              ),
                                              fontSize: 16,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    _SupplyLevelBadge(level: level),
                                  ],
                                ),
                              ),
                              if (_error != null) ...[
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _error!,
                                        style: GoogleFonts.poppins(
                                          color: context.pal.rojo(
                                            PurchasesScreen.red,
                                          ),
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: _refresh,
                                      child: const Text('Reintentar'),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 16),
                              _StockSummary(reading: _reading),
                              const SizedBox(height: 8),
                              const _StockBarLegend(),
                              const SizedBox(height: 4),
                              _supplyDetailRow('Código', s.codigo, mono: true),
                              _supplyDetailRow('Nombre', s.nombre),
                              _supplyDetailRow(
                                'Categoría',
                                s.categoriaNombre ?? '—',
                              ),
                              _supplyDetailRow('Tipo', s.tipo),
                              _supplyDetailRow(
                                'Estado',
                                s.estado ? 'Activo' : 'Inactivo',
                              ),
                              _supplyDetailRow('Unidad de medida', unidad),
                              if (s.pesoMedida != null)
                                _supplyDetailRow(
                                  'Peso / medida',
                                  _formatAmount(s.pesoMedida!),
                                ),
                              if (s.costoUnitario != null)
                                _supplyDetailRow(
                                  'Costo unitario',
                                  formatCop(s.costoUnitario!.round()),
                                ),
                              if (s.costoMaximo != null)
                                _supplyDetailRow(
                                  'Costo máximo',
                                  formatCop(s.costoMaximo!.round()),
                                ),
                              if (s.iva != null)
                                _supplyDetailRow(
                                  'IVA',
                                  '${_formatAmount(s.iva!)} %',
                                ),
                              if (s.tiempoPreparacion != null)
                                _supplyDetailRow(
                                  'Tiempo de preparación',
                                  '${_formatAmount(s.tiempoPreparacion!)} min',
                                ),
                              if (s.descripcion != null)
                                _supplyDetailRow('Descripción', s.descripcion!),
                              if (s.esProductoInsumo && s.fichaVigente != null)
                                ..._fichaVigente(s.fichaVigente!),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _suppliesBottomNavigation(context),
          ],
        ),
      ),
    );
  }

  /// Ficha vigente de un "Producto insumo": se muestra de forma genérica
  /// (valores simples y listas) porque su estructura la define el backend.
  List<Widget> _fichaVigente(Object ficha) {
    final widgets = <Widget>[
      const SizedBox(height: 22),
      Text(
        'FICHA VIGENTE',
        style: GoogleFonts.poppins(
          color: context.pal.secundario(PurchasesScreen.muted),
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.8,
        ),
      ),
    ];
    if (ficha is Map) {
      ficha.forEach((key, value) {
        final label = _humanize(key.toString());
        if (key.toString().startsWith('id_') || value == null) return;
        if (value is List) {
          if (value.isEmpty) return;
          widgets.add(_supplyDetailRow(label, ''));
          for (var i = 0; i < value.length; i++) {
            widgets.add(
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '${i + 1}. ${_fichaItem(value[i])}',
                  style: GoogleFonts.poppins(
                    color: context.pal.texto(PurchasesScreen.ink),
                    fontSize: 14,
                  ),
                ),
              ),
            );
          }
        } else if (value is! Map) {
          widgets.add(_supplyDetailRow(label, value.toString()));
        }
      });
    } else {
      widgets.add(_supplyDetailRow('Ficha', ficha.toString()));
    }
    return widgets;
  }

  String _fichaItem(Object? item) {
    if (item is Map) {
      final nombre = item['nombre'] ?? item['descripcion'] ?? item['paso'];
      final cantidad = item['cantidad'];
      final medida = item['medida'] ?? item['unidad'];
      if (nombre != null) {
        return [nombre, cantidad, medida].whereType<Object>().join(' ');
      }
      return item.values.whereType<Object>().join(' · ');
    }
    return item?.toString() ?? '';
  }

  String _humanize(String key) {
    final text = key.replaceAll('_', ' ').trim();
    return text.isEmpty ? key : text[0].toUpperCase() + text.substring(1);
  }

  Widget _buildHeader(BuildContext context) {
    return AppHeader(
      title: 'La Sirena Pizza',
      onBack: () => Navigator.of(context).pop(),
      initials: currentUserInitials(),
    );
  }

  Widget _supplyDetailRow(String label, String value, {bool mono = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: context.pal.borde(Color(0xFFE8E0DE))),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.poppins(
                color: context.pal.secundario(PurchasesScreen.muted),
                fontSize: 17,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: mono
                  ? GoogleFonts.poppins(
                      color: context.pal.texto(PurchasesScreen.ink),
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    )
                  : GoogleFonts.poppins(
                      color: context.pal.texto(PurchasesScreen.ink),
                      fontSize: 17,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
