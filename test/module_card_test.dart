import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sivpro_app/admin/screens/purchases_screen.dart';
import 'package:sivpro_app/admin/widgets/module_card.dart';
import 'package:sivpro_app/auth/auth_service.dart';
import 'package:sivpro_app/shared/gama_dispositivo.dart';
import 'package:sivpro_app/theme/app_theme.dart';

import 'support/backend_falso.dart';

const _produccion = [
  (
    'Órdenes de producción',
    'Consultar, actualizar y cambiar estado de órdenes.',
  ),
  ('Productos', 'Consultar y actualizar productos.'),
  ('Categorías de producto', 'Consultar y actualizar categorías.'),
  ('Productos no conformes', 'Consultar y completar registros.'),
  ('Empleados', 'Consultar y actualizar empleados.'),
];

/// Simula el hub: lista desplazable (relleno 24) y barra inferior debajo.
Future<void> _pintarHub(WidgetTester tester, double escala) async {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(320, 640),
          textScaler: TextScaler.linear(escala),
        ),
        child: Scaffold(
          body: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    for (final (titulo, descripcion) in _produccion) ...[
                      ModuleCard(
                        icon: Icons.inventory_2_outlined,
                        title: titulo,
                        description: descripcion,
                        onTap: () {},
                      ),
                      const SizedBox(height: 24),
                    ],
                  ],
                ),
              ),
              const SizedBox(key: Key('barra'), height: 80),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('con texto que cabe mide 288, igual que antes (Compras)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: const [
              ModuleCard(
                icon: Icons.shopping_bag_outlined,
                title: 'Compras',
                description: 'Consultar compras',
              ),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(ModuleCard)).height,
      ModuleCard.altoMinimo,
    );
  });

  group('variante con ondas (pantalla Compras)', () {
    const tarjetas = [
      (Icons.shopping_bag_outlined, 'Compras', 'Consultar compras'),
      (
        Icons.inventory_2_outlined,
        'Insumos',
        'Control de inventario, stock bajo y actualización de unidades.',
      ),
      (
        Icons.local_shipping_outlined,
        'Proveedores',
        'Directorio de contactos, estados e historial de distribuidores.',
      ),
    ];

    final ondas = find.byWidgetPredicate(
      (w) =>
          w is CustomPaint &&
          w.painter?.runtimeType.toString() == '_OndasPainter',
    );

    Future<void> montar(
      WidgetTester tester, {
      required List<Widget> hijos,
      double ancho = 412,
      double alto = 2400,
      double letra = 1,
      ThemeData? tema,
      bool sinAnimaciones = false,
    }) async {
      tester.view.physicalSize = Size(ancho, alto);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: tema ?? AppTheme.claro,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(letra),
              disableAnimations: sinAnimaciones,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: ListView(padding: const EdgeInsets.all(20), children: hijos),
          ),
        ),
      );
      if (!sinAnimaciones) {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pump(const Duration(milliseconds: 900));
      }
    }

    List<Widget> deCompras(void Function(String) alTocar) => [
      for (final (icono, titulo, descripcion) in tarjetas)
        ModuleCard(
          conOndas: true,
          icon: icono,
          title: titulo,
          description: descripcion,
          onTap: () => alTocar(titulo),
        ),
    ];

    testWidgets('decoración, barra y flecha; el mismo ícono y texto; tocar '
        'solo la flecha abre el módulo', (tester) async {
      final tocadas = <String>[];
      await montar(tester, hijos: deCompras(tocadas.add));
      expect(ondas, findsNWidgets(3));
      expect(find.byIcon(Icons.arrow_forward), findsNWidgets(3));
      for (final (icono, titulo, descripcion) in tarjetas) {
        final iconoModulo = find.byIcon(icono);
        expect(iconoModulo, findsOneWidget);
        expect(tester.widget<Icon>(iconoModulo).color, const Color(0xFFA7282D));
        expect(find.text(titulo), findsOneWidget);
        expect(find.text(descripcion), findsOneWidget);
      }
      final barra = find.byKey(const ValueKey('barra-titulo')).first;
      final fondo = find.ancestor(
        of: barra,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration! as BoxDecoration).color ==
                  const Color(0xFFFDF4EF),
        ),
      );
      final decoracion =
          tester.widget<Container>(fondo).decoration! as BoxDecoration;
      expect(
        (decoracion.border! as Border).top,
        const BorderSide(color: Color(0xFFF3D9D0)),
      );
      expect(
        tester.widget<Icon>(find.byIcon(Icons.arrow_forward).first).color,
        const Color(0xFFA7282D),
      );
      expect(tester.getSize(barra).width, 4);
      expect(
        (tester.widget<Container>(barra).decoration! as BoxDecoration).color,
        const Color(0xFFBD1920),
      );
      // La barra va a la izquierda del título; la flecha, abajo al centro.
      expect(
        tester.getTopRight(barra).dx,
        lessThan(tester.getTopLeft(find.text('Compras')).dx),
      );
      final flecha = tester.getCenter(find.byIcon(Icons.arrow_forward).first);
      final tarjeta = tester.getRect(find.byType(ModuleCard).first);
      expect(flecha.dx, closeTo(tarjeta.center.dx, 1));
      expect(flecha.dy, greaterThan(tarjeta.bottom - 60));

      await tester.tapAt(tarjeta.topLeft + const Offset(180, 25));
      await tester.tap(find.byIcon(Icons.inventory_2_outlined));
      await tester.tap(find.text('Insumos'));
      await tester.tap(find.text(tarjetas[1].$3));
      expect(tocadas, isEmpty);

      final boton = find.byTooltip('Abrir Proveedores');
      expect(tester.getSize(boton), const Size(54, 54));
      await tester.tap(boton);
      expect(tocadas, isEmpty);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 65));
      expect(tester.getRect(boton).width, lessThan(54));
      await tester.pump(const Duration(milliseconds: 116));
      await tester.pump();
      expect(tocadas, ['Proveedores']);
    });

    testWidgets('quitar animaciones deja quietas la tarjeta y la flecha', (
      tester,
    ) async {
      await montar(tester, hijos: deCompras((_) {}), sinAnimaciones: true);
      final flecha = find.byIcon(Icons.arrow_forward).first;
      final centro = tester.getCenter(flecha);
      for (final tiempo in [1800, 160, 320, 1800, 160]) {
        await tester.pump(Duration(milliseconds: tiempo));
        expect(tester.getCenter(flecha), centro);
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
    });

    testWidgets('solo se mueve la flecha mientras la app está activa', (
      tester,
    ) async {
      await montar(tester, hijos: deCompras((_) {}));
      final flecha = find.byIcon(Icons.arrow_forward).first;
      final boton = find.byTooltip('Abrir Compras');
      final centro = tester.getCenter(flecha);
      final caja = tester.getRect(boton);
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump(const Duration(milliseconds: 160));
      expect(tester.getCenter(flecha), centro + const Offset(5, 0));
      expect(tester.getRect(boton), caja);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(tester.getCenter(flecha), centro);
      await tester.pump(const Duration(milliseconds: 1000));
      expect(tester.getCenter(flecha), centro);
    });

    testWidgets('en gama baja el fondo queda estático', (tester) async {
      GamaDispositivo.simulada = true;
      addTearDown(() => GamaDispositivo.simulada = null);
      await montar(tester, hijos: deCompras((_) {}));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.binding.hasScheduledFrame, isFalse);
      final icono = find.byIcon(Icons.shopping_bag_outlined);
      expect(tester.widget<Icon>(icono).size, 38);
    });

    testWidgets('el fondo deja de repintar al salir del área visible', (
      tester,
    ) async {
      await montar(tester, hijos: deCompras((_) {}), alto: 340);
      final fondo = tester.widget<CustomPaint>(ondas.first).painter!;
      var repintados = 0;
      fondo.addListener(() => repintados++);
      await tester.pump(const Duration(milliseconds: 100));
      expect(repintados, greaterThan(0));

      final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
      final primera = tester.getRect(find.byType(ModuleCard).first);
      scroll.position.jumpTo(primera.bottom + 20);
      await tester.pump();
      final antes = repintados;
      await tester.pump(const Duration(milliseconds: 100));
      expect(repintados, antes);

      scroll.position.jumpTo(0);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(repintados, greaterThan(antes));
    });

    testWidgets('un solo botón con su nombre para el lector de pantalla', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await montar(tester, hijos: deCompras((_) {}));
      expect(find.bySemanticsLabel('Compras'), findsOneWidget);
      expect(find.bySemanticsLabel('Consultar compras'), findsOneWidget);
      final nodo = find.bySemanticsLabel('Abrir Compras');
      expect(nodo, findsOneWidget);
      expect(
        tester.getSemantics(nodo),
        matchesSemantics(
          label: 'Abrir Compras',
          isButton: true,
          hasTapAction: true,
        ),
      );
      semantica.dispose();
    });

    for (final (nombre, pantalla, titulos) in [
      (
        'Producción',
        const ProductionModulesScreen() as Widget,
        ['Órdenes de producción', 'Productos'],
      ),
      (
        'Ventas',
        const SalesScreen() as Widget,
        ['Gestión Clientes', 'Gestión Ventas'],
      ),
    ]) {
      for (final ancho in [320.0, 360.0]) {
        for (final (modo, tema) in [
          ('claro', AppTheme.claro),
          ('oscuro', AppTheme.oscuro),
        ]) {
          testWidgets('$nombre a ${ancho.toInt()} dp, letra 130 %, $modo: sus '
              'dos tarjetas con ondas, sin desborde', (tester) async {
            SharedPreferences.setMockInitialValues({});
            BackendFalso().loginComo(
              'Administrador',
              permisos: [
                for (final (m, n) in [
                  ('Producción', 'Orden de Producción'),
                  ('Producción', 'Productos'),
                  ('Ventas', 'Ventas'),
                  ('Ventas', 'Clientes'),
                ])
                  {
                    'modulo': m,
                    'nombre': n,
                    'privilegios': ['Ver'],
                  },
              ],
            );
            await AuthService.instance.login('ana@correo.com', 'Clave1234');
            addTearDown(AuthService.instance.logout);
            tester.view.physicalSize = Size(ancho, 2400);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            await tester.pumpWidget(
              MaterialApp(
                theme: tema,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: const TextScaler.linear(1.3)),
                  child: child!,
                ),
                home: pantalla,
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 700));

            expect(tester.takeException(), isNull);
            expect(ondas, findsNWidgets(2));
            expect(find.byIcon(Icons.arrow_forward), findsNWidgets(2));
            for (final titulo in titulos) {
              expect(find.text(titulo), findsOneWidget);
              // Ninguna palabra queda partida entre dos líneas.
              final parrafo = tester.renderObject<RenderParagraph>(
                find.descendant(
                  of: find.text(titulo),
                  matching: find.byType(RichText),
                ),
              );
              var inicio = 0;
              for (final palabra in titulo.split(' ')) {
                final lineas = parrafo
                    .getBoxesForSelection(
                      TextSelection(
                        baseOffset: inicio,
                        extentOffset: inicio + palabra.length,
                      ),
                    )
                    .map((c) => c.top.round())
                    .toSet();
                expect(lineas, hasLength(1), reason: '$titulo: $palabra');
                inicio += palabra.length + 1;
              }
              // Varias palabras bajan de línea; no se encogen.
              expect(
                find.ancestor(
                  of: find.text(titulo),
                  matching: find.byType(FittedBox),
                ),
                titulo.contains(' ') ? findsNothing : findsOneWidget,
                reason: titulo,
              );
            }
          });
        }
      }
    }

    for (final (ancho, alto, letra, tema) in [
      (360.0, 800.0, 1.0, AppTheme.claro),
      (390.0, 844.0, 1.0, AppTheme.claro),
      (412.0, 900.0, 1.0, AppTheme.claro),
      (360.0, 800.0, 1.3, AppTheme.claro),
      (390.0, 844.0, 1.3, AppTheme.claro),
      (412.0, 900.0, 1.3, AppTheme.claro),
      (320.0, 800.0, 1.0, AppTheme.oscuro),
      (320.0, 800.0, 1.3, AppTheme.claro),
      (320.0, 800.0, 1.3, AppTheme.oscuro),
      (360.0, 800.0, 1.3, AppTheme.oscuro),
    ]) {
      testWidgets('Compras, Producción y Ventas: tarjetas del mismo tamaño a '
          '${ancho.toInt()}×${alto.toInt()}, letra ${(letra * 100).toInt()} %, '
          '${tema.brightness.name}', (tester) async {
        SharedPreferences.setMockInitialValues({});
        BackendFalso().loginComo(
          'Administrador',
          permisos: [
            for (final (m, n) in [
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
                'privilegios': ['Ver'],
              },
          ],
        );
        await AuthService.instance.login('ana@correo.com', 'Clave1234');
        addTearDown(AuthService.instance.logout);
        // Muy alta para construir todas las tarjetas; el ancho es el real.
        tester.view.physicalSize = Size(ancho, 4000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final tamanos = <String, Size>{};
        final margenes = <double>{};
        final huecos = <double>{};
        for (final (nombre, pantalla, cuantas) in [
          ('Compras', const PurchasesScreen() as Widget, 3),
          ('Producción', const ProductionModulesScreen() as Widget, 2),
          ('Ventas', const SalesScreen() as Widget, 2),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              key: UniqueKey(),
              theme: tema,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(letra)),
                child: child!,
              ),
              home: pantalla,
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 700));
          expect(tester.takeException(), isNull, reason: nombre);

          final cartas = find.byType(ModuleCard);
          expect(cartas, findsNWidgets(cuantas), reason: nombre);
          final cajas = [
            for (var i = 0; i < cuantas; i++) tester.getRect(cartas.at(i)),
          ];
          final altoEsperado = ModuleCard.altoComun(
            tester.element(cartas.first),
          );
          for (final (i, caja) in cajas.indexed) {
            expect(caja.height, altoEsperado, reason: '$nombre $i');
            final tarjeta = cartas.at(i);
            final modulo = tester.widget<ModuleCard>(tarjeta);
            final lienzo = tester.getRect(
              find.descendant(of: tarjeta, matching: ondas),
            );
            final izquierdaPuntos =
                lienzo.left + lienzo.width * (0.765 - 0.0085);
            final piePuntos =
                lienzo.top + lienzo.width * (0.265 + 2 * 0.047 + 0.0085);
            for (final texto in [modulo.title, modulo.description]) {
              final cajaTexto = tester.getRect(
                find.descendant(of: tarjeta, matching: find.text(texto)),
              );
              if (cajaTexto.top < piePuntos) {
                expect(
                  cajaTexto.right,
                  lessThanOrEqualTo(izquierdaPuntos - 12 + 0.01),
                  reason: texto,
                );
              }
            }
            tamanos['$nombre $i'] = caja.size;
            margenes.add(caja.left);
            if (i > 0) huecos.add(caja.top - cajas[i - 1].bottom);
          }
          // Con pocas tarjetas quedan arriba, sin estirarse.
          expect(cajas.last.bottom, lessThan(4000 - 300), reason: nombre);
        }
        expect(tamanos.values.toSet(), hasLength(1), reason: '$tamanos');
        final tamano = tamanos.values.first;
        expect(tamano.width, ancho - 40);
        expect(ModuleCard.altoMinimoConOndas, 282);
        expect(tamano.height, greaterThanOrEqualTo(282));
        if (letra == 1.3) {
          expect(tamano.height, greaterThan(282));
        }
        expect(margenes, {ModuleCard.margenLateral});
        expect(huecos, {ModuleCard.separacion});
      });
    }

    testWidgets('sin la variante, la tarjeta sigue como antes', (tester) async {
      await montar(
        tester,
        hijos: const [
          ModuleCard(
            icon: Icons.factory_outlined,
            title: 'Producción',
            description: 'Órdenes de producción y productos.',
          ),
        ],
      );
      expect(ondas, findsNothing);
      expect(find.byIcon(Icons.arrow_forward), findsNothing);
    });

    for (final ancho in [320.0, 360.0]) {
      for (final (nombre, tema) in [
        ('claro', AppTheme.claro),
        ('oscuro', AppTheme.oscuro),
      ]) {
        testWidgets('sin desborde a ${ancho.toInt()} dp, letra 130 %, '
            '$nombre', (tester) async {
          await montar(
            tester,
            hijos: deCompras((_) {}),
            ancho: ancho,
            letra: 1.3,
            tema: tema,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  for (final escala in [1.0, 1.3]) {
    testWidgets('hub de Producción a 320 dp con letra x$escala', (
      tester,
    ) async {
      await _pintarHub(tester, escala);
      expect(tester.takeException(), isNull);

      // La lista se desplaza y la última tarjeta queda visible por encima
      // de la barra inferior.
      final ultima = find.text('Empleados');
      await tester.scrollUntilVisible(
        ultima,
        200,
        scrollable: find.byType(Scrollable),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final barraArriba = tester.getTopLeft(find.byKey(const Key('barra'))).dy;
      expect(tester.getBottomLeft(ultima).dy, lessThanOrEqualTo(barraArriba));
    });
  }
}
