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
  String unidad = 'lt',
}) => {
  'id_insumo': id,
  'nombre': nombre,
  'tipo': tipo,
  'categoria_nombre': 'Lácteos',
  'unidad_medida': unidad,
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
  'En o bajo el mínimo',
  'Agotado',
];

Future<void> _montar(
  WidgetTester tester, {
  ThemeData? tema,
  double ancho = 412,
  double letra = 1,
}) async {
  tester.view.physicalSize = Size(ancho, 3200);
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

Finder _enTarjeta(String nombre, Finder algo) => find.descendant(
  of: find
      .ancestor(of: find.text(nombre), matching: find.byType(InkWell))
      .first,
  matching: algo,
);

(double, Color?) _relleno(WidgetTester tester, String nombre) {
  final caja = _enTarjeta(nombre, find.byKey(const ValueKey('relleno-stock')));
  final barra = find.ancestor(of: caja, matching: find.byType(Stack)).first;
  final decoracion =
      tester.widget<Container>(caja).decoration! as BoxDecoration;
  return (
    tester.getSize(caja).width / tester.getSize(barra).width,
    decoracion.color,
  );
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

  testWidgets('aplica la misma escala al relleno y al mínimo', (tester) async {
    final casos = [
      ('Aceite', 13.9, 4.0, 'lt', null, 20.0, 'Sobre el mínimo'),
      ('Aceite de oliva', 11.0, 2.0, 'lt', 0, 20.0, 'Sobre el mínimo'),
      ('Agua', 57.4, 40.0, 'L', null, 80.0, 'Sobre el mínimo'),
      ('Harina', 24.0, 20.0, 'kg', null, 30.0, 'Sobre el mínimo'),
      ('Aguacate', 1.0, 8.0, 'kg', null, 10.0, 'Bajo mínimo'),
      ('Cebolla', 0.0, 3.0, 'kg', null, 4.0, 'Agotado'),
      ('Harina al mínimo', 20.0, 20.0, 'kg', null, 25.0, 'En el mínimo'),
      ('Sin mínimo', 3.0, 0.0, 'paquete', null, 4.0, 'Sobre el mínimo'),
      ('Sin stock ni mínimo', 0.0, 0.0, 'un', null, 1.0, 'Agotado'),
    ];
    backend.rutas['GET /insumos'] = (_) => respuesta([
      for (final (i, (nombre, actual, minimo, unidad, maximo, _, _))
          in casos.indexed)
        _insumo(
          i + 1,
          nombre,
          actual: actual,
          minimo: minimo,
          maximo: maximo,
          unidad: unidad,
        ),
    ]);
    await _montar(tester);
    for (final (nombre, actual, minimo, _, _, limite, estado) in casos) {
      final (left, width) = _raya(tester, nombre);
      expect(left + 1.5, closeTo(width * minimo / limite, .01), reason: nombre);
      final (parte, color) = _relleno(tester, nombre);
      expect(parte, closeTo(actual / limite, .001), reason: nombre);
      expect(
        color,
        estado == 'Sobre el mínimo'
            ? const Color(0xFF2D713C)
            : PurchasesScreen.red,
        reason: nombre,
      );
      expect(_enTarjeta(nombre, find.text(estado)), findsOneWidget);
      expect(_enTarjeta(nombre, find.text('Escala visual')), findsOneWidget);
    }
    expect(find.text('9,9 L por encima del mínimo.'), findsOneWidget);
    expect(find.text('Faltan 7 kg para alcanzar el mínimo.'), findsOneWidget);
    expect(find.text('Insumo en el nivel mínimo.'), findsOneWidget);
    expect(find.text('Sin existencias disponibles.'), findsNWidgets(2));
    expect(find.textContaining(RegExp(r'Máx\.|Stock máximo')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('conserva la escala y relee al reconectar sin perder búsqueda', (
    tester,
  ) async {
    final eventos = EventosFalsos()..instalar();
    addTearDown(eventos.cerrar);
    await _montar(tester);
    expect(find.textContaining('respecto al valor previo'), findsNothing);
    TiempoReal.instance.iniciarSesion();
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'Leche');
    await tester.pumpAndSettle();
    expect(find.text('Salsa base'), findsNothing);

    Future<void> publicar(String actual, {bool reconexion = false}) async {
      backend.rutas['GET /insumos'] = (_) => respuesta([
        _insumo(1, 'Leche', actual: actual),
        _insumos[1],
        _insumos[2],
      ]);
      if (reconexion) {
        final tiempo = TiempoReal.instance;
        tiempo.didChangeAppLifecycleState(AppLifecycleState.paused);
        await tester.pump();
        expect(eventos.tieneConexion, isFalse);
        tiempo.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await tester.pump();
        eventos.enviar('event: conectado\n\n');
      } else {
        eventos.cambio('insumos', '1');
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 701));
      await tester.pumpAndSettle();
    }

    await publicar('3.9');
    expect(_relleno(tester, 'Leche').$1, closeTo(3.9 / 20, .001));
    expect(find.text('−9 L respecto al valor previo'), findsOneWidget);
    await publicar('40', reconexion: true);
    expect(_relleno(tester, 'Leche').$1, closeTo(40 / 50, .001));
    expect(find.text('+36,1 L respecto al valor previo'), findsOneWidget);
    expect(find.text('Salsa base'), findsNothing);
    await publicar('4');
    expect(_relleno(tester, 'Leche').$1, closeTo(4 / 50, .001));
    expect(find.text('En el mínimo'), findsOneWidget);
    expect(find.text('−36 L respecto al valor previo'), findsOneWidget);
    await publicar('4');
    expect(find.textContaining('respecto al valor previo'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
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
      expect(raya.color, oscuro ? PaletaApp.textoOscuro : Colors.black);
    });
  }
}
