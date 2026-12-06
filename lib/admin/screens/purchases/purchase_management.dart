part of '../purchases_screen.dart';

String _cop(double value) => formatCop(value.round());

String _purchaseQuantity(double value) {
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
}

/// Compras realizadas: consulta y anulación (cambio de estado).
class PurchaseManagementScreen extends StatefulWidget {
  const PurchaseManagementScreen({super.key});

  @override
  State<PurchaseManagementScreen> createState() =>
      _PurchaseManagementScreenState();
}

class _PurchaseManagementScreenState extends State<PurchaseManagementScreen>
    with VistaTiempoReal<PurchaseManagementScreen> {
  String _query = '';
  String? _estadoFilter; // null = todas
  List<Compra> _purchases = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    escucharCambios({
      'compras',
      'ordenes-compra',
      'proveedores',
    }, () => _load(silent: true, silenciosa: true));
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
          final purchases = await PurchasesRepository.instance.listar();
          if (!aceptarRecarga(silenciosa)) return;
          setState(() {
            _purchases = purchases;
            _loading = false;
            _error = null;
          });
        } catch (error) {
          if (!mounted) return;
          if (error is ApiException && error.statusCode == 403) {
            setState(() {
              _purchases = const [];
              _loading = false;
              _error = error.message;
            });
            return;
          }
          if (silenciosa) return;
          final message = error is ApiException
              ? error.message
              : 'No se pudieron cargar las compras.';
          if (silent && _purchases.isNotEmpty) {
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

  void _replace(Compra updated) {
    if (!mounted) return;
    setState(() {
      _purchases = [
        for (final item in _purchases) item.id == updated.id ? updated : item,
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _purchases.where((purchase) {
      if (_estadoFilter != null &&
          purchase.estado.toLowerCase() != _estadoFilter!.toLowerCase()) {
        return false;
      }
      return matchesSearchQuery(_query, [
        purchase.nFactura,
        purchase.proveedorNombre,
        purchase.proveedorNit ?? '',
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
                    padding: const EdgeInsets.fromLTRB(16, 26, 16, 24),
                    children: [
                      Text(
                        'Gestión Compras',
                        style: GoogleFonts.montserrat(
                          color: context.pal.texto(PurchasesScreen.ink),
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        _loading
                            ? 'Cargando compras...'
                            : '${_purchases.length} compras registradas',
                        style: GoogleFonts.poppins(
                          color: context.pal.secundario(PurchasesScreen.muted),
                          fontSize: 18,
                        ),
                      ),
                      const SizedBox(height: 25),
                      AppSearchField(
                        hint: 'Buscar por factura, proveedor o NIT...',
                        onChanged: (value) => setState(() => _query = value),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _filterChip('Todas', null),
                          _filterChip('Recibido', 'Recibido'),
                          _filterChip('Anulado', 'Anulado'),
                        ],
                      ),
                      const SizedBox(height: 20),
                      ..._buildContent(filtered),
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

  Widget _filterChip(String label, String? value) {
    final selected = _estadoFilter == value;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => setState(() => _estadoFilter = value),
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

  final _entradas = EntradasTarjetas();

  List<Widget> _buildContent(List<Compra> filtered) {
    _entradas.actualizar(
      _purchases.map((e) => e.id),
      filtered.map((e) => e.id),
    );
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
              'No se encontraron compras',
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
      for (final (i, purchase) in filtered.indexed)
        _entradas.tarjeta(
          purchase.id,
          i,
          ToqueTarjeta(
            builder: (_, presion) => _buildPurchaseCard(purchase, presion),
          ),
        ),
    ];
  }

  Widget _buildHeader(BuildContext context) {
    return AppHeader(
      title: 'La Sirena Pizza',
      onBack: () => Navigator.of(context).pop(),
      initials: currentUserInitials(),
    );
  }

  Widget _buildPurchaseCard(Compra purchase, double presion) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _navigateToDetail(purchase),
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        decoration: BoxDecoration(
          color: context.pal.tarjeta(PurchasesScreen.page),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.pal.borde(Color(0xFFE8DDDB))),
          boxShadow: [
            BoxShadow(
              color: reducirSombra(
                context.pal.sombra(Color(0x0A000000)),
                presion,
              ),
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    purchase.proveedorNombre,
                    style: GoogleFonts.poppins(
                      color: context.pal.texto(PurchasesScreen.ink),
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _PurchaseStatusBadge(estado: purchase.estado),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _label('FECHA DE FACTURA'),
                      Text(
                        purchase.fecha,
                        style: GoogleFonts.poppins(
                          color: context.pal.texto(PurchasesScreen.ink),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _label('N° DE FACTURA'),
                      Text(
                        purchase.nFactura,
                        style: GoogleFonts.poppins(
                          color: context.pal.texto(PurchasesScreen.ink),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _cop(purchase.total),
                    style: GoogleFonts.poppins(
                      color: context.pal.rojo(PurchasesScreen.red),
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Icon(
                  Icons.visibility_outlined,
                  size: MedidasAccion.icono,
                  color: context.pal.secundario(PurchasesScreen.muted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _navigateToDetail(Compra purchase) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            _PurchaseDetailScreen(purchase: purchase, onUpdated: _replace),
      ),
    );
  }

  Widget _label(String text) => Text(
    text,
    style: GoogleFonts.poppins(
      color: context.pal.secundario(PurchasesScreen.muted),
      fontSize: 11,
      fontWeight: FontWeight.w600,
    ),
  );
}

class _PurchaseStatusBadge extends StatelessWidget {
  const _PurchaseStatusBadge({required this.estado});

  final String estado;

  @override
  Widget build(BuildContext context) {
    final received = estado.toLowerCase() == 'recibido';
    final color = received
        ? context.pal.exitoTexto(Color(0xFF2E7D32))
        : context.pal.errorTexto(Color(0xFFD32F2F));
    final background = received
        ? context.pal.exitoFondo(Color(0xFFE4F4E7))
        : context.pal.errorFondo(Color(0xFFFFE3E6));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        estado,
        style: GoogleFonts.poppins(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _PurchaseDetailScreen extends StatefulWidget {
  const _PurchaseDetailScreen({
    required this.purchase,
    required this.onUpdated,
  });

  final Compra purchase;
  final ValueChanged<Compra> onUpdated;

  @override
  State<_PurchaseDetailScreen> createState() => _PurchaseDetailScreenState();
}

class _PurchaseDetailScreenState extends State<_PurchaseDetailScreen>
    with VistaTiempoReal<_PurchaseDetailScreen> {
  late Compra _purchase = widget.purchase;
  bool _loading = true;
  String? _error;

  /// Compras > Compra > Editar (anular).
  bool get _canEdit => Permisos.puede('Compras', 'Compra', 'Editar');

  @override
  void initState() {
    super.initState();
    _refresh();
    escucharCambios({
      'compras',
      'ordenes-compra',
      'proveedores',
      'insumos',
    }, () => _refresh(silenciosa: true));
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
      final fresh = await PurchasesRepository.instance.obtener(
        widget.purchase.id,
      );
      if (!aceptarRecarga(silenciosa)) return;
      setState(() {
        _purchase = fresh;
        _error = null;
        _loading = false;
      });
      widget.onUpdated(fresh);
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

  Future<void> _anular() async {
    final updated = await showDialog<Compra>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AnularCompraDialog(purchase: _purchase),
    );
    if (updated == null || !mounted) return;
    setState(() => _purchase = updated);
    widget.onUpdated(updated);
    ScaffoldMessenger.of(context).mostrarMensaje(
      'Compra anulada. Las existencias fueron devueltas.',
      tipo: TipoMensaje.exito,
      sobreBarraPanel: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final denegada = vistaDenegada;
    if (denegada != null) return denegada;
    final purchase = _purchase;
    return Scaffold(
      backgroundColor: context.pal.fondoPanel,
      appBar: AppBar(
        backgroundColor: context.pal.tarjeta(Colors.white),
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: context.pal.texto(AppColors.ink)),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Detalle de Compra',
              style: TextStyle(
                color: context.pal.texto(AppColors.ink),
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              purchase.proveedorNombre,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.montserrat(
                color: context.pal.secundario(AppColors.muted),
                fontSize: 13,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(child: _PurchaseStatusBadge(estado: purchase.estado)),
          ),
        ],
        bottom: _loading
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2),
              )
            : null,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_error != null) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _error!,
                      style: GoogleFonts.poppins(
                        color: context.pal.errorTexto(AppColors.statusRedFg),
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
              const SizedBox(height: 8),
            ],
            _buildBanner(),
            const SizedBox(height: 20),
            _readOnlyField('N° Factura', purchase.nFactura),
            const SizedBox(height: 14),
            _readOnlyField('Fecha de factura', purchase.fecha),
            const SizedBox(height: 14),
            _readOnlyField('Proveedor', purchase.proveedorNombre),
            const SizedBox(height: 14),
            _readOnlyField('NIT', purchase.proveedorNit ?? ''),
            if (purchase.idOrdenCompra != null) ...[
              const SizedBox(height: 14),
              _readOnlyField(
                'Orden de compra asociada',
                'OC-${purchase.idOrdenCompra.toString().padLeft(3, '0')}',
              ),
            ],
            const SizedBox(height: 24),
            _buildLinesList(purchase),
            if (purchase.esRecibido && _canEdit) ...[
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton.icon(
                  onPressed: _anular,
                  icon: const Icon(Icons.block, size: 20),
                  label: Text(
                    'Anular compra',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: context.pal.rojo(PurchasesScreen.red),
                    side: BorderSide(
                      color: context.pal.rojo(PurchasesScreen.red),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBanner() {
    final anulada = _purchase.esAnulado;
    final bg = anulada
        ? context.pal.errorFondo(Color(0xFFFFEEF0))
        : context.pal.exitoFondo(AppColors.bannerGreenBg);
    final borderColor = anulada
        ? context.pal.errorFondo(Color(0xFFF2B8BE))
        : context.pal.exitoFondo(AppColors.bannerGreenBorder);
    final fg = anulada
        ? context.pal.errorTexto(Color(0xFFB3261E))
        : context.pal.exitoTexto(AppColors.bannerGreenFg);
    final texto = anulada
        ? 'Compra anulada'
              '${_purchase.fechaAnulacion != null ? ' el ${_purchase.fechaAnulacion}' : ''}'
              '${_purchase.motivoAnulacion != null ? '.\nMotivo: ${_purchase.motivoAnulacion}' : '.'}'
        : 'Compra recibida. Solo puede anularse; no puede modificarse.';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: fg, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              texto,
              style: GoogleFonts.poppins(color: fg, fontSize: 13, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }

  Widget _readOnlyField(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            color: context.pal.secundario(AppColors.muted),
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          height: 48,
          width: double.infinity,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: context.pal.campo(AppColors.fieldFill),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: context.pal.borde(AppColors.fieldBorder)),
          ),
          child: Text(
            value.isEmpty ? '—' : value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: context.pal.texto(AppColors.ink),
              fontSize: 15,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLinesList(Compra purchase) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Detalle de la compra',
          style: GoogleFonts.montserrat(
            color: context.pal.texto(AppColors.ink),
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: context.pal.tarjeta(Colors.white),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: context.pal.borde(AppColors.headerDivider),
            ),
          ),
          child: Column(
            children: [
              if (purchase.detalle.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Esta compra no tiene líneas de detalle.',
                    style: GoogleFonts.poppins(
                      color: context.pal.secundario(AppColors.muted),
                      fontSize: 13,
                    ),
                  ),
                ),
              for (var i = 0; i < purchase.detalle.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    color: context.pal.borde(AppColors.headerDivider),
                  ),
                _buildLineCard(purchase.detalle[i]),
              ],
              Divider(
                height: 1,
                color: context.pal.borde(AppColors.headerDivider),
              ),
              _buildTotals(purchase),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLineCard(CompraLinea item) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text(
                    item.nombre,
                    style: GoogleFonts.poppins(
                      color: context.pal.texto(AppColors.ink),
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              Text(
                _cop(item.subtotal),
                style: GoogleFonts.poppins(
                  color: context.pal.texto(AppColors.ink),
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          // Si no caben juntos, el precio unitario baja a otra línea.
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              children: [
                Text(
                  '${_purchaseQuantity(item.cantidad)} ${item.medida}',
                  style: GoogleFonts.poppins(
                    color: context.pal.secundario(AppColors.muted),
                    fontSize: 13,
                  ),
                ),
                Text(
                  '${_cop(item.precioUnitario)} c/u',
                  style: GoogleFonts.poppins(
                    color: context.pal.secundario(AppColors.muted),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'IVA: ${_cop(item.montoIva)}'
            '${item.esNoSolicitado ? '  •  No solicitado' : ''}',
            style: GoogleFonts.poppins(
              color: context.pal.secundario(AppColors.muted),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _totalRow(String label, double value, {bool strong = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // El monto se ve completo; la etiqueta parte en líneas si hace falta.
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.poppins(
                color: context.pal.texto(AppColors.ink),
                fontSize: 15,
                fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _cop(value),
            style: GoogleFonts.poppins(
              color: strong
                  ? context.pal.rojo(PurchasesScreen.red)
                  : context.pal.texto(AppColors.ink),
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTotals(Compra purchase) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: context.pal.campo(AppColors.fieldFill),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(14),
          bottomRight: Radius.circular(14),
        ),
      ),
      child: Column(
        children: [
          _totalRow('Subtotal sin IVA', purchase.subtotalSinIva),
          _totalRow('Total IVA', purchase.totalIva),
          _totalRow('Total', purchase.total, strong: true),
        ],
      ),
    );
  }
}

/// Confirmación + motivo obligatorio para anular una compra.
class _AnularCompraDialog extends StatefulWidget {
  const _AnularCompraDialog({required this.purchase});

  final Compra purchase;

  @override
  State<_AnularCompraDialog> createState() => _AnularCompraDialogState();
}

class _AnularCompraDialogState extends State<_AnularCompraDialog> {
  static const int _maxMotivo = 500;

  final _controller = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final motivo = _controller.text.trim();
    if (motivo.isEmpty) {
      setState(() => _error = 'El motivo es obligatorio.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final navegador = Navigator.of(context);
    final ruta = ModalRoute.of(context);
    try {
      final updated = await PurchasesRepository.instance.anular(
        widget.purchase.id,
        motivo,
      );
      if (!mounted || ruta?.isCurrent == false) return;
      navegador.pop(updated);
    } on ApiException catch (error) {
      if (mounted && ruta?.isActive != false) {
        setState(() => _error = error.message);
      }
    } catch (_) {
      if (mounted && ruta?.isActive != false) {
        setState(() => _error = 'No se pudo anular la compra.');
      }
    } finally {
      if (mounted && ruta?.isActive != false) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Anular compra ${widget.purchase.nFactura}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'La anulación devuelve las existencias al inventario y no se '
              'puede deshacer. Indica el motivo.',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _controller,
              enabled: !_saving,
              maxLength: _maxMotivo,
              maxLines: 4,
              minLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Motivo de anulación',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(
                _error!,
                style: TextStyle(
                  color: context.pal.errorTexto(AppColors.statusRedFg),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: context.pal.rojoBoton(PurchasesScreen.red),
          ),
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2.2,
                  ),
                )
              : const Text('Anular compra'),
        ),
      ],
    );
  }
}
