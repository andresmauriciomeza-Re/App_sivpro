part of '../purchases_screen.dart';

/// Pantalla de inicio por permisos (Administrador y Empleado).
///
/// Con permiso de Dashboard se abre el Dashboard; si no, este menú con los
/// módulos que el backend le permite ver. Si no tiene ninguno, muestra el
/// aviso y deja acceso a Perfil y a cerrar sesión.
Widget adminHomeScreen() => const _InicioPersonal();

bool get _esPersonal =>
    AuthService.instance.rol == UserRole.admin ||
    AuthService.instance.rol == UserRole.empleado;

class _InicioPersonal extends StatefulWidget {
  const _InicioPersonal();

  @override
  State<_InicioPersonal> createState() => _InicioPersonalState();
}

class _InicioPersonalState extends State<_InicioPersonal>
    with VistaTiempoReal<_InicioPersonal> {
  final _auth = AuthService.instance;
  UserRole? _rol;
  late bool _dashboard;

  @override
  void initState() {
    super.initState();
    _rol = _auth.rol;
    _dashboard = Permisos.dashboard;
    _auth.addListener(_alCambiarPerfil);
    escucharCambios(_recursosDelPerfil, () async {
      if (_esPersonal) await _auth.refrescarPerfil();
    }, aunqueCubierta: true);
  }

  void _alCambiarPerfil() {
    final rol = _auth.rol;
    final dashboard = Permisos.dashboard;
    if (_rol == rol && _dashboard == dashboard) return;
    final vuelveATienda = rol == UserRole.cliente && _rol != rol;
    setState(() {
      _rol = rol;
      _dashboard = dashboard;
    });
    if (vuelveATienda) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _auth.rol != UserRole.cliente) return;
        Navigator.of(context).popUntil((ruta) => ruta.isFirst);
      });
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_alCambiarPerfil);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => switch (_rol) {
    UserRole.admin || UserRole.empleado =>
      _dashboard ? const AdminDashboardScreen() : const ModulesMenuScreen(),
    UserRole.cliente => const HomeScreen(),
    null => const SizedBox.shrink(),
  };
}

/// Menú de módulos para quien no tiene permiso de Dashboard.
class ModulesMenuScreen extends StatelessWidget {
  const ModulesMenuScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AuthService.instance,
    builder: _conPermisos,
  );

  Widget _conPermisos(BuildContext context, Widget? _) {
    final modulos = Permisos.modulos;
    final esEmpleado = AuthService.instance.rol == UserRole.empleado;
    final mostrarVentas =
        modulos.contains(ModuloMovil.ventas) &&
        (!esEmpleado || modulos.length == 1);
    final tarjetas = <ModuleCard>[
      if (modulos.contains(ModuloMovil.compras))
        ModuleCard(
          icon: Icons.shopping_cart_outlined,
          title: 'Compras',
          description: 'Compras, insumos y proveedores.',
          onTap: () => navigateToBottomModule(context, 1),
        ),
      if (modulos.contains(ModuloMovil.produccion))
        ModuleCard(
          icon: Icons.factory_outlined,
          title: 'Producción',
          description: 'Órdenes de producción y productos.',
          onTap: () => navigateToBottomModule(context, 2),
        ),
      // El empleado usa Ventas desde la barra; si es su único módulo,
      // también se muestra en Inicio.
      if (mostrarVentas)
        ModuleCard(
          icon: Icons.receipt_long_outlined,
          title: 'Ventas',
          description: esEmpleado
              ? 'Consultar clientes.'
              : 'Clientes y gestión de ventas.',
          onTap: () => navigateToBottomModule(context, 3),
        ),
      if (!esEmpleado && modulos.contains(ModuloMovil.indicadores))
        ModuleCard(
          icon: Icons.insights_outlined,
          title: 'Indicadores',
          description: 'Medición y desempeño de la gestión.',
          onTap: () => openIndicators(context),
        ),
    ];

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
                  initials: currentUserInitials(),
                ),
                child: esEmpleado && modulos.contains(ModuloMovil.indicadores)
                    ? _IndicadoresContenido(
                        titulo: 'Inicio',
                        enInicio: true,
                        key: ValueKey((
                          Permisos.ventas,
                          Permisos.produccionNoConformes,
                        )),
                        pie: [
                          for (final (i, tarjeta) in tarjetas.indexed) ...[
                            const SizedBox(height: 24),
                            TarjetaAnimada(
                              key: ValueKey(tarjeta.title),
                              indice: i,
                              memoria: (ModulesMenuScreen, tarjeta.title),
                              child: tarjeta,
                            ),
                          ],
                        ],
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SaludoInicioPanel(),
                            Text(
                              'Inicio',
                              style: GoogleFonts.montserrat(
                                color: context.pal.texto(PurchasesScreen.ink),
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              tarjetas.isEmpty
                                  ? 'Tu rol no tiene módulos disponibles en la app móvil.'
                                  : 'Seleccione un módulo',
                              style: GoogleFonts.poppins(
                                color: context.pal.secundario(
                                  PurchasesScreen.muted,
                                ),
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 24),
                            for (final (i, tarjeta) in tarjetas.indexed) ...[
                              TarjetaAnimada(
                                key: ValueKey(tarjeta.title),
                                indice: i,
                                memoria: (ModulesMenuScreen, tarjeta.title),
                                child: tarjeta,
                              ),
                              const SizedBox(height: 24),
                            ],
                            if (tarjetas.isEmpty) ...[
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: () =>
                                      navigateToBottomModule(context, 4),
                                  icon: const Icon(Icons.person_outline),
                                  label: const Text('Mi Perfil'),
                                ),
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  onPressed: () => _confirmSignOut(context),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: context.pal.rojoBoton(
                                      PurchasesScreen.red,
                                    ),
                                  ),
                                  icon: const Icon(Icons.logout),
                                  label: const Text('Cerrar sesión'),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
              ),
            ),
            const ModuleBottomNav(selected: 0),
          ],
        ),
      ),
    );
  }
}

/// Barra inferior única para Administrador y Empleado.
///
/// "Inicio" (vuelve a la raíz) y "Mi Perfil" siempre aparecen; Compras,
/// Producción y Ventas solo si el usuario tiene ese módulo. El ícono de
/// Ventas lleva el badge de ventas "Por verificar".
class ModuleBottomNav extends StatelessWidget {
  const ModuleBottomNav({super.key, required this.selected});

  /// 0 Inicio, 1 Compras, 2 Producción, 3 Ventas, 4 Mi Perfil.
  final int selected;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AuthService.instance,
    builder: (context, _) => BarraNavegacionAdmin(
      items: itemsBarraAdmin(
        Permisos.modulos,
        mostrarContadorVentas: Permisos.ventas,
      ),
      seleccionado: selected,
      // Tocar el ítem activo no hace nada, salvo Inicio (vuelve a la raíz).
      alTocar: (id) {
        if (id == selected && id != 0) return;
        navigateToBottomModule(context, id);
      },
    ),
  );
}
