import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sivpro_app/admin/notificaciones/notificacion.dart';
import 'package:sivpro_app/admin/notificaciones/notificaciones_repository.dart';
import 'package:sivpro_app/admin/screens/notificaciones_screen.dart';
import 'package:sivpro_app/admin/screens/purchases_screen.dart';
import 'package:sivpro_app/admin/services/insumos_repository.dart';
import 'package:sivpro_app/admin/services/ventas_repository.dart';
import 'package:sivpro_app/admin/widgets/campana_notificaciones.dart';
import 'package:sivpro_app/auth/auth_service.dart';
import 'package:sivpro_app/client/screens/home_screen.dart';
import 'package:sivpro_app/shared/app_header.dart';
import 'package:sivpro_app/shared/medidas_encabezado.dart';
import 'package:sivpro_app/shared/pending_sales_service.dart';
import 'package:sivpro_app/theme/app_theme.dart';

import 'package:sivpro_app/shared/tiempo_real.dart';

import 'support/backend_falso.dart';
import 'support/catalogo_falso.dart';

Map<String, dynamic> _ver(String modulo, String nombre) => {
  'modulo': modulo,
  'nombre': nombre,
  'privilegios': ['Ver'],
};

final _ventasEInsumos = [_ver('Ventas', 'Ventas'), _ver('Compras', 'Insumos')];

Venta _venta(int id, {String estado = 'Por verificar'}) => Venta.fromJson({
  'id_venta': id,
  'cliente_nombre': 'Cliente $id',
  'monto': '56000.00',
  'estado': estado,
  'fecha': '2026-11-24T10:00:00.000000',
});

Insumo _insumo(int id, {Object actual = '10', bool activo = true}) =>
    Insumo.fromJson({
      'id_insumo': id,
      'nombre': 'Queso $id',
      'tipo': 'Insumo',
      'unidad_medida': 'kg',
      'stock_actual': actual,
      'stock_minimo': '5',
      'stock_maximo': null,
      'estado': activo,
    });

final _local = NotificacionesLocal.instance;

/// Puntos de "sin leer" de la lista.
final _sinLeer = find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.label == 'Sin leer',
);
final _ahora = DateTime(2026, 11, 24, 15);

Future<List<Notificacion>> _lista() => _local.listar();

void main() {
  late BackendFalso backend;

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    NotificacionesLocal.reloj = () => _ahora;
    _local.start();
  });
  setUp(() {
    backend = BackendFalso();
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() async {
    await AuthService.instance.logout();
  });

  Future<void> entrar(
    String rol,
    List<Map<String, dynamic>> permisos, {
    int id = 7,
  }) async {
    backend.rutas['POST /auth/login'] = (_) => respuesta({
      'token': 'token-de-prueba',
      'usuario': {...usuarioJson(rol: rol, permisos: permisos), 'id': id},
    });
    backend.rutas['GET /auth/me'] = (_) =>
        respuesta({...usuarioJson(rol: rol, permisos: permisos), 'id': id});
    await AuthService.instance.login('ana@correo.com', 'Clave1234');
    await _local.listar();
  }

  group('alimentación', () {
    test('primera vez: solo dos resúmenes y sin duplicar después', () async {
      await entrar('Empleado', _ventasEInsumos);
      final ventas = [_venta(1), _venta(2), _venta(3, estado: 'Completado')];
      final insumos = [
        _insumo(1),
        _insumo(2, actual: '3'),
        _insumo(3, actual: '0'),
        _insumo(4, actual: '0', activo: false),
      ];
      await _local.desdeVentas(ventas);
      await _local.desdeInsumos(insumos);
      var lista = await _lista();
      expect(lista.map((n) => n.titulo), {
        'Tienes 2 ventas por verificar',
        '2 insumos en nivel mínimo',
      });
      expect(lista.every((n) => !n.leida), isTrue);
      expect(_local.conteoNoLeidas.value, 2);

      await _local.desdeVentas(ventas);
      await _local.desdeInsumos(insumos);
      lista = await _lista();
      expect(lista, hasLength(2));
    });

    test('sin elementos no crea resúmenes', () async {
      await entrar('Empleado', _ventasEInsumos);
      await _local.desdeVentas([_venta(1, estado: 'Completado')]);
      await _local.desdeInsumos([_insumo(1)]);
      expect(await _lista(), isEmpty);
    });

    test('una venta nueva por verificar avisa una sola vez', () async {
      await entrar('Empleado', _ventasEInsumos);
      await _local.desdeVentas([_venta(1)]);
      await _local.desdeVentas([_venta(1), _venta(2)]);
      await _local.desdeVentas([_venta(1), _venta(2)]);
      final ventas = (await _lista())
          .where((n) => n.tipo == TipoNotificacion.ventaPorVerificar)
          .toList();
      expect(ventas, hasLength(1));
      expect(ventas.single.id, 'venta:2');
      expect(ventas.single.referencia, '2');
      expect(ventas.single.destino, DestinoNotificacion.ventas);
      expect(ventas.single.mensaje, 'VEN-002 · Cliente 2');
      expect(ventas.single.fecha, _ahora);
    });

    test('sin permiso de Ventas no recibe avisos de ventas', () async {
      await entrar('Empleado', [_ver('Compras', 'Insumos')]);
      await _local.desdeVentas([_venta(1)]);
      await _local.desdeVentas([_venta(1), _venta(2)]);
      expect(await _lista(), isEmpty);
    });

    test('insumo: OK → bajo mínimo → agotado, un aviso por cambio', () async {
      await entrar('Empleado', _ventasEInsumos);
      await _local.desdeInsumos([_insumo(1)]);
      await _local.desdeInsumos([_insumo(1, actual: '3')]);
      await _local.desdeInsumos([_insumo(1, actual: '2')]);
      await _local.desdeInsumos([_insumo(1, actual: '0')]);
      await _local.desdeInsumos([_insumo(1, actual: '0')]);
      final lista = await _lista();
      expect(lista.map((n) => n.id), {'insumo:1:agotado', 'insumo:1:bajo'});
      expect(
        lista.firstWhere((n) => n.id == 'insumo:1:bajo').mensaje,
        'Queso 1: 3 kg (mínimo 5 kg).',
      );
      expect(
        lista.firstWhere((n) => n.id == 'insumo:1:agotado').titulo,
        'Insumo agotado',
      );
    });

    test('sin permiso de Insumos no recibe avisos de insumos', () async {
      await entrar('Empleado', [_ver('Ventas', 'Ventas')]);
      await _local.desdeInsumos([_insumo(1, actual: '0')]);
      await _local.desdeInsumos([_insumo(1), _insumo(2, actual: '0')]);
      expect(await _lista(), isEmpty);
    });

    test('PendingSalesService sigue contando y alimenta las '
        'notificaciones', () async {
      await entrar('Administrador', _ventasEInsumos);
      PendingSalesService.instance.actualizarDesde([_venta(1), _venta(2)]);
      expect(PendingSalesService.instance.count.value, 2);
      await pumpEventQueue();
      expect(_local.conteoNoLeidas.value, 1);
      PendingSalesService.instance.count.value = 0;
    });

    test('el Cliente no genera notificaciones del panel', () async {
      await entrar('Cliente', const []);
      await _local.desdeVentas([_venta(1)]);
      expect(await _lista(), isEmpty);
    });
  });

  group('almacenamiento', () {
    test('por usuario, sin mezclar cuentas', () async {
      await entrar('Empleado', _ventasEInsumos);
      await _local.desdeVentas([_venta(1)]);
      expect(await _lista(), hasLength(1));

      await AuthService.instance.logout();
      await entrar('Empleado', _ventasEInsumos, id: 8);
      expect(await _lista(), isEmpty);
      expect(_local.conteoNoLeidas.value, 0);

      await AuthService.instance.logout();
      await entrar('Empleado', _ventasEInsumos);
      expect(await _lista(), hasLength(1));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('notificaciones_panel_7'), isNotNull);
      expect(
        prefs.getString('notificaciones_panel_7'),
        contains('resumen:ventas'),
      );
      expect(prefs.getString('notificaciones_panel_8'), isNull);
    });

    test('máximo 50, primero salen las leídas más viejas, sin duplicar '
        'ids', () async {
      await entrar('Empleado', _ventasEInsumos);
      await _local.desdeVentas(const []); // línea base vacía
      var reloj = DateTime(2026, 11, 1);
      for (var i = 1; i <= 50; i++) {
        NotificacionesLocal.reloj = () => reloj;
        reloj = reloj.add(const Duration(minutes: 1));
        await _local.desdeVentas([_venta(i)]);
      }
      // La más vieja queda sin leer; la segunda más vieja, leída.
      await _local.marcarLeida('venta:2');
      NotificacionesLocal.reloj = () => reloj;
      await _local.desdeVentas([_venta(51)]);
      NotificacionesLocal.reloj = () => _ahora;
      final lista = await _lista();
      expect(lista, hasLength(50));
      expect(lista.map((n) => n.id).toSet(), hasLength(50));
      expect(lista.any((n) => n.id == 'venta:2'), isFalse);
      expect(lista.any((n) => n.id == 'venta:1'), isTrue);
      expect(lista.first.id, 'venta:51');

      final guardado = jsonDecode(
        (await SharedPreferences.getInstance()).getString(
          'notificaciones_panel_7',
        )!,
      );
      expect(guardado, hasLength(50));
    });

    test('marcar leída baja el contador; marcar todas lo deja en 0; cerrar '
        'sesión vacía la memoria', () async {
      await entrar('Empleado', _ventasEInsumos);
      await _local.desdeVentas(const []);
      await _local.desdeVentas([_venta(1), _venta(2), _venta(3)]);
      expect(_local.conteoNoLeidas.value, 3);
      await _local.marcarLeida('venta:2');
      expect(_local.conteoNoLeidas.value, 2);
      await _local.marcarTodasLeidas();
      expect(_local.conteoNoLeidas.value, 0);
      await _local.desdeVentas([_venta(4)]);
      expect(_local.conteoNoLeidas.value, 1);

      await AuthService.instance.logout();
      expect(_local.conteoNoLeidas.value, 0);
      expect(await _lista(), isEmpty);
    });
  });

  group('eliminadas', () {
    final insumos = [
      _insumo(1),
      _insumo(2, actual: '3'),
      _insumo(3, actual: '0'),
    ];

    test('no reaparecen mientras el dato no cambie, ni al volver a iniciar '
        'sesión', () async {
      await entrar('Empleado', _ventasEInsumos);
      await _local.desdeVentas([_venta(1), _venta(2)]);
      await _local.desdeInsumos(insumos);
      expect(await _lista(), hasLength(2)); // los dos resúmenes
      await _local.eliminar('resumen:insumos');
      expect(_local.conteoNoLeidas.value, 1);
      await _local.eliminarTodas();
      expect(_local.conteoNoLeidas.value, 0);

      await _local.desdeVentas([_venta(1), _venta(2)]);
      await _local.desdeInsumos(insumos);
      await _local.refrescar();
      expect(await _lista(), isEmpty);

      await AuthService.instance.logout();
      await entrar('Empleado', _ventasEInsumos);
      await _local.desdeVentas([_venta(1), _venta(2)]);
      await _local.desdeInsumos(insumos);
      expect(await _lista(), isEmpty);
    });

    test('un dato nuevo sí genera una notificación nueva', () async {
      await entrar('Empleado', _ventasEInsumos);
      await _local.desdeVentas([_venta(1)]);
      await _local.desdeInsumos(insumos);
      await _local.eliminarTodas();

      await _local.desdeVentas([_venta(1), _venta(2)]);
      // El insumo 1 baja al mínimo; los demás siguen igual.
      await _local.desdeInsumos([_insumo(1, actual: '4'), ...insumos.skip(1)]);
      expect((await _lista()).map((n) => n.id), {'venta:2', 'insumo:1:bajo'});

      await _local.eliminar('insumo:1:bajo');
      await _local.desdeInsumos([_insumo(1, actual: '4'), ...insumos.skip(1)]);
      expect((await _lista()).map((n) => n.id), {'venta:2'});
    });
  });

  test('fecha relativa corta', () {
    final ahora = DateTime(2026, 11, 24, 15);
    expect(fechaRelativa(ahora, ahora), 'Ahora');
    expect(
      fechaRelativa(ahora.subtract(const Duration(minutes: 5)), ahora),
      'Hace 5 min',
    );
    expect(
      fechaRelativa(ahora.subtract(const Duration(hours: 3)), ahora),
      'Hace 3 h',
    );
    expect(fechaRelativa(DateTime(2026, 11, 23, 22), ahora), 'Ayer');
    expect(fechaRelativa(DateTime(2026, 11, 20, 9), ahora), '20 nov 2026');
  });

  group('pantallas', () {
    Future<void> montar(
      WidgetTester tester,
      Widget home, {
      ThemeData? tema,
      double ancho = 412,
      double letra = 1,
    }) async {
      tester.view.physicalSize = Size(ancho, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: tema ?? AppTheme.claro,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(letra)),
            child: child!,
          ),
          home: home,
        ),
      );
      await tester.pumpAndSettle();
    }

    setUp(() {
      backend.rutas['GET /insumos'] = (_) => respuesta(<Object>[]);
      backend.rutas['GET /ventas'] = (_) => respuesta(<Object>[]);
      backend.rutas['GET /productos-no-conformes'] = (_) =>
          respuesta(<Object>[]);
      backend.rutas['GET /productos'] = (_) => respuesta(catalogoPedidos);
    });

    for (final rol in ['Administrador', 'Empleado']) {
      testWidgets('$rol: campana en Inicio y en pantallas secundarias, a la '
          'izquierda de las iniciales', (tester) async {
        await entrar(rol, _ventasEInsumos);
        await montar(tester, adminHomeScreen());
        expect(find.byType(CampanaNotificaciones), findsOneWidget);
        expect(
          tester.getCenter(find.byType(CampanaNotificaciones)).dx,
          lessThan(tester.getCenter(find.text('AP')).dx),
        );
        await montar(tester, insumosScreen());
        expect(find.byType(CampanaNotificaciones), findsOneWidget);
        expect(find.byIcon(Icons.arrow_back), findsOneWidget);
      });
    }

    testWidgets('Dashboard: también lleva la campana', (tester) async {
      await entrar('Administrador', [
        _ver('Dashboard', 'Dashboard'),
        ..._ventasEInsumos,
      ]);
      // Vista ancha: la fuente de pruebas mide 1 em por letra y el resto del
      // Dashboard ya desborda a 412 dp con ella (también sin la campana).
      await montar(tester, adminHomeScreen(), ancho: 1000);
      expect(find.byType(CampanaNotificaciones), findsOneWidget);
    });

    testWidgets('el Cliente no tiene campana', (tester) async {
      await entrar('Cliente', const []);
      await montar(tester, const HomeScreen());
      expect(find.byType(CampanaNotificaciones), findsNothing);
    });

    testWidgets('la campana agrupa novedades y omite carga y lecturas', (
      tester,
    ) async {
      await entrar('Empleado', _ventasEInsumos);
      await montar(tester, insumosScreen());
      final giro = find.descendant(
        of: find.byType(CampanaNotificaciones),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Transform && widget.alignment == Alignment.topCenter,
        ),
      );
      double angulo() => tester.widget<Transform>(giro).transform.storage[1];
      var ahora = _ahora;
      NotificacionesLocal.relojCampana = () => ahora;
      addTearDown(() => NotificacionesLocal.relojCampana = DateTime.now);

      await _local.desdeVentas([_venta(1)]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 65));
      expect(angulo(), 0);

      await _local.desdeVentas([_venta(1), _venta(2)]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 65));
      expect(angulo().abs(), greaterThan(0));

      await _local.desdeVentas([_venta(1), _venta(2), _venta(3)]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 845));
      expect(angulo(), 0);

      ahora = ahora.add(const Duration(seconds: 3));
      await _local.desdeVentas([_venta(1), _venta(2), _venta(3), _venta(4)]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 65));
      expect(angulo().abs(), greaterThan(0));
      await tester.pumpAndSettle();

      await _local.marcarTodasLeidas();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 65));
      expect(angulo(), 0);
    });

    testWidgets('insignia: oculta en 0, número y 9+; Semantics', (
      tester,
    ) async {
      await entrar('Empleado', _ventasEInsumos);
      await _local.desdeVentas(const []);
      await montar(tester, insumosScreen());
      final campana = find.byType(CampanaNotificaciones);
      expect(
        find.descendant(of: campana, matching: find.byType(Text)),
        findsNothing,
      );
      expect(find.bySemanticsLabel('Notificaciones'), findsOneWidget);

      await _local.desdeVentas([_venta(1), _venta(2), _venta(3)]);
      await tester.pump();
      expect(
        find.descendant(of: campana, matching: find.text('3')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Notificaciones, 3 sin leer'),
        findsOneWidget,
      );

      await _local.desdeVentas([for (var i = 1; i <= 12; i++) _venta(i)]);
      await tester.pump();
      expect(
        find.descendant(of: campana, matching: find.text('9+')),
        findsOneWidget,
      );
    });

    testWidgets('pantalla: vacía, lista, marcar todas, abrir sin marcar '
        'todo', (tester) async {
      await entrar('Empleado', _ventasEInsumos);
      await montar(tester, insumosScreen());
      await tester.tap(find.byType(CampanaNotificaciones));
      await tester.pumpAndSettle();
      expect(find.byType(NotificacionesScreen), findsOneWidget);
      expect(find.text('No tienes notificaciones.'), findsOneWidget);
      expect(find.byType(CampanaNotificaciones), findsNothing);
      expect(find.text('Marcar todas como leídas'), findsNothing);
      final marcar = find.widgetWithIcon(IconButton, Icons.done_all);
      expect(tester.widget<IconButton>(marcar).onPressed, isNull);

      await _local.desdeVentas(const []);
      NotificacionesLocal.reloj = () => DateTime(2026, 11, 20, 9);
      await _local.desdeVentas([_venta(1)]);
      NotificacionesLocal.reloj = () => _ahora;
      await _local.desdeVentas([_venta(1), _venta(2)]);
      await tester.pumpAndSettle();
      final titulos = tester
          .widgetList<Text>(find.text('Nueva venta por verificar'))
          .toList();
      expect(titulos, hasLength(2));
      expect(
        tester.getTopLeft(find.text('VEN-002 · Cliente 2')).dy,
        lessThan(tester.getTopLeft(find.text('VEN-001 · Cliente 1')).dy),
      );
      expect(find.text('20 nov 2026'), findsOneWidget);
      expect(_sinLeer, findsNWidgets(2));
      expect(_local.conteoNoLeidas.value, 2);

      await tester.tap(marcar);
      await tester.pumpAndSettle();
      expect(
        find.text('Todas las notificaciones se marcaron como leídas'),
        findsOneWidget,
      );
      expect(_local.conteoNoLeidas.value, 0);
      expect(_sinLeer, findsNothing);
      expect(tester.widget<IconButton>(marcar).onPressed, isNull);
      expect(find.text('Nueva venta por verificar'), findsNWidgets(2));
    });

    final basuraTodas = find.widgetWithIcon(
      IconButton,
      Icons.delete_sweep_outlined,
    );
    final basuraUna = find.widgetWithIcon(IconButton, Icons.delete_outline);

    testWidgets('eliminar una: sin diálogo, avisa, baja el contador y no abre '
        'el destino', (tester) async {
      await entrar('Empleado', _ventasEInsumos);
      await _local.desdeVentas(const []);
      await _local.desdeVentas([_venta(1), _venta(2)]);
      await montar(tester, const NotificacionesScreen());
      expect(basuraUna, findsNWidgets(2));

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('venta:1')),
          matching: basuraUna,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Notificación eliminada'), findsOneWidget);
      expect(find.text('VEN-001 · Cliente 1'), findsNothing);
      expect(find.text('VEN-002 · Cliente 2'), findsOneWidget);
      expect(find.byType(NotificacionesScreen), findsOneWidget);
      expect(find.byType(SalesScreen), findsNothing);
      expect(_local.conteoNoLeidas.value, 1);
    });

    testWidgets('eliminar todas: cancelar no borra, confirmar sí', (
      tester,
    ) async {
      await entrar('Empleado', _ventasEInsumos);
      await _local.desdeVentas(const []);
      await montar(tester, const NotificacionesScreen());
      expect(tester.widget<IconButton>(basuraTodas).onPressed, isNull);

      await _local.desdeVentas([_venta(1), _venta(2)]);
      await tester.pumpAndSettle();
      await tester.tap(basuraTodas);
      await tester.pumpAndSettle();
      expect(find.text('Eliminar notificaciones'), findsOneWidget);
      expect(
        find.text('¿Quieres eliminar todas las notificaciones?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      expect(await _lista(), hasLength(2));
      expect(_local.conteoNoLeidas.value, 2);

      await tester.tap(basuraTodas);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await tester.pumpAndSettle();
      expect(
        find.text('Se eliminaron todas las notificaciones'),
        findsOneWidget,
      );
      expect(await _lista(), isEmpty);
      expect(_local.conteoNoLeidas.value, 0);
      expect(find.text('No tienes notificaciones.'), findsOneWidget);
      expect(tester.widget<IconButton>(basuraTodas).onPressed, isNull);
      expect(
        tester
            .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.done_all))
            .onPressed,
        isNull,
      );
    });

    for (final oscuro in [false, true]) {
      testWidgets('íconos de 48 dp con tooltip, a 360 dp en '
          '${oscuro ? 'oscuro' : 'claro'}', (tester) async {
        await entrar('Empleado', _ventasEInsumos);
        await _local.desdeVentas(const []);
        await _local.desdeVentas([_venta(1)]);
        await montar(
          tester,
          const NotificacionesScreen(),
          tema: oscuro ? AppTheme.oscuro : AppTheme.claro,
          ancho: 360,
        );
        expect(tester.takeException(), isNull);
        for (final tooltip in [
          'Regresar',
          'Marcar todas como leídas',
          'Eliminar todas las notificaciones',
          'Eliminar notificación',
        ]) {
          final boton = find.ancestor(
            of: find.byTooltip(tooltip),
            matching: find.byType(IconButton),
          );
          final tamano = tester.getSize(boton);
          expect(tamano.width, greaterThanOrEqualTo(48), reason: tooltip);
          expect(tamano.height, greaterThanOrEqualTo(48), reason: tooltip);
        }
      });
    }

    for (final ancho in [320.0, 360.0]) {
      for (final oscuro in [false, true]) {
        testWidgets('encabezado a ${ancho.toInt()} dp en '
            '${oscuro ? 'oscuro' : 'claro'}: mismas medidas con y sin flecha, '
            'sin solaparse', (tester) async {
          await entrar('Empleado', _ventasEInsumos);
          // Inicio (sin flecha) e Insumos (con flecha).
          for (final pantalla in [adminHomeScreen(), insumosScreen()]) {
            await montar(
              tester,
              pantalla,
              tema: oscuro ? AppTheme.oscuro : AppTheme.claro,
              ancho: ancho,
            );
            expect(tester.takeException(), isNull);
            final encabezado = find.byType(AppHeader);
            expect(tester.getSize(encabezado).height, MedidasEncabezado.alto);
            final titulo = find.text('La Sirena Pizza');
            expect(
              tester.widget<Text>(titulo).style!.fontSize,
              MedidasEncabezado.letraTitulo,
            );
            final campana = find.byType(CampanaNotificaciones);
            // El rectángulo visible del título, ya reducido si hizo falta.
            final caja = tester.getRect(
              find.ancestor(of: titulo, matching: find.byType(FittedBox)),
            );
            expect(
              tester.getRect(titulo).right,
              lessThanOrEqualTo(tester.getRect(campana).left),
            );
            expect(caja.right, lessThan(tester.getRect(campana).left));
            final avatar = find.ancestor(
              of: find.descendant(of: encabezado, matching: find.text('AP')),
              matching: find.byType(Container),
            );
            expect(
              tester.getSize(avatar.first),
              const Size.square(MedidasEncabezado.avatar),
            );
            final circuloCampana = find
                .ancestor(
                  of: find.descendant(
                    of: campana,
                    matching: find.byIcon(Icons.notifications_none),
                  ),
                  matching: find.byType(Container),
                )
                .first;
            expect(
              tester.getSize(circuloCampana),
              tester.getSize(avatar.first),
            );
            expect(
              tester.getCenter(circuloCampana).dy,
              tester.getCenter(avatar.first).dy,
            );
            expect(
              tester.getRect(avatar.first).left -
                  tester.getRect(circuloCampana).right,
              9,
            );
          }
        });
      }
    }

    testWidgets('tocar: marca leída y va a Ventas con permiso', (tester) async {
      await entrar('Empleado', _ventasEInsumos);
      await _local.desdeVentas(const []);
      await _local.desdeVentas([_venta(1)]);
      await montar(tester, const NotificacionesScreen());
      await tester.tap(find.text('Nueva venta por verificar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));
      expect(_local.conteoNoLeidas.value, 0);
      expect(find.byType(SalesScreen), findsOneWidget);
    });

    testWidgets('tocar: va a Insumos con permiso', (tester) async {
      await entrar('Empleado', _ventasEInsumos);
      await _local.desdeInsumos([_insumo(1)]);
      await _local.desdeInsumos([_insumo(1, actual: '0')]);
      await montar(tester, const NotificacionesScreen());
      await tester.tap(find.text('Insumo agotado'));
      await tester.pumpAndSettle();
      expect(find.text('Insumos'), findsWidgets);
      expect(
        find.textContaining('Total insumos', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('tocar sin permiso: solo la marca leída y avisa', (
      tester,
    ) async {
      await entrar('Empleado', _ventasEInsumos);
      await _local.desdeVentas(const []);
      await _local.desdeVentas([_venta(1)]);
      // El rol perdió Ventas: se refresca el perfil sin ese permiso.
      backend.rutas['GET /auth/me'] = (_) => respuesta({
        ...usuarioJson(rol: 'Empleado', permisos: [_ver('Compras', 'Insumos')]),
        'id': 7,
      });
      await AuthService.instance.refrescarPerfil();
      await montar(tester, const NotificacionesScreen());
      await tester.tap(find.text('Nueva venta por verificar'));
      await tester.pumpAndSettle();
      expect(_local.conteoNoLeidas.value, 0);
      expect(find.text('No tienes acceso a ese módulo.'), findsOneWidget);
      expect(find.byType(NotificacionesScreen), findsOneWidget);
    });

    for (final oscuro in [false, true]) {
      testWidgets('sin desborde a 320 dp con letra al 130 % en '
          '${oscuro ? 'oscuro' : 'claro'}', (tester) async {
        await entrar('Empleado', _ventasEInsumos);
        await _local.desdeVentas(const []);
        await _local.desdeVentas([for (var i = 1; i <= 12; i++) _venta(i)]);
        final tema = oscuro ? AppTheme.oscuro : AppTheme.claro;
        await montar(
          tester,
          insumosScreen(),
          tema: tema,
          ancho: 320,
          letra: 1.3,
        );
        expect(tester.takeException(), isNull);
        await montar(
          tester,
          const NotificacionesScreen(),
          tema: tema,
          ancho: 320,
          letra: 1.3,
        );
        expect(tester.takeException(), isNull);
        await montar(
          tester,
          adminHomeScreen(),
          tema: tema,
          ancho: 320,
          letra: 1.3,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('SSE alimenta la lista y la campana sin repetir la venta', (
    tester,
  ) async {
    final eventos = EventosFalsos()..instalar();
    addTearDown(eventos.cerrar);
    var ventas = <Object>[];
    backend.rutas['GET /ventas'] = (_) => respuesta(ventas);
    PendingSalesService.instance.start();
    await entrar('Empleado', _ventasEInsumos);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          appBar: PreferredSize(
            preferredSize: Size.fromHeight(48),
            child: CampanaNotificaciones(),
          ),
          body: NotificacionesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    TiempoReal.instance.iniciarSesion();
    await tester.pump();
    ventas = [
      {
        'id_venta': 81,
        'estado': 'Por verificar',
        'cliente_nombre': 'Cliente 81',
      },
    ];
    for (var i = 0; i < 2; i++) {
      eventos.cambio('ventas', '81');
      await tester.pumpAndSettle();
    }

    expect(_local.conteoNoLeidas.value, 1);
    expect(PendingSalesService.instance.count.value, 1);
    expect(find.text('Nueva venta por verificar'), findsOneWidget);
    expect(find.bySemanticsLabel('Notificaciones, 1 sin leer'), findsOneWidget);
    await AuthService.instance.logout();
    TiempoReal.instance.cerrarSesion();
  });
}
