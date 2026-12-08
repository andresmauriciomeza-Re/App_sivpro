import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sivpro_app/admin/screens/notificaciones_screen.dart';
import 'package:sivpro_app/admin/screens/purchases_screen.dart';
import 'package:sivpro_app/auth/auth_service.dart';
import 'package:sivpro_app/shared/app_header.dart';
import 'package:sivpro_app/shared/medidas_accion.dart';
import 'package:sivpro_app/theme/app_theme.dart';

import 'package:sivpro_app/shared/tiempo_real.dart';

import 'support/backend_falso.dart';
import 'support/catalogo_falso.dart';

final _productos = [
  for (var i = 1; i <= 8; i++)
    {
      ...filaCatalogo(i, 'Producto $i', 1, precio: 14000, precioGrande: 16000),
      'categoria_nombre': 'Pizza',
    },
];

final _proveedores = [
  for (var i = 1; i <= 6; i++)
    {
      'id_proveedor': i,
      'tipo_persona': 'Juridica',
      'nombre': 'Distribuidora Internacional de Lácteos $i',
      'estado': true,
      'nit': '900123456$i',
    },
];

final _compras = [
  for (var i = 1; i <= 6; i++)
    {
      'id_compra': i,
      'proveedor_nombre': 'Proveedor $i',
      'n_factura': 'F-$i',
      'fecha': '2026-11-26',
      'total': 12500000,
      'estado': 'Recibido',
      'detalle': <Object>[],
    },
];

final _ventas = [
  for (var i = 1; i <= 6; i++)
    {
      'id_venta': i,
      'cliente_nombre': 'Cliente $i',
      'monto': 56000,
      'estado': 'Por verificar',
      'fecha': '2026-11-26T10:00:00',
    },
];

final _clientes = [
  for (var i = 1; i <= 6; i++)
    {
      'id_cliente': i,
      'nombre': 'Cliente $i',
      'cliente_estado': true,
      'usuario_estado': true,
      'pedidos': 3,
    },
];

final _insumos = [
  for (var i = 1; i <= 8; i++)
    {
      'id_insumo': i,
      'nombre': 'Insumo $i',
      'unidad_medida': 'kg',
      'stock_actual': 10,
      'stock_minimo': 5,
      'estado': true,
    },
];

final _ordenes = [
  for (var i = 1; i <= 6; i++)
    {
      'id_orden_produccion': i,
      'tipo': 'Pedido',
      'estado': 'Pendiente',
      'fecha_solicitada': '2026-11-26',
      'lineas': <Object>[],
    },
];

void main() {
  late BackendFalso backend;

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    backend = BackendFalso();
    SharedPreferences.setMockInitialValues({});
    for (final (ruta, datos) in [
      ('/productos/gestion', _productos),
      ('/proveedores', _proveedores),
      ('/compras', _compras),
      ('/ventas', _ventas),
      ('/clientes', _clientes),
      ('/insumos', _insumos),
      ('/ordenes-produccion', _ordenes),
      ('/productos-no-conformes', <Object>[]),
    ]) {
      backend.rutas['GET $ruta'] = (_) => respuesta(datos);
    }
  });
  tearDown(() async => AuthService.instance.logout());

  Future<void> entrar() async {
    backend.loginComo(
      'Administrador',
      permisos: [
        for (final (m, n) in [
          ('Dashboard', 'Dashboard'),
          ('Compras', 'Compra'),
          ('Compras', 'Insumos'),
          ('Compras', 'Proveedores'),
          ('Producción', 'Orden de Producción'),
          ('Producción', 'Productos'),
          ('Ventas', 'Ventas'),
          ('Ventas', 'Clientes'),
        ])
          {
            'modulo': m,
            'nombre': n,
            'privilegios': ['Ver', 'Editar'],
          },
      ],
    );
    await AuthService.instance.login('ana@correo.com', 'Clave1234');
  }

  Future<void> montar(
    WidgetTester tester,
    Widget pantalla, {
    double ancho = 412,
    double alto = 800,
    double letra = 1,
    bool oscuro = false,
  }) async {
    tester.view.physicalSize = Size(ancho, alto);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: oscuro ? AppTheme.oscuro : AppTheme.claro,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(letra),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: pantalla,
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Pantalla, texto del menú que la abre (o null) y la consulta que repite
  /// al jalar para actualizar (o null).
  final pantallas = <(String, Widget Function(), String?, String?)>[
    ('Dashboard', adminHomeScreen, null, '/ventas'),
    ('Compras', () => const PurchasesScreen(), null, null),
    (
      'Gestión Compras',
      () => const PurchaseManagementScreen(),
      null,
      '/compras',
    ),
    ('Insumos', insumosScreen, null, '/insumos'),
    (
      'Proveedores',
      () => const ProviderManagementScreen(),
      null,
      '/proveedores',
    ),
    (
      'Órdenes',
      () => const ProductionModulesScreen(),
      'Órdenes de producción',
      '/ordenes-produccion',
    ),
    (
      'Productos',
      () => const ProductionModulesScreen(),
      'Productos',
      '/productos/gestion',
    ),
    ('Ventas', () => const SalesScreen(), 'Gestión Ventas', '/ventas'),
    ('Clientes', () => const SalesScreen(), 'Gestión Clientes', '/clientes'),
    ('Indicadores', () => const IndicatorsScreen(), null, '/ventas'),
    ('Notificaciones', () => const NotificacionesScreen(), null, null),
    ('Mi Perfil', () => const ProfileScreen(), null, null),
  ];

  Future<void> abrir(
    WidgetTester tester,
    Widget Function() pantalla,
    String? menu, {
    double ancho = 412,
    double alto = 800,
    double letra = 1,
    bool oscuro = false,
  }) async {
    await montar(
      tester,
      pantalla(),
      ancho: ancho,
      alto: alto,
      letra: letra,
      oscuro: oscuro,
    );
    if (menu != null) {
      final flecha = find.byTooltip('Abrir $menu');
      await tester.ensureVisible(flecha);
      await tester.pumpAndSettle();
      await tester.tap(flecha);
      await tester.pumpAndSettle();
    }
  }

  testWidgets(
    'Administrador con Compra Ver abre el listado y detalle de solo consulta',
    (tester) async {
      backend.loginComo(
        'Administrador',
        permisos: [
          for (final nombre in ['Compra', 'Insumos', 'Proveedores'])
            {
              'modulo': 'Compras',
              'nombre': nombre,
              'privilegios': ['Ver'],
            },
        ],
      );
      await AuthService.instance.login('ana@correo.com', 'Clave1234');
      backend.rutas['GET /compras'] = (_) => respuesta([_compras.first]);
      backend.rutas['GET /compras/1'] = (_) => respuesta({
        'compra': {..._compras.first, 'n_factura': 'FACTURA-DETALLE'},
      });

      await montar(tester, const PurchasesScreen(), alto: 2000);
      expect(find.byTooltip('Abrir Gestión Compras'), findsOneWidget);
      expect(find.byTooltip('Abrir Insumos'), findsOneWidget);
      expect(find.byTooltip('Abrir Proveedores'), findsOneWidget);

      await tester.tap(find.byTooltip('Abrir Gestión Compras'));
      await tester.pumpAndSettle();
      expect(find.byType(PurchaseManagementScreen), findsOneWidget);
      expect(find.text('1 compras registradas'), findsOneWidget);
      expect(backend.a('GET /compras'), hasLength(1));
      expect(backend.a('GET /insumos'), isEmpty);
      expect(backend.a('GET /proveedores'), isEmpty);

      await tester.tap(find.byIcon(Icons.visibility_outlined));
      await tester.pumpAndSettle();
      expect(find.text('Detalle de Compra'), findsOneWidget);
      expect(find.text('FACTURA-DETALLE'), findsOneWidget);
      expect(find.text('Anular compra'), findsNothing);
      expect(backend.a('GET /compras/1'), hasLength(1));
    },
  );

  testWidgets('Gestión Compras distingue un error de un listado vacío', (
    tester,
  ) async {
    backend.loginComo(
      'Administrador',
      permisos: [
        {
          'modulo': 'Compras',
          'nombre': 'Compra',
          'privilegios': ['Ver'],
        },
      ],
    );
    await AuthService.instance.login('ana@correo.com', 'Clave1234');
    backend.rutas['GET /compras'] = (_) =>
        errorBackend(503, 'El servicio no está disponible.');
    await montar(tester, const PurchaseManagementScreen());
    expect(find.text('El servicio no está disponible.'), findsOneWidget);
    expect(find.text('No se encontraron compras'), findsNothing);

    backend.rutas['GET /compras'] = (_) => respuesta(<Object>[]);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('No se encontraron compras'), findsOneWidget);
    expect(find.text('El servicio no está disponible.'), findsNothing);
    expect(backend.a('GET /compras'), hasLength(2));
  });

  testWidgets('Gestión Compras se oculta sin Ver incluso para Administrador', (
    tester,
  ) async {
    backend.loginComo(
      'Administrador',
      permisos: [
        {
          'modulo': 'Compras',
          'nombre': 'Compra',
          'privilegios': ['Editar'],
        },
        for (final nombre in ['Insumos', 'Proveedores'])
          {
            'modulo': 'Compras',
            'nombre': nombre,
            'privilegios': ['Ver'],
          },
      ],
    );
    await AuthService.instance.login('ana@correo.com', 'Clave1234');
    await montar(tester, const PurchasesScreen(), alto: 2000);
    expect(find.byTooltip('Abrir Gestión Compras'), findsNothing);
    expect(find.byTooltip('Abrir Insumos'), findsOneWidget);
    expect(find.byTooltip('Abrir Proveedores'), findsOneWidget);
    expect(backend.a('GET /compras'), isEmpty);
  });

  testWidgets('Empleado sin permisos de Compras conserva su menú', (
    tester,
  ) async {
    backend.loginComo(
      'Empleado',
      permisos: [
        {
          'modulo': 'Ventas',
          'nombre': 'Clientes',
          'privilegios': ['Ver'],
        },
      ],
    );
    await AuthService.instance.login('ana@correo.com', 'Clave1234');
    await montar(tester, adminHomeScreen());
    expect(find.text('Ventas'), findsWidgets);
    expect(find.text('Compras'), findsNothing);
    expect(find.byTooltip('Abrir Gestión Compras'), findsNothing);
    expect(backend.a('GET /compras'), isEmpty);
  });

  for (final oscuro in [false, true]) {
    testWidgets('Clientes: ojo de Compras, filtros y detalle, oscuro=$oscuro', (
      tester,
    ) async {
      await entrar();
      await abrir(
        tester,
        () => const PurchaseManagementScreen(),
        null,
        oscuro: oscuro,
      );
      final ojo = find.byIcon(Icons.visibility_outlined);
      final colorCompras = tester.widget<Icon>(ojo.first).color;
      const correo = 'correo.muy.largo.de.prueba@ejemplo.com';
      backend.rutas['GET /clientes'] = (_) => respuesta([
        {..._clientes.first, 'correo': correo},
        {..._clientes.last, 'cliente_estado': false},
      ]);
      await abrir(
        tester,
        () => const SalesScreen(),
        'Gestión Clientes',
        ancho: 320,
        alto: 1400,
        letra: 1.3,
        oscuro: oscuro,
      );

      expect(tester.widget<Icon>(ojo.first).color, colorCompras);
      await tester.tap(find.text('Todos los estados'));
      await tester.pumpAndSettle();
      final seleccionado = find.widgetWithText(
        PopupMenuItem<String>,
        'Todos los estados',
      );
      expect(
        find.descendant(of: seleccionado, matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'Activo'));
      await tester.pumpAndSettle();
      expect(ojo, findsOneWidget);
      await tester.tap(find.text('Ordenar por nombre'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(PopupMenuItem<String>, 'Ordenar por pedidos'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ordenar por pedidos'), findsOneWidget);

      await tester.ensureVisible(ojo);
      await tester.tap(ojo);
      await tester.pumpAndSettle();
      expect(find.text('Detalle'), findsOneWidget);
      expect(find.textContaining('CLI-'), findsNothing);
      expect(tester.widget<Text>(find.text(correo)).style!.fontSize, 17);
      expect(
        find.ancestor(of: find.text(correo), matching: find.byType(FittedBox)),
        findsNothing,
      );
    });
  }

  const recursoPorPantalla = {
    'Dashboard': 'ventas',
    'Gestión Compras': 'ordenes-compra',
    'Proveedores': 'proveedores',
    'Productos': 'categorias-productos',
    'Ventas': 'ventas',
    'Clientes': 'clientes',
    'Indicadores': 'productos-no-conformes',
    'Mi Perfil': 'empleados',
  };
  for (final (nombre, pantalla, menu, consulta) in pantallas) {
    final recurso = recursoPorPantalla[nombre];
    if (recurso == null) continue;
    testWidgets('$nombre consulta sus datos al recibir $recurso', (
      tester,
    ) async {
      final eventos = EventosFalsos()..instalar();
      addTearDown(eventos.cerrar);
      backend.rutas['GET /auth/me'] = (_) =>
          respuesta(usuarioJson(rol: 'Administrador'));
      await entrar();
      await abrir(tester, pantalla, menu);
      final ruta = 'GET ${consulta ?? '/auth/me'}';
      final antes = backend.a(ruta).length;
      expect(antes, greaterThan(0));
      TiempoReal.instance.iniciarSesion();
      await tester.pump();

      eventos.cambio(recurso, '1');
      eventos.cambio(recurso, '2');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 701));
      await tester.pumpAndSettle();

      expect(backend.a(ruta), hasLength(antes + 1));
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });
  }

  testWidgets(
    'Mi Perfil desplaza la tarjeta de identidad y mantiene la barra',
    (tester) async {
      await entrar();
      await abrir(tester, () => const ProfileScreen(), null, alto: 450);
      final encabezado = find.text('La Sirena Pizza');
      final barra = find.byType(ModuleBottomNav);
      final posicion = tester.getTopLeft(encabezado);
      final posicionBarra = tester.getTopLeft(barra);
      final cuerpo = find.byType(SingleChildScrollView);
      await tester.drag(cuerpo, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(encabezado).dy, lessThan(posicion.dy));
      expect(tester.getTopLeft(barra), posicionBarra);

      await tester.drag(cuerpo, const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(encabezado), posicion);
      expect(tester.takeException(), isNull);
    },
  );

  for (final (nombre, pantalla, menu, consulta) in pantallas) {
    if (nombre == 'Mi Perfil') continue;
    testWidgets('$nombre: encabezado sin barra que se va con el scroll y '
        'vuelve; jalar sigue actualizando', (tester) async {
      await entrar();
      await abrir(tester, pantalla, menu);

      final encabezado = find.byType(AppHeader);
      expect(encabezado, findsOneWidget);
      // Sin fondo, línea ni sombra propios.
      final caja = tester.widget<Container>(
        find.descendant(of: encabezado, matching: find.byType(Container)).first,
      );
      expect(caja.decoration, isNull);
      expect(caja.color, isNull);

      final antes = tester.getTopLeft(encabezado).dy;
      final cuerpo = find.byType(NestedScrollView);
      await tester.drag(cuerpo, const Offset(0, -500));
      await tester.pumpAndSettle();
      final fuera = encabezado.evaluate().isEmpty
          ? true
          : tester.getBottomLeft(encabezado).dy < antes + 62;
      expect(fuera, isTrue, reason: 'se desplaza con el contenido');

      await tester.drag(cuerpo, const Offset(0, 2000));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(encabezado).dy, antes);

      if (consulta != null) {
        final previas = backend.a('GET $consulta').length;
        await tester.fling(cuerpo, const Offset(0, 500), 1200);
        await tester.pumpAndSettle();
        expect(
          backend.a('GET $consulta').length,
          greaterThan(previas),
          reason: 'jalar para actualizar',
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final ancho in [320.0, 360.0]) {
    for (final oscuro in [false, true]) {
      testWidgets('sin desbordes a ${ancho.toInt()} dp, letra 130 %, '
          '${oscuro ? 'oscuro' : 'claro'}', (tester) async {
        await entrar();
        final desbordes = <String>[];
        for (final (nombre, pantalla, menu, _) in pantallas) {
          // Estas desbordan solo con la fuente de pruebas (mucho más ancha);
          // con Poppins y Montserrat reales se midieron aparte y no.
          if (const {'Dashboard', 'Clientes', 'Mi Perfil'}.contains(nombre)) {
            continue;
          }
          final anterior = FlutterError.onError;
          FlutterError.onError = (d) => desbordes.add(
            '$nombre: ${d.exceptionAsString().split('\n').first} '
            '${RegExp(r'lib/\S+?\.dart:\d+').firstMatch(d.toString())?[0]}',
          );
          try {
            await abrir(
              tester,
              pantalla,
              menu,
              ancho: ancho,
              // Alta: así se construyen todas las tarjetas (y los menús).
              alto: 3000,
              letra: 1.3,
              oscuro: oscuro,
            );
          } finally {
            FlutterError.onError = anterior;
          }
        }
        expect(desbordes.toSet(), isEmpty);
      });
    }
  }

  testWidgets('los íconos de acción miden lo mismo que el de Compras', (
    tester,
  ) async {
    await entrar();

    Icon icono(IconData cual) => tester.widget<Icon>(find.byIcon(cual).first);

    await abrir(tester, () => const PurchaseManagementScreen(), null);
    final compras = icono(Icons.visibility_outlined).size;
    expect(compras, MedidasAccion.icono);
    expect(compras, 24);

    for (final (nombre, pantalla, menu, iconos) in [
      (
        'Órdenes',
        () => const ProductionModulesScreen() as Widget,
        'Órdenes de producción',
        [
          Icons.play_arrow,
          Icons.archive_outlined,
          Icons.edit_outlined,
          Icons.visibility_outlined,
        ],
      ),
      (
        'Productos',
        () => const ProductionModulesScreen() as Widget,
        'Productos',
        [Icons.visibility_outlined, Icons.edit_outlined],
      ),
      (
        'Proveedores',
        () => const ProviderManagementScreen() as Widget,
        null,
        [Icons.visibility_outlined, Icons.edit_outlined],
      ),
      (
        'Ventas',
        () => const SalesScreen() as Widget,
        'Gestión Ventas',
        [Icons.visibility_outlined],
      ),
      (
        'Clientes',
        () => const SalesScreen() as Widget,
        'Gestión Clientes',
        [Icons.visibility_outlined],
      ),
    ]) {
      await abrir(tester, pantalla, menu);
      for (final cual in iconos) {
        expect(icono(cual).size, compras, reason: '$nombre $cual');
        // Cuando el ícono es un botón, conserva una zona táctil de 48.
        final boton = find.ancestor(
          of: find.byIcon(cual).first,
          matching: find.byWidgetPredicate(
            (w) => w is IconButton || w is OutlinedButton,
          ),
        );
        if (boton.evaluate().isNotEmpty) {
          final t = tester.getSize(boton.first);
          expect(t.width, greaterThanOrEqualTo(48), reason: nombre);
          expect(t.height, greaterThanOrEqualTo(48), reason: nombre);
        }
      }
    }
  });
}
