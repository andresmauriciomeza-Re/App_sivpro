import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sivpro_app/admin/widgets/module_card.dart';
import 'package:sivpro_app/theme/app_colors.dart';
import 'package:sivpro_app/theme/app_theme.dart';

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
      double letra = 1,
      ThemeData? tema,
    }) async {
      tester.view.physicalSize = Size(ancho, 2400);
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
          home: Scaffold(
            body: ListView(padding: const EdgeInsets.all(20), children: hijos),
          ),
        ),
      );
      await tester.pumpAndSettle();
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
        'la tarjeta o la flecha hace lo mismo', (tester) async {
      final tocadas = <String>[];
      await montar(tester, hijos: deCompras(tocadas.add));
      expect(ondas, findsNWidgets(3));
      expect(find.byIcon(Icons.arrow_forward), findsNWidgets(3));
      for (final (icono, titulo, descripcion) in tarjetas) {
        expect(find.byIcon(icono), findsOneWidget);
        expect(find.text(titulo), findsOneWidget);
        expect(find.text(descripcion), findsOneWidget);
      }
      final barra = find.byKey(const ValueKey('barra-titulo')).first;
      expect(tester.getSize(barra).width, 4);
      expect(
        (tester.widget<Container>(barra).decoration! as BoxDecoration).color,
        AppColors.red,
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

      await tester.tap(find.text('Insumos'));
      await tester.tap(find.byIcon(Icons.arrow_forward).last);
      expect(tocadas, ['Insumos', 'Proveedores']);
    });

    testWidgets('un solo botón con su nombre para el lector de pantalla', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await montar(tester, hijos: deCompras((_) {}));
      final nodo = find.bySemanticsLabel('Compras. Consultar compras');
      expect(nodo, findsOneWidget);
      expect(
        tester.getSemantics(nodo),
        matchesSemantics(
          label: 'Compras. Consultar compras',
          isButton: true,
          hasTapAction: true,
        ),
      );
      semantica.dispose();
    });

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
