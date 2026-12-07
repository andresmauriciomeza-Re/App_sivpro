import 'dart:async';
import 'dart:math' as math;
import '../../shared/tarjeta_animada.dart';
import '../../shared/tiempo_real.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../auth/auth_service.dart';
import '../../auth/login_screen.dart';
import '../../auth/permisos.dart';
import '../../client/screens/home_screen.dart';
import '../../client/services/comprobantes.dart';
import '../../client/widgets/pago_transferencia.dart'
    show VistaComprobantePrivado;
import '../../config/api_config.dart';
import '../../network/api_exception.dart';
import '../../shared/app_header.dart';
import '../../shared/cuerpo_con_encabezado.dart';
import '../../shared/initials.dart';
import '../../shared/medidas_accion.dart';
import '../../shared/mensaje_app.dart';
import '../../shared/modo_oscuro_controller.dart';
import '../../shared/modulos_moviles.dart';
import '../../shared/presentacion_perfil.dart';
import '../../shared/pending_sales_service.dart';
import '../../shared/search.dart';
import '../../shared/validators.dart';
import '../../shared/venta_motivos.dart';
import '../../theme/app_colors.dart';
import '../../theme/paleta_app.dart';
import '../notificaciones/notificaciones_repository.dart';
import '../services/clients_repository.dart';
import '../services/indicators_service.dart';
import '../services/insumos_repository.dart';
import '../services/no_conformes_repository.dart';
import '../services/products_repository.dart';
import '../services/producto_edicion.dart';
import '../services/providers_repository.dart';
import '../services/production_repository.dart';
import '../services/purchases_repository.dart';
import '../../shared/formato.dart';
import '../services/ventas_repository.dart';
import '../widgets/barra_navegacion_admin.dart';
import '../widgets/module_card.dart';
import '../widgets/period_selector.dart';
import '../../shared/tarjeta_cuenta_google.dart';
import '../../shared/tarjeta_modo_oscuro.dart';
import 'admin_dashboard_screen.dart';

part 'purchases/admin_profile.dart';
part 'purchases/clients.dart';
part 'purchases/indicators.dart';
part 'purchases/production.dart';
part 'purchases/products.dart';
part 'purchases/modules_menu.dart';
part 'purchases/providers.dart';
part 'purchases/purchase_management.dart';
part 'purchases/sales.dart';
part 'purchases/supplies.dart';

Future<void> _confirmSignOut(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Cerrar sesión'),
      content: const Text('¿Está seguro de que desea cerrar sesión?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: context.pal.rojoBoton(Color(0xFFC9151E)),
          ),
          child: const Text('Cerrar sesión'),
        ),
      ],
    ),
  );

  if (confirmed == true && context.mounted) {
    await AuthService.instance.logout();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }
}

void navigateToBottomModule(BuildContext context, int index) {
  if (index == 0) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    return;
  }

  final (destino, autorizado) = switch (index) {
    1 => (const PurchasesScreen(), () => Permisos.compras),
    2 => (const ProductionModulesScreen(), () => Permisos.produccion),
    3 => (const SalesScreen(), () => Permisos.moduloVentas),
    4 => (const ProfileScreen._desdeInicio(), () => true),
    _ => (const PurchasesScreen(), () => Permisos.compras),
  };
  if (!_esPersonal || !autorizado()) {
    ScaffoldMessenger.of(context).mostrarMensaje(
      'No tienes permiso para acceder a este módulo.',
      tipo: TipoMensaje.error,
      // Inicio y Clientes ya ponen la barra fuera del cuerpo.
      sobreBarraPanel:
          Scaffold.maybeOf(context)?.widget.bottomNavigationBar == null,
    );
    return;
  }

  Navigator.of(context).pushAndRemoveUntil(
    _RutaPersonal(destino, autorizado, sinTransicion: true),
    (route) => route.isFirst,
  );
}

/// Conserva la ruta mientras su gestión siga autorizada. Si se revoca, cierra
/// también los detalles o diálogos abiertos desde esa gestión.
class _RutaPersonal extends MaterialPageRoute<void> {
  _RutaPersonal(Widget pagina, this.autorizado, {this.sinTransicion = false})
    : super(builder: (_) => pagina);

  final bool Function() autorizado;
  final bool sinTransicion;
  final _auth = AuthService.instance;
  bool _cierreProgramado = false;

  @override
  Duration get transitionDuration =>
      sinTransicion ? Duration.zero : super.transitionDuration;

  @override
  Duration get reverseTransitionDuration =>
      sinTransicion ? Duration.zero : super.reverseTransitionDuration;

  @override
  void install() {
    super.install();
    _auth.addListener(_revisarAcceso);
  }

  void _revisarAcceso() {
    if (_cierreProgramado ||
        !_auth.isAuthenticated ||
        (_esPersonal && autorizado())) {
      return;
    }
    _cierreProgramado = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _cierreProgramado = false;
      final nav = navigator;
      if (nav == null ||
          !isActive ||
          !_auth.isAuthenticated ||
          (_esPersonal && autorizado())) {
        return;
      }
      nav.popUntil((ruta) => identical(ruta, this) || ruta.isFirst);
      if (isActive) nav.removeRoute(this);
    });
    binding.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _auth.removeListener(_revisarAcceso);
    super.dispose();
  }
}

void _abrirGestion(
  BuildContext context,
  Widget destino,
  bool Function() autorizado,
) {
  if (_esPersonal && autorizado()) {
    Navigator.of(context).push(_RutaPersonal(destino, autorizado));
  }
}

void openIndicators(BuildContext context) => _abrirGestion(
  context,
  const IndicatorsScreen(),
  () => Permisos.indicadores,
);

void openSupplies(BuildContext context) =>
    _abrirGestion(context, insumosScreen(), () => Permisos.comprasInsumos);

/// Abre Gestión Ventas; [estado] preselecciona el filtro por estado.
void openSalesManagement(BuildContext context, {EstadoVenta? estado}) =>
    _abrirGestion(
      context,
      _SalesManagementScreen(estadoInicial: estado),
      () => Permisos.ventas,
    );

class PurchasesScreen extends StatelessWidget {
  const PurchasesScreen({super.key});

  static const Color red = Color(0xFFC62828);
  static const Color ink = Color(0xFF261B1A);
  static const Color muted = Color(0xFF6E5A58);
  static const Color page = Color(0xFFFFFBFA);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AuthService.instance,
    builder: _conPermisos,
  );

  Widget _conPermisos(BuildContext context, Widget? _) {
    return Scaffold(
      backgroundColor: context.pal.fondoPanel,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: CuerpoConEncabezado(
                encabezado: _buildHeader(context),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    ModuleCard.margenLateral,
                    20,
                    ModuleCard.margenLateral,
                    20,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Compras',
                        style: GoogleFonts.montserrat(
                          color: context.pal.texto(ink),
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Seleccione un módulo para administrar',
                        style: GoogleFonts.poppins(
                          color: context.pal.secundario(muted),
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: ModuleCard.separacion),
                      if (Permisos.comprasCompra) ...[
                        ModuleCard(
                          conOndas: true,
                          indiceEntrada: 0,
                          icon: Icons.shopping_bag_outlined,
                          title: 'Gestión Compras',
                          description: 'Consultar compras',
                          onTap: () => _abrirGestion(
                            context,
                            const PurchaseManagementScreen(),
                            () => Permisos.comprasCompra,
                          ),
                        ),
                        const SizedBox(height: ModuleCard.separacion),
                      ],
                      if (Permisos.comprasInsumos) ...[
                        ModuleCard(
                          conOndas: true,
                          indiceEntrada: Permisos.comprasCompra ? 1 : 0,
                          icon: Icons.inventory_2_outlined,
                          title: 'Insumos',
                          description:
                              'Control de inventario, stock bajo y actualización de unidades.',
                          onTap: () => openSupplies(context),
                        ),
                        const SizedBox(height: ModuleCard.separacion),
                      ],
                      if (Permisos.comprasProveedores)
                        ModuleCard(
                          conOndas: true,
                          indiceEntrada:
                              (Permisos.comprasCompra ? 1 : 0) +
                              (Permisos.comprasInsumos ? 1 : 0),
                          icon: Icons.local_shipping_outlined,
                          title: 'Proveedores',
                          description:
                              'Directorio de contactos, estados e historial de distribuidores.',
                          onTap: () => _abrirGestion(
                            context,
                            const ProviderManagementScreen(),
                            () => Permisos.comprasProveedores,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            _buildBottomNavigation(context),
          ],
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

  Widget _buildBottomNavigation(BuildContext context) =>
      const ModuleBottomNav(selected: 1);
}
