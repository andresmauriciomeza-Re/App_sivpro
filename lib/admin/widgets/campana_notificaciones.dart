import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../shared/gama_dispositivo.dart';
import '../../shared/medidas_encabezado.dart';
import '../../theme/app_colors.dart';
import '../../theme/paleta_app.dart';
import '../notificaciones/notificaciones_repository.dart';
import '../screens/notificaciones_screen.dart';
import 'sales_pending_badge.dart';

/// Campana del encabezado del panel: abre Notificaciones y muestra cuántas
/// hay sin leer (hasta "9+").
class CampanaNotificaciones extends StatefulWidget {
  const CampanaNotificaciones({
    super.key,
    this.diametro = MedidasEncabezado.avatar,
  });

  /// Diámetro del círculo (la zona táctil es de al menos 44 × 44).
  final double diametro;

  @override
  State<CampanaNotificaciones> createState() => _CampanaNotificacionesState();
}

class _CampanaNotificacionesState extends State<CampanaNotificaciones>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _animacion = AnimationController(vsync: this, value: 1);
  late final StreamSubscription<void> _novedades;
  bool _visible = false;
  bool _breve = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _novedades = NotificacionesLocal.instance.pulsosCampana.listen((_) {
      final estado = WidgetsBinding.instance.lifecycleState;
      if (!mounted ||
          !_visible ||
          (estado != null && estado != AppLifecycleState.resumed)) {
        return;
      }
      _animacion.duration = Duration(milliseconds: _breve ? 420 : 900);
      _animacion.forward(from: 0);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        TickerMode.valuesOf(context).enabled;
    _breve = GamaDispositivo.baja || MediaQuery.disableAnimationsOf(context);
    if (!_visible && _animacion.isAnimating) _animacion.value = 1;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _animacion.isAnimating) {
      _animacion.value = 1;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_novedades.cancel());
    _animacion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final diametro = widget.diametro;
    final pal = context.pal;
    final anchoTactil = diametro < 44 ? 44.0 : diametro;
    final margen = (anchoTactil - diametro) / 2;
    // Compensa el píxel extra de radio y conserva el hueco con el avatar.
    final margenDerecho = margen + 1;
    return ValueListenableBuilder<int>(
      valueListenable: NotificacionesRepository.instance.conteoNoLeidas,
      builder: (context, sinLeer, _) => Semantics(
        button: true,
        label: sinLeer == 0
            ? 'Notificaciones'
            : 'Notificaciones, $sinLeer sin leer',
        excludeSemantics: true,
        child: InkResponse(
          radius: 24,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const NotificacionesScreen()),
          ),
          child: SizedBox(
            width: anchoTactil,
            height: anchoTactil,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Positioned(
                  top: margen,
                  right: margenDerecho,
                  child: Container(
                    width: diametro,
                    height: diametro,
                    decoration: BoxDecoration(
                      color: pal.tarjeta(AppColors.page),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: pal.borde(AppColors.headerDivider),
                      ),
                    ),
                    child: AnimatedBuilder(
                      animation: _animacion,
                      child: Icon(
                        Icons.notifications_none,
                        color: pal.texto(AppColors.ink),
                        size: diametro * 0.55,
                      ),
                      builder: (_, icono) {
                        final t = _animacion.value;
                        final amplitud = _breve ? 0.15 : 0.36;
                        final ciclos = _breve ? 2 : 3;
                        final restante = 1 - t;
                        return Transform.rotate(
                          alignment: Alignment.topCenter,
                          angle:
                              amplitud *
                              restante *
                              restante *
                              math.sin(2 * math.pi * ciclos * t),
                          child: icono,
                        );
                      },
                    ),
                  ),
                ),
                if (sinLeer > 0)
                  Positioned(
                    top: margen,
                    right: margenDerecho - 6,
                    child: AnimatedBuilder(
                      animation: _animacion,
                      child: SalesPendingBadge(count: sinLeer, tope: 9),
                      builder: (_, insignia) => Transform.scale(
                        scale:
                            1 +
                            (_breve ? 0.06 : 0.13) *
                                math.sin(math.pi * _animacion.value),
                        child: insignia,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
