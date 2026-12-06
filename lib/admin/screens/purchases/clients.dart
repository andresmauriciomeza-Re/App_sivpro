part of '../purchases_screen.dart';

/// Clientes: consulta de información (solo lectura en el móvil).
class _ClientManagementScreen extends StatefulWidget {
  const _ClientManagementScreen();

  @override
  State<_ClientManagementScreen> createState() =>
      _ClientManagementScreenState();
}

class _ClientManagementScreenState extends State<_ClientManagementScreen>
    with VistaTiempoReal<_ClientManagementScreen> {
  static const Color red = Color(0xFFC9151E);
  static const Color ink = Color(0xFF17243A);
  static const Color muted = Color(0xFF617492);

  final _searchController = TextEditingController();
  String _statusFilter = 'Todos los estados';
  String _sortOrder = 'Ordenar por nombre';
  List<Cliente> _clients = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    escucharCambios({
      'clientes',
      'usuarios',
      'ventas',
    }, () => _load(silent: true, silenciosa: true));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
          final clients = await ClientsRepository.instance.listar();
          if (!aceptarRecarga(silenciosa)) return;
          setState(() {
            _clients = clients;
            _loading = false;
            _error = null;
          });
        } catch (error) {
          if (!mounted) return;
          if (error is ApiException && error.statusCode == 403) {
            setState(() {
              _clients = const [];
              _loading = false;
              _error = error.message;
            });

            return;
          }
          if (silenciosa) return;
          final message = error is ApiException
              ? error.message
              : 'No se pudieron cargar los clientes.';
          if (silent && _clients.isNotEmpty) {
            ScaffoldMessenger.of(context).mostrarMensaje(
              message,
              tipo: TipoMensaje.error,
              sobreBarraPanel: false,
            );
          } else {
            setState(() {
              _loading = false;
              _error = message;
            });
          }
        }
      });

  List<Cliente> _filteredClients() {
    final query = _searchController.text;
    final filtered = _clients.where((client) {
      final matchesQuery = matchesSearchQuery(query, [
        client.nombre,
        client.numeroDocumento ?? '',
        client.correo ?? '',
        client.telefono ?? '',
      ]);
      final matchesState =
          _statusFilter == 'Todos los estados' ||
          (_statusFilter == 'Activo' && client.activo) ||
          (_statusFilter == 'Inactivo' && !client.activo);
      return matchesQuery && matchesState;
    }).toList();
    if (_sortOrder == 'Ordenar por pedidos') {
      filtered.sort((a, b) {
        final byOrders = b.pedidos.compareTo(a.pedidos);
        return byOrders != 0
            ? byOrders
            : normalizeForSearch(
                a.nombre,
              ).compareTo(normalizeForSearch(b.nombre));
      });
    } else {
      filtered.sort(
        (a, b) => normalizeForSearch(
          a.nombre,
        ).compareTo(normalizeForSearch(b.nombre)),
      );
    }
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredClients();
    return Scaffold(
      backgroundColor: context.pal.fondoPanel,
      bottomNavigationBar: _clientsBottomNavigation(context),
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
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                    children: [
                      Text(
                        'Clientes',
                        style: GoogleFonts.montserrat(
                          color: context.pal.texto(ink),
                          fontSize: 30,
                        ),
                      ),
                      Text(
                        'Usuarios registrados con tipo cliente en La Sirena',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          color: context.pal.secundario(muted),
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: TarjetaAnimada(
                              indice: 0,
                              child: _StatCard(
                                icon: Icons.groups_outlined,
                                value: '${_clients.length}',
                                label: 'Total clientes',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TarjetaAnimada(
                              indice: 1,
                              child: _StatCard(
                                icon: Icons.how_to_reg_outlined,
                                value:
                                    '${_clients.where((c) => c.activo).length}',
                                label: 'Activos',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TarjetaAnimada(
                              indice: 2,
                              child: _StatCard(
                                icon: Icons.person_off_outlined,
                                value:
                                    '${_clients.where((c) => !c.activo).length}',
                                label: 'Inactivos',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      AppSearchField(
                        controller: _searchController,
                        hint:
                            'Buscar por nombre, documento, correo o teléfono...',
                        onChanged: (_) => setState(() {}),
                        showClearButton: true,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _FilterButton(
                              label: _statusFilter,
                              icono: Icons.filter_list,
                              opciones: const [
                                'Todos los estados',
                                'Activo',
                                'Inactivo',
                              ],
                              alElegir: (value) =>
                                  setState(() => _statusFilter = value),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _FilterButton(
                              label: _sortOrder,
                              icono: Icons.sort,
                              opciones: const [
                                'Ordenar por nombre',
                                'Ordenar por pedidos',
                              ],
                              alElegir: (value) =>
                                  setState(() => _sortOrder = value),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        runSpacing: 4,
                        children: [
                          Text(
                            'LISTADO DE CLIENTES',
                            style: GoogleFonts.poppins(
                              color: context.pal.secundario(muted),
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (!_loading && _error == null)
                            Text(
                              '${filtered.length} DE ${_clients.length}',
                              style: GoogleFonts.poppins(
                                color: context.pal.secundario(muted),
                                fontSize: 14,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      ..._buildContent(filtered),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  final _entradas = EntradasTarjetas();

  List<Widget> _buildContent(List<Cliente> filtered) {
    _entradas.actualizar(_clients.map((e) => e.id), filtered.map((e) => e.id));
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
                  color: context.pal.secundario(muted),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _load,
                style: FilledButton.styleFrom(
                  backgroundColor: context.pal.rojoBoton(red),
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
              'No se encontraron clientes',
              style: GoogleFonts.poppins(
                color: context.pal.secundario(muted),
                fontSize: 14,
              ),
            ),
          ),
        ),
      ];
    }
    return [
      for (final (i, client) in filtered.indexed)
        _entradas.tarjeta(
          client.id,
          i + 3,
          _ClientCard(
            client: client,
            onView: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _ClientDetailScreen(client: client),
              ),
            ),
          ),
        ),
    ];
  }

  Widget _buildHeader(BuildContext context) {
    return AppHeader(
      title: 'La Sirena Pizza',
      onBack: () => Navigator.of(context).pop(),
      initials: currentUserInitials(),
      mostrarCampana: false,
    );
  }
}

Color _clientColor(Cliente client) =>
    AppColors.avatarPalette[client.id % AppColors.avatarPalette.length];

Widget _clientsBottomNavigation(BuildContext context) =>
    const ModuleBottomNav(selected: 3);

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.value,
    required this.label,
  });
  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 128,
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
      decoration: BoxDecoration(
        color: context.pal.tarjeta(Colors.white),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: context.pal.borde(AppColors.statCardBorder)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.pal.campo(AppColors.iconCircleBg),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              color: context.pal.rojo(_ClientManagementScreenState.red),
              size: 21,
            ),
          ),
          // El número usa el espacio que quede y se reduce si no alcanza.
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: Text(
                value,
                style: GoogleFonts.poppins(
                  color: context.pal.texto(_ClientManagementScreenState.ink),
                  fontSize: 28,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: context.pal.secundario(_ClientManagementScreenState.muted),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({
    required this.label,
    required this.icono,
    required this.opciones,
    required this.alElegir,
  });

  final String label;
  final IconData icono;
  final List<String> opciones;
  final ValueChanged<String> alElegir;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final rojo = pal.rojo(const Color(0xFFA7282D));
    final secundario = pal.secundario(_ClientManagementScreenState.muted);
    return PopupMenuButton<String>(
      onSelected: alElegir,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 6),
      color: pal.superficie(Colors.white),
      surfaceTintColor: Colors.transparent,
      shadowColor: pal.sombra(const Color(0x33000000)),
      elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      itemBuilder: (_) => [
        for (final opcion in opciones)
          PopupMenuItem<String>(
            value: opcion,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: opcion == label
                    ? pal.rojoSuave(rojo.withValues(alpha: 0.10))
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        opcion,
                        style: GoogleFonts.poppins(
                          color: opcion == label
                              ? rojo
                              : pal.texto(PurchasesScreen.ink),
                          fontSize: 13,
                        ),
                      ),
                    ),
                    if (opcion == label) ...[
                      const SizedBox(width: 8),
                      Icon(Icons.check, size: 16, color: rojo),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
      child: Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: pal.tarjeta(Colors.white),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: pal.borde(const Color(0xFFE3DEDC))),
        ),
        child: Row(
          children: [
            Icon(icono, color: secundario, size: 16),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: pal.texto(_ClientManagementScreenState.ink),
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.keyboard_arrow_down, color: secundario, size: 20),
          ],
        ),
      ),
    );
  }
}

class _ClientCard extends StatelessWidget {
  const _ClientCard({required this.client, required this.onView});
  final Cliente client;
  final VoidCallback onView;

  @override
  Widget build(BuildContext context) {
    return ToqueTarjeta(builder: _buildTarjeta);
  }

  Widget _buildTarjeta(BuildContext context, double presion) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onView,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.fromLTRB(17, 18, 17, 14),
        decoration: BoxDecoration(
          color: context.pal.tarjeta(Colors.white),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: context.pal.borde(Color(0xFFE6E1DF))),
          boxShadow: [
            BoxShadow(
              color: reducirSombra(
                context.pal.sombra(Color(0x08000000)),
                presion,
              ),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 27,
                  backgroundColor: _clientColor(client),
                  child: Text(
                    getInitials(client.nombre),
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        client.nombre,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          color: context.pal.texto(
                            _ClientManagementScreenState.ink,
                          ),
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        client.documento.isEmpty ? '—' : client.documento,
                        style: GoogleFonts.poppins(
                          color: context.pal.secundario(
                            _ClientManagementScreenState.muted,
                          ),
                          fontSize: 13,
                        ),
                      ),
                      if (client.correo != null)
                        Text(
                          client.correo!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            color: context.pal.secundario(
                              _ClientManagementScreenState.muted,
                            ),
                            fontSize: 13,
                          ),
                        ),
                      if (client.telefono != null)
                        Text(
                          client.telefono!,
                          style: GoogleFonts.poppins(
                            color: context.pal.secundario(
                              _ClientManagementScreenState.muted,
                            ),
                            fontSize: 13,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _ClientStatusBadge(active: client.activo),
              ],
            ),
            const Divider(height: 24),
            Row(
              children: [
                Text(
                  'Pedidos: ',
                  style: GoogleFonts.poppins(
                    color: context.pal.atenuado(Color(0xFF91A3C0)),
                    fontSize: 14,
                  ),
                ),
                Text(
                  '${client.pedidos}',
                  style: GoogleFonts.poppins(
                    color: context.pal.texto(_ClientManagementScreenState.ink),
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Icon(
                  Icons.visibility_outlined,
                  color: context.pal.secundario(PurchasesScreen.muted),
                  size: MedidasAccion.icono,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ClientStatusBadge extends StatelessWidget {
  const _ClientStatusBadge({required this.active, this.fontSize = 12});

  final bool active;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: active
            ? context.pal.exitoFondo(Color(0xFFD2F8E5))
            : context.pal.campo(Color(0xFFF0F3F7)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        active ? 'Activo' : 'Inactivo',
        style: GoogleFonts.poppins(
          color: active
              ? context.pal.exitoTexto(Color(0xFF086E4C))
              : context.pal.secundario(_ClientManagementScreenState.muted),
          fontSize: fontSize,
        ),
      ),
    );
  }
}

/// Detalle de solo lectura: los datos salen de la lista de clientes.
class _ClientDetailScreen extends StatefulWidget {
  const _ClientDetailScreen({required this.client});

  final Cliente client;

  @override
  State<_ClientDetailScreen> createState() => _ClientDetailScreenState();
}

class _ClientDetailScreenState extends State<_ClientDetailScreen>
    with VistaTiempoReal<_ClientDetailScreen> {
  late Cliente client = widget.client;

  @override
  void initState() {
    super.initState();
    escucharCambios(
      {'clientes', 'usuarios', 'ventas'},
      _recargarCliente,
      aunqueCubierta: true,
    );
  }

  Future<void> _recargarCliente() async {
    try {
      final clientes = await ClientsRepository.instance.listar();
      final actualizado = clientes.where((c) => c.id == client.id).firstOrNull;
      if (actualizado != null && aceptarRecarga(true)) {
        setState(() => client = actualizado);
      }
    } on ApiException catch (error) {
      retirarContenidoDenegado(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final denegada = vistaDenegada;
    if (denegada != null) return denegada;
    return Scaffold(
      backgroundColor: context.pal.fondoPanel,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: CuerpoConEncabezado(
                encabezado: AppHeader(
                  title: 'La Sirena Pizza',
                  onBack: () => Navigator.of(context).pop(),
                  initials: currentUserInitials(),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                  child: Column(
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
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
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Detalle',
                                  style: GoogleFonts.poppins(
                                    color: context.pal.texto(
                                      PurchasesScreen.ink,
                                    ),
                                    fontSize: 23,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            CircleAvatar(
                              radius: 34,
                              backgroundColor: _clientColor(client),
                              child: Text(
                                getInitials(client.nombre),
                                style: GoogleFonts.poppins(
                                  color: Colors.white,
                                  fontSize: 25,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              client.nombre,
                              textAlign: TextAlign.center,
                              style: GoogleFonts.poppins(
                                color: context.pal.texto(PurchasesScreen.ink),
                                fontSize: 17.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: context.pal.tarjeta(PurchasesScreen.page),
                          borderRadius: BorderRadius.circular(17),
                        ),
                        child: Column(
                          children: [
                            _detailClientRow(
                              context,
                              'Tipo de documento',
                              client.tipoDocumento ?? '—',
                            ),
                            _detailClientRow(
                              context,
                              'Número de documento',
                              client.numeroDocumento ?? '—',
                            ),
                            _detailClientRow(
                              context,
                              'Correo',
                              client.correo ?? '—',
                            ),
                            _detailClientRow(
                              context,
                              'Teléfono',
                              client.telefono ?? '—',
                            ),
                            _detailClientRow(
                              context,
                              'Pedidos totales',
                              '${client.pedidos}',
                              valueStyle: GoogleFonts.poppins(
                                color: context.pal.texto(PurchasesScreen.ink),
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            _detailClientRow(
                              context,
                              'Estado',
                              client.activo ? 'Activo' : 'Inactivo',
                              valueWidget: _ClientStatusBadge(
                                active: client.activo,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _clientsBottomNavigation(context),
          ],
        ),
      ),
    );
  }

  Widget _detailClientRow(
    BuildContext context,
    String label,
    String value, {
    TextStyle? valueStyle,
    Widget? valueWidget,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: context.pal.borde(Color(0xFFE0D9D7))),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: GoogleFonts.poppins(
                color: context.pal.secundario(PurchasesScreen.muted),
                fontSize: 17,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Align(
              alignment: Alignment.centerRight,
              child:
                  valueWidget ??
                  Text(
                    value,
                    textAlign: TextAlign.right,
                    style:
                        valueStyle ??
                        GoogleFonts.poppins(
                          color: context.pal.texto(PurchasesScreen.ink),
                          fontSize: 17,
                        ),
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
