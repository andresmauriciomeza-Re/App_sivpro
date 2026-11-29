import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sivpro_app/admin/screens/purchases_screen.dart';
import 'package:sivpro_app/auth/auth_service.dart';
import 'package:sivpro_app/theme/app_theme.dart';
import 'package:sivpro_app/theme/paleta_app.dart';

import 'package:sivpro_app/shared/tiempo_real.dart';

import 'support/backend_falso.dart';

Map<String, dynamic> _insumo(
  int id,
  String nombre, {
  String tipo = 'Insumo',
  Object actual = '12.9',
  Object minimo = '4',
  Object? maximo,
  bool estado = true,
}) => {
  'id_insumo': id,
  'nombre': nombre,
  'tipo': tipo,
  'categoria_nombre': 'Lácteos',
  'unidad_medida': 'lt',
  'stock_actual': actual,
  'stock_minimo': minimo,
  'stock_maximo': maximo,
  'estado': estado,
};

final _insumos = [
  _insumo(1, 'Leche'),
  _insumo(2, 'Queso', actual: '0', minimo: '5', estado: false),
  _insumo(3, 'Salsa base', tipo: 'Producto insumo', minimo: '5', maximo: 20),
];

final _leyenda = find.byWidgetPredicate(
  (w) => w.runtimeType.toString() == '_StockBarLegend',
);

Finder _enLeyenda(String texto) =>
    find.descendant(of: _leyenda, matching: find.text(texto));

const _textosLeyenda = [
  'Stock mínimo',
  'Sobre el mínimo',
  'Bajo el mínimo',
  'Agotado',
];

Future<void> _montar(
  WidgetTester tester, {
  ThemeData? tema,
  double ancho = 412,
  double letra = 1,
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
      home: insumosScreen(),
    ),
  );
  await tester.pumpAndSettle();
}

/// Raya del mínimo dentro de la tarjeta de [nombre]: (left, ancho de barra).
(double, double) _raya(WidgetTester tester, String nombre) {
  final tarjeta = find.ancestor(
    of: find.text(nombre),
    matching: find.byType(InkWell),
  );
  final raya = find.descendant(
    of: tarjeta.first,
    matching: find.byWidgetPredicate(
      (w) =>
          w is Positioned && w.child.runtimeType.toString() == '_MinimumMark',
    ),
  );
  final barra = find.ancestor(of: raya, matching: find.byType(Stack)).first;
  return (tester.widget<Positioned>(raya).left!, tester.getSize(barra).width);
}

void main() {
  late BackendFalso backend;

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() async {
    backend = BackendFalso();
    backend.loginComo('Administrador');
    backend.rutas['GET /insumos'] = (_) => respuesta(_insumos);
    await AuthService.instance.login('admin@correo.com', 'Clave1234');
  });
  tearDown(() => AuthService.instance.logout());

  testWidgets('lista y detalle reciben cambios de insumos', (tester) async {
    final eventos = EventosFalsos()..instalar();
    addTearDown(eventos.cerrar);
    await _montar(tester);
    TiempoReal.instance.iniciarSesion();
    await tester.pump();

    final nuevo = _insumo(1, 'Leche', actual: '3');
    backend.rutas['GET /insumos'] = (_) => respuesta([nuevo]);
    backend.rutas['GET /insumos/1'] = (_) => respuesta(nuevo);
    eventos.cambio('insumos', '1');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 701));
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel('Stock 3 de mínimo 4: bajo el mínimo'),
      findsOneWidget,
    );

    await tester.tap(find.text('Leche'));
    await tester.pumpAndSettle();
    backend.rutas['GET /insumos/1'] = (_) =>
        respuesta(_insumo(1, 'Leche', actual: '0'));
    eventos.cambio('insumos', '1');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 701));
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel('Stock 0 de mínimo 4: agotado'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('la leyenda aparece una sola vez con cada filtro', (
    tester,
  ) async {
    await _montar(tester);
    for (final tipo in ['Insumo', 'Producto insumo', 'Todos los tipos']) {
      for (final estado in ['Activos', 'Inactivos', 'Todos']) {
        await tester.tap(find.text(tipo));
        await tester.tap(find.text(estado));
        await tester.pumpAndSettle();
        expect(_leyenda, findsOneWidget, reason: '$tipo/$estado');
        for (final texto in _textosLeyenda) {
          expect(_enLeyenda(texto), findsOneWidget, reason: '$tipo/$estado');
        }
      }
    }
    // Debajo de los filtros y encima de la primera tarjeta.
    expect(
      tester.getTopLeft(_leyenda).dy,
      greaterThan(tester.getTopLeft(find.text('Inactivos')).dy),
    );
    expect(
      tester.getTopLeft(_leyenda).dy,
      lessThan(tester.getTopLeft(find.text('Leche')).dy),
    );
  });

  testWidgets('sin máximo la raya queda en la mitad; con máximo, en su sitio', (
    tester,
  ) async {
    await _montar(tester);
    // Sin máximo: escala = doble del mínimo (el centro de la raya, al 50 %).
    for (final nombre in ['Leche', 'Queso']) {
      final (left, ancho) = _raya(tester, nombre);
      expect(left + 1.5, closeTo(ancho / 2, 0.01), reason: nombre);
    }
    // Con máximo 20: escala = máximo.
    final (left, ancho) = _raya(tester, 'Salsa base');
    expect(left + 1.5, closeTo(ancho * 5 / 20, 0.01));
    // La fila de stock no cambia (el máximo sin definir sigue como 0).
    expect(find.textContaining('Mín.: 4   Máx.: 0'), findsOneWidget);
  });

  testWidgets('el relleno se lee según el estado y no pasa del 100 %', (
    tester,
  ) async {
    backend.rutas['GET /insumos'] = (_) => respuesta([
      _insumo(1, 'Agotado1', actual: '0', maximo: 0),
      _insumo(2, 'Casi', actual: '3.99', maximo: 0),
      _insumo(3, 'Igual', actual: '4', maximo: 0),
      _insumo(4, 'Apenas', actual: '4.01', maximo: 0),
      _insumo(5, 'Lleno', actual: '50', maximo: 0),
      _insumo(6, 'Mitad', actual: '2', maximo: 0),
      _insumo(7, 'Pasado', actual: '30', maximo: 20),
      _insumo(8, 'SinMinimo', actual: '3', minimo: '0', maximo: 0),
      _insumo(9, 'MaxMenor', actual: '6', maximo: 3),
    ]);
    await _montar(tester);

    Finder en(String nombre, Finder algo) => find.descendant(
      of: find
          .ancestor(of: find.text(nombre), matching: find.byType(InkWell))
          .first,
      matching: algo,
    );
    final raya = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_MinimumMark',
    );
    // (ancho del relleno / ancho de la barra, color del relleno)
    (double, Color?) relleno(String nombre) {
      final caja = en(nombre, find.byKey(const ValueKey('relleno-stock')));
      final barra = find.ancestor(of: caja, matching: find.byType(Stack)).first;
      final decoracion =
          tester.widget<Container>(caja).decoration! as BoxDecoration;
      return (
        tester.getSize(caja).width / tester.getSize(barra).width,
        decoracion.color,
      );
    }

    const verde = Color(0xFF3D824B);
    final rojo = PurchasesScreen.red;
    expect(relleno('Agotado1').$1, 0);
    expect(en('Agotado1', raya), findsOneWidget);

    // Bajo el mínimo (o igual): rojo y sin alcanzar la mitad.
    for (final nombre in ['Casi', 'Igual', 'Mitad']) {
      final (parte, color) = relleno(nombre);
      expect(color, rojo, reason: nombre);
      expect(parte, lessThan(0.5), reason: nombre);
      expect(parte, greaterThan(0), reason: nombre);
      expect(en(nombre, find.text('Bajo mínimo')), findsOneWidget);
    }
    expect(relleno('Mitad').$1, closeTo(0.25, 0.01));

    // Sobre el mínimo: verde y pasa la raya.
    final (apenas, colorApenas) = relleno('Apenas');
    expect(colorApenas, verde);
    expect(apenas, greaterThan(0.5));
    expect(en('Apenas', find.text('OK')), findsOneWidget);

    // Nunca más del 100 %.
    expect(relleno('Lleno'), (1.0, verde));
    expect(relleno('Pasado').$1, 1.0);
    expect(en('Pasado', find.text('Sobre máximo')), findsOneWidget);

    // Un máximo que no supera el mínimo se ignora: doble del mínimo.
    expect(relleno('MaxMenor').$1, closeTo(6 / 8, 0.01));

    // Sin mínimo no hay raya.
    expect(en('SinMinimo', raya), findsNothing);
    expect(relleno('SinMinimo').$1, 1.0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la raya sobresale de la barra', (tester) async {
    await _montar(tester);
    final caja = find
        .byWidgetPredicate((w) => w.runtimeType.toString() == '_MinimumMark')
        .last;
    final barra = find.ancestor(of: caja, matching: find.byType(Stack)).first;
    final r = tester.getRect(caja);
    final b = tester.getRect(barra);
    expect(r.height, 18);
    expect(r.top, lessThan(b.top));
    expect(r.bottom, greaterThan(b.bottom));
    // La tarjeta no crece: la barra sigue midiendo 12.
    expect(b.height, 12);
  });

  testWidgets('la barra se describe para lectores de pantalla', (tester) async {
    await _montar(tester);
    expect(
      find.bySemanticsLabel('Stock 12,9 de mínimo 4: sobre el mínimo'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Stock 0 de mínimo 5: agotado'),
      findsOneWidget,
    );
  });

  testWidgets('el detalle usa la misma barra con su leyenda', (tester) async {
    backend.rutas['GET /insumos/1'] = (_) => respuesta(_insumos.first);
    await _montar(tester);
    await tester.tap(find.text('Leche'));
    await tester.pumpAndSettle();
    expect(find.text('Detalle'), findsOneWidget);
    expect(_leyenda, findsOneWidget);
    for (final texto in _textosLeyenda) {
      expect(_enLeyenda(texto), findsOneWidget);
    }
    expect(
      find.bySemanticsLabel('Stock 12,9 de mínimo 4: sobre el mínimo'),
      findsOneWidget,
    );
  });

  for (final oscuro in [false, true]) {
    testWidgets('sin desborde a 320 dp con letra al 130 % en '
        '${oscuro ? 'oscuro' : 'claro'}', (tester) async {
      await _montar(
        tester,
        tema: oscuro ? AppTheme.oscuro : AppTheme.claro,
        ancho: 320,
        letra: 1.3,
      );
      expect(tester.takeException(), isNull);
      final raya = tester.widget<Container>(
        find
            .descendant(
              of: find.byWidgetPredicate(
                (w) => w.runtimeType.toString() == '_MinimumMark',
              ),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(
        raya.color,
        oscuro ? PaletaApp.textoOscuro : const Color(0xFF261B1A),
      );
    });
  }
}
