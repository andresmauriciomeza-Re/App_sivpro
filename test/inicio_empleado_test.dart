import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:sivpro_app/admin/screens/admin_dashboard_screen.dart';
import 'package:sivpro_app/admin/screens/purchases_screen.dart';
import 'package:sivpro_app/admin/services/indicators_service.dart';
import 'package:sivpro_app/admin/widgets/module_card.dart';
import 'package:sivpro_app/admin/widgets/period_selector.dart';
import 'package:sivpro_app/admin/widgets/sales_pending_badge.dart';
import 'package:sivpro_app/auth/auth_service.dart';
import 'package:sivpro_app/auth/token_storage.dart';
import 'package:sivpro_app/shared/pending_sales_service.dart';
import 'package:sivpro_app/shared/tiempo_real.dart';
import 'package:sivpro_app/theme/app_theme.dart';

import 'support/backend_falso.dart';
import 'support/pedidos_falsos.dart';

Map<String, dynamic> _ver(String modulo, String nombre) => {
  'modulo': modulo,
  'nombre': nombre,
  'privilegios': ['Ver'],
};

const _sinFuentes =
    'No tienes indicadores disponibles con los permisos asignados.';

const _subtitulo = 'Medición y desempeño de la gestión administrativa';
const _clientes = 'Clientes: frecuentes y mayores consumidores';
const _secciones = [
  'Devoluciones',
  'Productos más vendidos',
  'Comportamiento de las ventas',
  'Productos no conformes por semana',
];

Future<void> _montar(
  WidgetTester tester, {
  ThemeData? tema,
  double ancho = 412,
  double alto = 2600,
  double letra = 1,
  bool esperar = true,
}) async {
  tester.view.physicalSize = Size(ancho, alto);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: tema ?? AppTheme.claro,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(letra)),
        child: child!,
      ),
      home: adminHomeScreen(),
    ),
  );
  if (esperar) await tester.pumpAndSettle();
}

Future<void> _avanzarRuta(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
}

Finder _opcionBarra(String texto) => find.descendant(
  of: find.byType(ModuleBottomNav),
  matching: find.text(texto),
);

/// Etiquetas de la barra inferior, de izquierda a derecha.
List<String> _barra(WidgetTester tester) {
  final textos = find.descendant(
    of: find.byType(ModuleBottomNav),
    matching: find.byType(Text),
  );
  final lista = tester.widgetList<Text>(textos).toList()
    ..sort(
      (a, b) => tester
          .getCenter(find.byWidget(a))
          .dx
          .compareTo(tester.getCenter(find.byWidget(b)).dx),
    );
  return [
    for (final t in lista)
      if ((t.data ?? '').length > 2) t.data!,
  ];
}

void main() {
  late BackendFalso backend;

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    backend = BackendFalso();
    backend.rutas['GET /ventas'] = (_) => respuesta(<Object>[]);
    backend.rutas['GET /productos-no-conformes'] = (_) => respuesta(<Object>[]);
    backend.rutas['GET /insumos'] = (_) => respuesta(<Object>[]);
    backend.rutas['GET /ordenes-produccion'] = (_) => respuesta(<Object>[]);
    backend.rutas['GET /clientes'] = (_) => respuesta(<Object>[]);
  });
  tearDown(() => AuthService.instance.logout());

  Future<void> entrar(String rol, List<Map<String, dynamic>> permisos) async {
    backend.loginComo(rol, permisos: permisos);
    backend.rutas['GET /auth/me'] = (_) =>
        respuesta(usuarioJson(rol: rol, permisos: permisos));
    await AuthService.instance.login('ana@correo.com', 'Clave1234');
  }

  for (final (hora, saludo, rol, permisoDashboard) in [
    (5, 'Buenos días', 'Administrador', true),
    (12, 'Buenas tardes', 'Empleado', false),
    (19, 'Buenas noches', 'Empleado', false),
  ]) {
    testWidgets('Inicio saluda a las $hora con $saludo', (tester) async {
      SaludoInicioPanel.reloj = () => DateTime(2026, 11, 29, hora);
      addTearDown(() => SaludoInicioPanel.reloj = DateTime.now);
      await entrar(rol, [
        if (permisoDashboard) _ver('Dashboard', 'Dashboard'),
        _ver('Ventas', 'Ventas'),
      ]);
      await _montar(tester);
      expect(find.text('¡$saludo, Ana!'), findsOneWidget);
      expect(find.text('👋'), findsOneWidget);
    });
  }

  testWidgets('Inicio recalcula el saludo al volver a primer plano', (
    tester,
  ) async {
    var hora = 4;
    SaludoInicioPanel.reloj = () => DateTime(2026, 11, 29, hora);
    addTearDown(() => SaludoInicioPanel.reloj = DateTime.now);
    await entrar('Empleado', [_ver('Ventas', 'Ventas')]);
    await _montar(tester);
    expect(find.text('¡Buenas noches, Ana!'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    hora = 5;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('¡Buenos días, Ana!'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('cerrar un selector de Inicio no vuelve a animar el saludo', (
    tester,
  ) async {
    await entrar('Empleado', [_ver('Ventas', 'Ventas')]);
    await _montar(tester);

    final selector = find.byType(SelectorPeriodo<int>).first;
    final mes = nombresMes[ahoraBogota().month - 1];
    final etiqueta = mes[0].toUpperCase() + mes.substring(1);
    final opacidad = find.descendant(
      of: find.byType(SaludoInicioPanel),
      matching: find.byType(Opacity),
    );
    await tester.tap(selector);
    await tester.pumpAndSettle();
    await tester.tap(find.text(etiqueta).last);
    await tester.pump();

    expect(tester.widget<Opacity>(opacidad).opacity, 1);
  });

  group('Empleado', () {
    testWidgets('con Indicadores: el Inicio los muestra sin las tarjetas '
        'Ventas ni Indicadores', (tester) async {
      await entrar('Empleado', [
        _ver('Ventas', 'Ventas'),
        _ver('Ventas', 'Devoluciones'),
        _ver('Producción', 'Producto No Conforme'),
      ]);
      await _montar(tester);
      expect(find.text('Inicio'), findsWidgets);
      expect(find.text(_clientes), findsNothing);
      expect(find.text(_subtitulo), findsOneWidget);
      expect(find.text('Seleccione un módulo'), findsNothing);
      expect(find.byType(SelectorPeriodo<int>), findsNWidgets(2));
      for (final seccion in _secciones) {
        expect(find.text(seccion), findsOneWidget);
      }
      expect(find.byType(ModuleCard), findsNothing);
      expect(find.byIcon(Icons.arrow_back), findsNothing);
      expect(_barra(tester), ['Inicio', 'Ventas', 'Mi Perfil']);
      expect(backend.a('GET /ventas'), hasLength(1));
      expect(backend.a('GET /productos-no-conformes'), hasLength(1));
    });

    testWidgets('cambiar mes y año recalcula sin pedir de nuevo y no se '
        'duplican peticiones al volver al Inicio', (tester) async {
      await entrar('Empleado', [_ver('Ventas', 'Ventas')]);
      await _montar(tester);
      final ahora = ahoraBogota();
      final mes = nombresMes[ahora.month - 1];
      await tester.tap(find.text(mes[0].toUpperCase() + mes.substring(1)));
      await tester.pumpAndSettle();
      // El mes vecino queda visible en el menú (no hace falta desplazarlo).
      final vecino = nombresMes[ahora.month == 1 ? 1 : ahora.month - 2];
      final otro = vecino[0].toUpperCase() + vecino.substring(1);
      await tester.tap(find.text(otro).last);
      await tester.pumpAndSettle();
      expect(find.text(otro), findsOneWidget);
      await tester.tap(find.text('${ahora.year}'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('${ahora.year - 1}').last);
      await tester.pumpAndSettle();
      expect(find.text('${ahora.year - 1}'), findsOneWidget);
      expect(backend.a('GET /ventas'), hasLength(1));

      // Mi Perfil y de vuelta a Inicio: el Inicio sigue montado debajo.
      await tester.tap(find.text('Mi Perfil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Inicio').last);
      await tester.pumpAndSettle();
      expect(find.text(_subtitulo), findsOneWidget);
      expect(backend.a('GET /ventas'), hasLength(1));
    });

    testWidgets('con otros módulos conserva sus tarjetas debajo', (
      tester,
    ) async {
      await entrar('Empleado', [
        _ver('Ventas', 'Ventas'),
        _ver('Compras', 'Insumos'),
        _ver('Producción', 'Orden de Producción'),
      ]);
      await _montar(tester);
      expect(find.text(_subtitulo), findsOneWidget);
      expect(find.byType(ModuleCard), findsNWidgets(2));
      expect(find.text('Compras'), findsWidgets);
      expect(find.text('Órdenes de producción y productos.'), findsOneWidget);
      expect(find.text('Clientes y gestión de ventas.'), findsNothing);
      expect(
        tester.getTopLeft(find.byType(ModuleCard).first).dy,
        greaterThan(tester.getTopLeft(find.text(_secciones[2])).dy),
      );
      expect(find.text(_secciones.last), findsNothing);
      expect(backend.a('GET /productos-no-conformes'), isEmpty);
    });

    for (final estado in [403, 503]) {
      testWidgets('no conformes responde $estado en Inicio', (tester) async {
        await entrar('Empleado', [
          _ver('Ventas', 'Ventas'),
          _ver('Producción', 'Producto No Conforme'),
        ]);
        backend.rutas['GET /productos-no-conformes'] = (_) =>
            errorBackend(estado, 'Respuesta de prueba');
        await _montar(tester);

        if (estado == 403) {
          expect(find.text(_secciones.last), findsNothing);
          expect(find.text('Reintentar'), findsNothing);
          expect(find.text('Respuesta de prueba'), findsNothing);
        } else {
          expect(find.text(_secciones.last), findsOneWidget);
          expect(find.text('Reintentar'), findsOneWidget);
          backend.rutas['GET /productos-no-conformes'] = (_) =>
              respuesta(<Object>[]);
          await tester.tap(find.text('Reintentar'));
          await tester.pumpAndSettle();
          expect(backend.a('GET /productos-no-conformes'), hasLength(2));
          expect(find.text('Reintentar'), findsNothing);
        }
        expect(find.text(_secciones[2]), findsOneWidget);
      });
    }

    testWidgets('403 de ventas oculta sus tres indicadores en Inicio', (
      tester,
    ) async {
      await entrar('Empleado', [
        _ver('Ventas', 'Ventas'),
        _ver('Ventas', 'Devoluciones'),
        _ver('Producción', 'Producto No Conforme'),
      ]);
      backend.rutas['GET /ventas'] = (_) => errorBackend(403, 'Sin acceso');
      await _montar(tester);
      for (final seccion in _secciones.take(3)) {
        expect(find.text(seccion), findsNothing);
      }
      expect(find.text('Reintentar'), findsNothing);
      expect(find.text(_secciones.last), findsOneWidget);
    });

    testWidgets('sin Indicadores: sin indicadores ni tarjeta Ventas', (
      tester,
    ) async {
      await entrar('Empleado', [
        _ver('Ventas', 'Clientes'),
        _ver('Compras', 'Insumos'),
      ]);
      await _montar(tester);
      expect(find.text(_subtitulo), findsNothing);
      expect(find.byType(SelectorPeriodo<int>), findsNothing);
      expect(find.text('Seleccione un módulo'), findsOneWidget);
      expect(find.byType(ModuleCard), findsOneWidget);
      expect(find.text('Compras, insumos y proveedores.'), findsOneWidget);
      expect(backend.a('GET /ventas'), isEmpty);
    });

    testWidgets('sin permisos móviles: estado vacío existente', (tester) async {
      await entrar('Empleado', []);
      await _montar(tester);
      expect(find.byType(ModuleCard), findsNothing);
      expect(
        find.text('Tu rol no tiene módulos disponibles en la app móvil.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    for (final oscuro in [false, true]) {
      testWidgets('sin desborde a 320 dp con letra al 130 % en '
          '${oscuro ? 'oscuro' : 'claro'}', (tester) async {
        await entrar('Empleado', [
          _ver('Ventas', 'Ventas'),
          _ver('Compras', 'Insumos'),
        ]);
        await _montar(
          tester,
          tema: oscuro ? AppTheme.oscuro : AppTheme.claro,
          ancho: 320,
          letra: 1.3,
        );
        expect(find.text(_subtitulo), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('Administrador: su Inicio y su pantalla de Indicadores siguen '
      'igual (con flecha de volver)', (tester) async {
    await entrar('Administrador', [
      _ver('Ventas', 'Ventas'),
      _ver('Ventas', 'Devoluciones'),
    ]);
    await _montar(tester);
    expect(find.text('Seleccione un módulo'), findsOneWidget);
    expect(find.text('Clientes y gestión de ventas.'), findsOneWidget);
    expect(find.text('Medición y desempeño de la gestión.'), findsOneWidget);
    expect(find.text(_subtitulo), findsNothing);
    expect(backend.a('GET /ventas'), isEmpty);

    await tester.tap(find.text('Medición y desempeño de la gestión.'));
    await tester.pumpAndSettle();
    expect(find.byType(IndicatorsScreen), findsOneWidget);
    expect(find.text('Indicadores'), findsOneWidget);
    expect(find.text(_subtitulo), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(find.byType(SelectorPeriodo<int>), findsNWidgets(2));
    expect(find.text(_clientes), findsNothing);
    for (final seccion in _secciones) {
      expect(find.text(seccion), findsOneWidget);
    }
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.text('Seleccione un módulo'), findsOneWidget);
  });

  group('permisos del Dashboard y del panel', () {
    final dashboard = _ver('Dashboard', 'Dashboard');
    final ventas = _ver('Ventas', 'Ventas');
    final clientes = _ver('Ventas', 'Clientes');
    final insumos = _ver('Compras', 'Insumos');
    final proveedores = _ver('Compras', 'Proveedores');
    final ordenes = _ver('Producción', 'Orden de Producción');
    final productos = _ver('Producción', 'Productos');

    testWidgets('Administrador ve las gestiones de consulta asignadas', (
      tester,
    ) async {
      await entrar('Administrador', [
        dashboard,
        proveedores,
        insumos,
        ordenes,
        productos,
        ventas,
        clientes,
      ]);
      await _montar(tester);
      expect(_barra(tester), [
        'Inicio',
        'Compras',
        'Producción',
        'Ventas',
        'Mi Perfil',
      ]);
      expect(find.text(_sinFuentes), findsNothing);

      for (final (modulo, gestiones) in [
        ('Compras', ['Insumos', 'Proveedores']),
        ('Producción', ['Órdenes de producción', 'Productos']),
        ('Ventas', ['Gestión Clientes', 'Gestión Ventas']),
      ]) {
        await tester.tap(_opcionBarra(modulo));
        await _avanzarRuta(tester);
        for (final gestion in gestiones) {
          expect(find.widgetWithText(ModuleCard, gestion), findsOneWidget);
        }
        expect(
          find.widgetWithText(ModuleCard, 'Gestión Compras'),
          findsNothing,
        );
        expect(
          find.widgetWithText(ModuleCard, 'Gestión Empleados'),
          findsNothing,
        );
      }
    });

    testWidgets('Administrador parcial ve solamente Proveedores en Compras', (
      tester,
    ) async {
      await entrar('Administrador', [dashboard, proveedores]);
      await _montar(tester);
      expect(find.text(_sinFuentes), findsOneWidget);
      expect(_barra(tester), ['Inicio', 'Compras', 'Mi Perfil']);
      await tester.tap(_opcionBarra('Compras'));
      await _avanzarRuta(tester);
      expect(find.widgetWithText(ModuleCard, 'Proveedores'), findsOneWidget);
      expect(find.byType(ModuleCard), findsOneWidget);
    });

    testWidgets(
      'Empleado con Dashboard y Clientes entra a Ventas por la barra',
      (tester) async {
        final contador = PendingSalesService.instance.count;
        contador.value = 7;
        addTearDown(() => contador.value = 0);
        await entrar('Empleado', [dashboard, clientes]);
        await _montar(tester);
        expect(find.byType(AdminDashboardScreen), findsOneWidget);
        expect(find.byType(SalesPendingBadge), findsNothing);
        expect(find.text(_sinFuentes), findsOneWidget);
        expect(find.text('Ver indicadores'), findsNothing);
        expect(find.text('Ventas completadas hoy'), findsNothing);
        expect(backend.a('GET /ventas'), isEmpty);
        expect(_barra(tester), ['Inicio', 'Ventas', 'Mi Perfil']);
        await tester.tap(_opcionBarra('Ventas'));
        await _avanzarRuta(tester);
        expect(
          find.widgetWithText(ModuleCard, 'Gestión Clientes'),
          findsOneWidget,
        );
        expect(find.widgetWithText(ModuleCard, 'Gestión Ventas'), findsNothing);
      },
    );

    testWidgets(
      'Empleado recibe Ver en Ventas y conserva el acceso de solo consulta',
      (tester) async {
        await entrar('Empleado', [dashboard, clientes]);
        await _montar(tester);
        final auth = AuthService.instance;
        final jwt = await TokenStorage.instance.read();
        expect(find.text(_sinFuentes), findsOneWidget);

        final venta = ventaFila(id: 41, estado: 'Por verificar');
        backend.rutas['GET /ventas'] = (_) => respuesta([venta]);
        backend.rutas['GET /ventas/41'] = (_) => respuesta(venta);
        backend.rutas['GET /auth/me'] = (_) => respuesta(
          usuarioJson(rol: 'Empleado', permisos: [dashboard, clientes, ventas]),
        );
        await auth.refrescarPerfil();
        await tester.pumpAndSettle();

        expect(_barra(tester), ['Inicio', 'Ventas', 'Mi Perfil']);
        expect(find.text(_sinFuentes), findsNothing);
        expect(find.text('Ventas completadas hoy'), findsOneWidget);
        expect(find.text('Ventas por verificar'), findsOneWidget);
        expect(find.text('Insumos en nivel mínimo'), findsNothing);
        expect(find.text('Resumen de Hoy'), findsNothing);

        await tester.tap(find.text('Ver indicadores'));
        await tester.pumpAndSettle();
        expect(find.text('Comportamiento de las ventas'), findsOneWidget);
        expect(find.text('Productos no conformes por semana'), findsNothing);
        expect(backend.a('GET /productos-no-conformes'), isEmpty);
        expect(backend.a('GET /insumos'), isEmpty);
        expect(backend.a('GET /ordenes-produccion'), isEmpty);

        await tester.tap(_opcionBarra('Ventas'));
        await _avanzarRuta(tester);
        expect(
          find.widgetWithText(ModuleCard, 'Gestión Clientes'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(ModuleCard, 'Gestión Ventas'),
          findsOneWidget,
        );
        await tester.tap(find.byTooltip('Abrir Gestión Ventas'));
        await _avanzarRuta(tester);
        await _avanzarRuta(tester);
        await tester.tap(find.byTooltip('Ver detalle'));
        await tester.pumpAndSettle();

        expect(backend.a('GET /ventas/41'), hasLength(1));
        expect(find.text('Venta VEN-041'), findsOneWidget);
        expect(backend.a('GET /ventas/41/pagos'), isEmpty);
        expect(find.text('Acciones'), findsNothing);
        expect(find.text('Aceptar venta'), findsNothing);
        expect(find.text('Rechazar'), findsNothing);
        expect(find.text('Confirmar pago'), findsNothing);
        expect(find.text('Anular venta'), findsNothing);
        expect(
          auth.puedeVer('Ventas', 'Ventas', privilegio: 'Editar'),
          isFalse,
        );
        expect(await TokenStorage.instance.read(), jwt);
      },
    );

    testWidgets('Empleado con solo Dashboard conserva el saludo y la fecha', (
      tester,
    ) async {
      await entrar('Empleado', [dashboard]);
      await _montar(tester, ancho: 320, letra: 1.3);
      expect(find.byType(SaludoInicioPanel), findsOneWidget);
      expect(find.textContaining('Resumen del día —'), findsOneWidget);
      expect(find.text('Resumen del día'), findsOneWidget);
      expect(find.text(_sinFuentes), findsOneWidget);
      expect(_barra(tester), ['Inicio', 'Mi Perfil']);
      for (final ruta in [
        'GET /ventas',
        'GET /insumos',
        'GET /ordenes-produccion',
      ]) {
        expect(backend.a(ruta), isEmpty);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('Dashboard autorizado distingue respuestas vacías', (
      tester,
    ) async {
      await entrar('Administrador', [dashboard, ventas, insumos, ordenes]);
      await _montar(tester);
      expect(find.text('No hay registros de ventas.'), findsOneWidget);
      expect(find.text('No hay insumos disponibles.'), findsOneWidget);
      expect(
        find.text('No hay órdenes activas ni completadas hoy.'),
        findsOneWidget,
      );
      expect(find.text('Ver indicadores'), findsOneWidget);
      expect(find.text(_sinFuentes), findsNothing);
    });

    testWidgets('Dashboard distingue carga, problemas de red y autorización', (
      tester,
    ) async {
      final pendiente = Completer<http.Response>();
      backend.rutas['GET /ventas'] = (_) => pendiente.future;
      backend.rutas['GET /insumos'] = (_) =>
          errorBackend(403, 'Insumos prohibidos');
      backend.rutas['GET /ordenes-produccion'] = (_) =>
          errorBackend(403, 'Órdenes prohibidas');
      await entrar('Administrador', [dashboard, ventas, insumos, ordenes]);
      await _montar(tester, esperar: false);
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('No hay registros de ventas.'), findsNothing);

      pendiente.completeError(http.ClientException('Conexión interrumpida'));
      await tester.pumpAndSettle();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(
        find.textContaining('No se pudo conectar con el servidor'),
        findsOneWidget,
      );
      expect(
        find.text('No tienes autorización para consultar los insumos.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'No tienes autorización para consultar las órdenes de producción.',
        ),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsNWidgets(3));
      expect(find.text(_sinFuentes), findsNothing);
      expect(find.text('No hay registros de ventas.'), findsNothing);
    });

    testWidgets(
      'la raíz cambia al conceder y revocar Dashboard sin cerrar sesión',
      (tester) async {
        final auth = AuthService.instance;
        await entrar('Empleado', [clientes]);
        await _montar(tester);
        final jwt = await TokenStorage.instance.read();
        expect(find.byType(ModulesMenuScreen), findsOneWidget);

        for (final (permisos, raiz) in [
          ([dashboard, clientes], AdminDashboardScreen),
          ([clientes], ModulesMenuScreen),
        ]) {
          backend.rutas['GET /auth/me'] = (_) =>
              respuesta(usuarioJson(rol: 'Empleado', permisos: permisos));
          await auth.refrescarPerfil();
          await tester.pumpAndSettle();
          expect(find.byType(raiz), findsOneWidget);
          expect(_barra(tester), ['Inicio', 'Ventas', 'Mi Perfil']);
          expect(auth.rol, UserRole.empleado);
          expect(await TokenStorage.instance.read(), jwt);
        }
        expect(backend.a('POST /auth/login'), hasLength(1));
      },
    );

    testWidgets(
      'el Dashboard actualiza las fuentes autorizadas sin recrearse',
      (tester) async {
        await entrar('Administrador', [dashboard]);
        await _montar(tester);
        final estado = tester.state(find.byType(AdminDashboardScreen));
        expect(backend.a('GET /ventas'), isEmpty);

        backend.rutas['GET /auth/me'] = (_) => respuesta(
          usuarioJson(rol: 'Administrador', permisos: [dashboard, ventas]),
        );
        await AuthService.instance.refrescarPerfil();
        await tester.pumpAndSettle();
        expect(tester.state(find.byType(AdminDashboardScreen)), same(estado));
        expect(find.text('No hay registros de ventas.'), findsOneWidget);
        expect(backend.a('GET /ventas'), hasLength(1));

        backend.rutas['GET /auth/me'] = (_) =>
            respuesta(usuarioJson(rol: 'Administrador', permisos: [dashboard]));
        await AuthService.instance.refrescarPerfil();
        await tester.pumpAndSettle();
        expect(tester.state(find.byType(AdminDashboardScreen)), same(estado));
        expect(find.text(_sinFuentes), findsOneWidget);
        expect(find.text('Ventas completadas hoy'), findsNothing);
      },
    );

    testWidgets('un evento actualiza permisos con la gestión abierta y retira '
        'las rutas revocadas', (tester) async {
      final eventos = EventosFalsos()..instalar();
      await entrar('Empleado', [dashboard, ventas, clientes]);
      TiempoReal.instance.iniciarSesion();
      try {
        await _montar(tester);
        final jwt = await TokenStorage.instance.read();
        await tester.tap(_opcionBarra('Ventas'));
        await _avanzarRuta(tester);
        await tester.tap(find.byTooltip('Abrir Gestión Clientes'));
        await _avanzarRuta(tester);
        await _avanzarRuta(tester);
        expect(backend.a('GET /clientes'), hasLength(1));

        backend.rutas['GET /auth/me'] = (_) => respuesta(
          usuarioJson(rol: 'Empleado', permisos: [dashboard, ventas]),
        );
        eventos.cambio('roles', null);
        await tester.pump();
        await _avanzarRuta(tester);
        await _avanzarRuta(tester);
        expect(find.byType(SalesScreen), findsOneWidget);
        expect(
          find.widgetWithText(ModuleCard, 'Gestión Ventas'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(ModuleCard, 'Gestión Clientes'),
          findsNothing,
        );
        expect(backend.a('GET /auth/me'), hasLength(1));

        backend.rutas['GET /auth/me'] = (_) =>
            respuesta(usuarioJson(rol: 'Empleado', permisos: [dashboard]));
        eventos.cambio('empleados', null);
        await tester.pump();
        await _avanzarRuta(tester);
        await _avanzarRuta(tester);
        expect(find.byType(SalesScreen), findsNothing);
        expect(find.byType(AdminDashboardScreen), findsOneWidget);
        expect(_barra(tester), ['Inicio', 'Mi Perfil']);
        expect(AuthService.instance.isAuthenticated, isTrue);
        expect(await TokenStorage.instance.read(), jwt);
        expect(backend.a('GET /auth/me'), hasLength(2));
      } finally {
        await eventos.cerrar();
      }
    });
  });
}
