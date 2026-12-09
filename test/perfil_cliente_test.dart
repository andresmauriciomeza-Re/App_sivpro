import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sivpro_app/admin/screens/purchases_screen.dart' as personal;
import 'package:sivpro_app/auth/auth_service.dart';
import 'package:sivpro_app/auth/login_screen.dart';
import 'package:sivpro_app/auth/session_manager.dart';
import 'package:sivpro_app/auth/token_storage.dart';
import 'package:sivpro_app/client/screens/cart_screen.dart';
import 'package:sivpro_app/client/screens/home_screen.dart';
import 'package:sivpro_app/client/screens/menu_screen.dart';
import 'package:sivpro_app/client/screens/my_orders_screen.dart';
import 'package:sivpro_app/client/screens/profile_screen.dart';
import 'package:sivpro_app/client/widgets/bottom_nav.dart';
import 'package:sivpro_app/shared/mensaje_app.dart';
import 'package:sivpro_app/shared/modo_oscuro_controller.dart';
import 'package:sivpro_app/shared/tarjeta_cuenta_google.dart';
import 'package:sivpro_app/theme/app_theme.dart';
import 'package:sivpro_app/theme/paleta_app.dart';

import 'package:sivpro_app/shared/tiempo_real.dart';

import 'support/backend_falso.dart';

const _capturasGoogle = bool.fromEnvironment('CAPTURAS_PERFIL_GOOGLE');
const _marcoCaptura = ValueKey('perfil-google-captura');

Future<void> _montar(
  WidgetTester tester,
  Widget pantalla, {
  double ancho = 420,
  double letra = 1,
  SessionManager? gestor,
  ThemeData? tema,
}) async {
  tester.view.physicalSize = Size(ancho, _capturasGoogle ? 940 : 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      // Tema de la app para el cliente: claro (ver temaOscuroActivo).
      theme: tema ?? AppTheme.claro,
      navigatorKey: gestor?.navigatorKey,
      scaffoldMessengerKey: gestor?.messengerKey,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(letra)),
        child: _capturasGoogle
            ? RepaintBoundary(key: _marcoCaptura, child: child)
            : child!,
      ),
      home: pantalla,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _capturarPerfil(WidgetTester tester, String nombre) async {
  if (!_capturasGoogle) return;
  final contexto = tester.element(find.byType(TarjetaCuentaGoogle));
  await tester.runAsync(() async {
    await precacheImage(const AssetImage('assets/img/google_g.png'), contexto);
  });
  await tester.pumpAndSettle();
  final marco = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_marcoCaptura),
  );
  await tester.runAsync(() async {
    final imagen = await marco.toImage(pixelRatio: 2);
    try {
      final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
      final carpeta = Directory('build/capturas_google')
        ..createSync(recursive: true);
      await File('${carpeta.path}/$nombre.png').writeAsBytes(
        datos!.buffer.asUint8List(datos.offsetInBytes, datos.lengthInBytes),
      );
    } finally {
      imagen.dispose();
    }
  });
}

Future<void> _fuenteCapturas() async {
  if (!_capturasGoogle || !Platform.isWindows) return;
  final raiz = Platform.environment['SystemRoot'] ?? r'C:\Windows';
  final base = File('$raiz/Fonts/segoeui.ttf');
  final negrita = File('$raiz/Fonts/segoeuib.ttf');
  if (!await base.exists() || !await negrita.exists()) return;

  final normal = ByteData.sublistView(await base.readAsBytes());
  final gruesa = ByteData.sublistView(await negrita.readAsBytes());
  for (final familia in ['Poppins', 'Montserrat']) {
    for (final (variante, datos) in [
      ('regular', normal),
      ('500', normal),
      ('600', gruesa),
      ('700', gruesa),
      ('800', gruesa),
    ]) {
      final fuente = FontLoader('${familia}_$variante')
        ..addFont(Future.value(datos));
      await fuente.load();
    }
  }
  final iconos = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await iconos.load();
}

Finder _campoContrasenaGoogle() => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.byType(TextField),
);

Future<void> _abrirDialogoGoogle(
  WidgetTester tester, {
  bool desvincular = false,
}) async {
  final accion = find.widgetWithText(
    TextButton,
    desvincular ? 'Desvincular' : 'Vincular',
  );
  await tester.ensureVisible(accion);
  await tester.tap(accion);
  await tester.pumpAndSettle();
}

Future<void> _confirmarGoogle(
  WidgetTester tester, {
  bool desvincular = false,
  bool esperar = true,
}) async {
  await tester.enterText(_campoContrasenaGoogle(), 'Clave de prueba');
  await tester.tap(
    find.widgetWithText(FilledButton, desvincular ? 'Desvincular' : 'Vincular'),
  );
  if (esperar) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
}

Brightness _brillo(WidgetTester tester, Type pantalla) => Theme.of(
  tester.element(
    find.descendant(of: find.byType(pantalla), matching: find.byType(Scaffold)),
  ),
).brightness;

/// Fondo de la cápsula de la barra inferior del cliente.
Color? _fondoBarra(WidgetTester tester) =>
    (tester
                .widgetList<Container>(
                  find.descendant(
                    of: find.byType(AppBottomNav),
                    matching: find.byType(Container),
                  ),
                )
                .first
                .decoration!
            as BoxDecoration)
        .color;

Future<void> _guardar(
  WidgetTester tester, {
  required String correo,
  required String telefono,
}) async {
  await tester.tap(find.text('Editar'));
  await tester.pump();
  await tester.enterText(find.byType(TextField).at(0), correo);
  await tester.enterText(find.byType(TextField).at(1), telefono);
  await tester.tap(find.text('Guardar'));
  await tester.pump();
  await tester.pump();
}

void main() {
  late BackendFalso backend;

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await _fuenteCapturas();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ModoOscuroController.instance.cambiar(false);
    backend = BackendFalso()..loginComo('Cliente');
    backend.rutas['GET /auth/me'] = (_) =>
        respuesta({'usuario': usuarioJson()});
    await AuthService.instance.login('ana@correo.com', 'Clave1234');
  });
  tearDown(() async {
    await AuthService.instance.logout();
    await ModoOscuroController.instance.cambiar(false);
  });

  for (final (rol, pantalla) in [
    ('Cliente', const ProfileScreen()),
    ('Administrador', const personal.ProfileScreen()),
    ('Empleado', const personal.ProfileScreen()),
  ]) {
    testWidgets('presenta el perfil de $rol a 320 dp con letra al 130 %', (
      tester,
    ) async {
      backend.loginComo(rol);
      final esCliente = rol == 'Cliente';
      const nombre = 'Ana Carolina Valentina Pérez de la Santa Cruz';
      backend.rutas['GET /auth/me'] = (_) => respuesta({
        'usuario': {...usuarioJson(rol: rol), if (!esCliente) 'nombre': nombre},
      });
      await AuthService.instance.login('ana@correo.com', 'Clave1234');
      await _montar(
        tester,
        pantalla,
        ancho: 320,
        letra: 1.3,
        tema: rol == 'Empleado' ? AppTheme.oscuro : AppTheme.claro,
      );
      expect(find.text(rol), findsOneWidget);
      expect(find.text('Datos personales'), findsOneWidget);
      expect(find.text('Preferencias y seguridad'), findsOneWidget);
      if (esCliente) {
        expect(find.text('¡Hola, Ana!'), findsOneWidget);
        expect(find.text('Datos de contacto'), findsOneWidget);
        expect(find.text('•••• 4050'), findsOneWidget);
        expect(find.text('1020304050'), findsNothing);
        expect(find.text('300 ••• •567'), findsOneWidget);
        expect(find.text('3001234567'), findsNothing);
        expect(find.byType(TextField), findsNothing);
        expect(find.byTooltip('Solo lectura'), findsNWidgets(2));
      }
      if (!esCliente) {
        expect(find.text(nombre), findsNWidgets(2));
        expect(find.byTooltip('Solo lectura'), findsNWidgets(3));
        expect(find.byType(TextField), findsNothing);
        expect(find.byType(personal.ModuleBottomNav), findsOneWidget);
        expect(find.byType(AppBottomNav), findsNothing);
        expect(
          _brillo(tester, personal.ProfileScreen),
          rol == 'Empleado' ? Brightness.dark : Brightness.light,
        );
      }
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      final campos = tester.widgetList<TextField>(find.byType(TextField));
      expect(campos.where((campo) => campo.enabled == false), isEmpty);
      expect(campos.where((campo) => campo.enabled == true), hasLength(2));
      expect(tester.takeException(), isNull);
    });
  }

  for (final (ancho, letra) in [(320.0, 1.5), (412.0, 1.0), (600.0, 1.0)]) {
    testWidgets('perfil Cliente adapta datos largos a $ancho dp', (
      tester,
    ) async {
      const nombre = 'Alejandriana Esperanza Sacramento de la Santa Cruz';
      const correo = 'alejandriana.esperanza.sacramento@ejemplo.co';
      backend.rutas['GET /auth/me'] = (_) => respuesta({
        'usuario': {...usuarioJson(), 'nombre': nombre, 'correo': correo},
      });
      await ModoOscuroController.instance.cambiar(ancho == 320);
      await _montar(tester, const ProfileScreen(), ancho: ancho, letra: letra);

      expect(find.text('¡Hola, Alejandriana!'), findsOneWidget);
      expect(find.text(nombre), findsOneWidget);
      expect(find.text(correo), findsOneWidget);
      final tipo = tester.getTopLeft(find.text('Tipo de documento'));
      final numero = tester.getTopLeft(find.text('N.º de documento'));
      if (ancho == 320) {
        expect(numero.dx, tipo.dx);
        expect(numero.dy, greaterThan(tipo.dy));
      } else {
        expect(numero.dx, greaterThan(tipo.dx));
        expect(numero.dy, closeTo(tipo.dy, 0.1));
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final (accion, destino) in [
    ('Volver al menú', MenuScreen),
    ('Cerrar sesión', LoginScreen),
  ]) {
    testWidgets('perfil Cliente ejecuta $accion', (tester) async {
      backend.rutas['GET /productos'] = (_) => respuesta(<Object>[]);
      await _montar(tester, const ProfileScreen());
      final cerrar = find.widgetWithText(OutlinedButton, 'Cerrar sesión');
      final menu = find.widgetWithText(OutlinedButton, 'Volver al menú');
      expect(tester.getSize(cerrar), tester.getSize(menu));
      expect(
        tester.getTopLeft(menu).dy,
        greaterThan(tester.getTopLeft(cerrar).dy),
      );
      final boton = find.widgetWithText(OutlinedButton, accion);
      await tester.ensureVisible(boton);
      await tester.tap(boton);
      await tester.pumpAndSettle();

      expect(find.byType(destino), findsOneWidget);
      expect(find.byType(ProfileScreen), findsNothing);
      expect(AuthService.instance.isAuthenticated, destino == MenuScreen);
      expect(
        await TokenStorage.instance.read(),
        destino == MenuScreen ? isNotNull : isNull,
      );
    });
  }

  testWidgets('el aviso de perfil espera hasta que termine la edición', (
    tester,
  ) async {
    final eventos = EventosFalsos()..instalar();
    addTearDown(eventos.cerrar);
    await _montar(tester, const ProfileScreen());
    TiempoReal.instance.iniciarSesion();
    await tester.pump();

    await tester.tap(find.text('Editar'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'borrador@correo.com');
    backend.rutas['GET /auth/me'] = (_) => respuesta({
      'usuario': {...usuarioJson(), 'correo': 'nuevo@correo.com'},
    });

    eventos.cambio('usuarios', '7');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 701));
    expect(backend.a('GET /auth/me'), hasLength(1));
    expect(find.text('borrador@correo.com'), findsOneWidget);

    await tester.tap(find.text('Cancelar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 701));
    await tester.pump();
    expect(backend.a('GET /auth/me'), hasLength(2));
    expect(find.text('nuevo@correo.com'), findsOneWidget);
  });

  testWidgets('la tarjeta "Modo oscuro" alterna y guarda la preferencia; el '
      'perfil y su barra pasan a oscuro', (tester) async {
    await _montar(tester, const ProfileScreen());
    expect(find.byType(SwitchListTile), findsOneWidget);
    expect(find.text('Desactivado'), findsOneWidget);
    expect(_brillo(tester, ProfileScreen), Brightness.light);
    expect(_fondoBarra(tester), Colors.white);

    await tester.tap(find.text('Modo oscuro'));
    await tester.pumpAndSettle();
    expect(ModoOscuroController.instance.oscuro.value, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(ModoOscuroController.clave), isTrue);
    expect(find.text('Activado'), findsOneWidget);
    expect(_brillo(tester, ProfileScreen), Brightness.dark);
    expect(
      tester
          .widget<Scaffold>(
            find.descendant(
              of: find.byType(ProfileScreen),
              matching: find.byType(Scaffold),
            ),
          )
          .backgroundColor,
      PaletaApp.fondoOscuro,
    );
    expect(_fondoBarra(tester), PaletaApp.tarjetaOscura);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(prefs.getBool(ModoOscuroController.clave), isFalse);
    expect(_brillo(tester, ProfileScreen), Brightness.light);
  });

  // Con la preferencia activa, todas las pestañas del cliente (y su barra)
  // pasan a oscuro.
  for (final (nombre, pantalla, tipo) in [
    ('Inicio', const HomeScreen() as Widget, HomeScreen),
    ('Menú', const MenuScreen() as Widget, MenuScreen),
    ('Carrito', const CartScreen() as Widget, CartScreen),
    ('Mis pedidos', const MyOrdersScreen() as Widget, MyOrdersScreen),
  ]) {
    testWidgets('$nombre pasa a oscuro (con su barra) con la preferencia '
        'activa', (tester) async {
      await ModoOscuroController.instance.cambiar(true);
      // Ancho amplio: la fuente de pruebas mide 1 em por letra.
      await _montar(tester, pantalla, ancho: 1000);
      expect(_brillo(tester, tipo), Brightness.dark);
      expect(_fondoBarra(tester), PaletaApp.tarjetaOscura);
    });
  }

  // La fuente de pruebas mide 1 em por letra (más ancha que Poppins): el
  // ancho de 320 dp se midió aparte con Poppins real.
  for (final oscuro in [false, true]) {
    testWidgets('perfil ${oscuro ? 'oscuro' : 'claro'} sin desborde con letra '
        'al 130 %', (tester) async {
      await ModoOscuroController.instance.cambiar(oscuro);
      await _montar(tester, const ProfileScreen(), ancho: 412, letra: 1.3);
      expect(
        _brillo(tester, ProfileScreen),
        oscuro ? Brightness.dark : Brightness.light,
      );
      expect(tester.takeException(), isNull);
    });
  }

  group('validación frente a PUT /auth/perfil', () {
    for (final (correo, telefono, mensaje) in [
      ('ana@correo', '3001234567', 'Ingresa un correo válido y sin espacios.'),
      (
        '.ana@correo.com',
        '3001234567',
        'Ingresa un correo válido y sin espacios.',
      ),
      (
        'ana@correo.com',
        '123456',
        'El teléfono debe tener solo números, entre 7 y 15 dígitos.',
      ),
      ('', '3001234567', 'El correo es obligatorio'),
    ]) {
      testWidgets('rechaza "$correo" / "$telefono" sin llamar', (tester) async {
        await _montar(tester, const ProfileScreen());
        await _guardar(tester, correo: correo, telefono: telefono);
        expect(find.text(mensaje), findsOneWidget);
        expect(backend.a('PUT /auth/perfil'), isEmpty);
      });
    }

    testWidgets('actualiza el teléfono de forma independiente', (tester) async {
      backend.rutas['PUT /auth/perfil'] = (_) => respuesta({
        'usuario': {
          ...usuarioJson(),
          'telefono': '3111234567',
          'googleVinculado': true,
        },
      });
      await _montar(tester, const ProfileScreen());
      await _guardar(tester, correo: 'ana@correo.com', telefono: '3111234567');
      expect(backend.cuerpo(backend.a('PUT /auth/perfil').single), {
        'telefono': '3111234567',
      });
      expect(backend.a('POST /auth/perfil/correo/solicitar'), isEmpty);
      expect(AuthService.instance.usuario?.googleVinculado, isTrue);
    });

    for (final (rol, pantalla) in [
      ('Cliente', ProfileScreen()),
      ('Administrador', personal.ProfileScreen()),
      ('Empleado', personal.ProfileScreen()),
    ]) {
      testWidgets('$rol verifica el correo y cierra sesión tras el 204', (
        tester,
      ) async {
        final auth = AuthService.instance;
        backend.loginComo(rol);
        backend.rutas['GET /auth/me'] = (_) =>
            respuesta({'usuario': usuarioJson(rol: rol)});
        await auth.login('ana@correo.com', 'Clave1234');
        final ids = ['a' * 64, 'b' * 64];
        backend.rutas['POST /auth/perfil/correo/solicitar'] = (_) => respuesta({
          'solicitud':
              ids[backend.a('POST /auth/perfil/correo/solicitar').length - 1],
          'minutos_vigencia': 15,
        }, 202);
        backend.rutas['POST /auth/perfil/correo/confirmar'] = (_) =>
            backend.a('POST /auth/perfil/correo/confirmar').length == 1
            ? errorBackend(
                400,
                'El código es incorrecto o venció.',
                code: 'CAMBIO_CORREO_CODIGO_INVALIDO',
              )
            : http.Response('', 204);
        await _montar(tester, pantalla);
        await tester.tap(find.text('Editar'));
        await tester.pumpAndSettle();
        final correo = find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.keyboardType == TextInputType.emailAddress,
        );
        await tester.enterText(correo, 'Ana.Nueva+1@Correo.CO');
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        await tester.enterText(_campoContrasenaGoogle(), 'Clave1234');
        await tester.tap(find.text('Enviar código'));
        await tester.pumpAndSettle();
        expect(
          backend.cuerpo(
            backend.a('POST /auth/perfil/correo/solicitar').single,
          ),
          {'correo': 'ana.nueva+1@correo.co', 'contrasena': 'Clave1234'},
        );
        expect(backend.a('PUT /auth/perfil'), isEmpty);
        expect(auth.currentEmail, 'ana@correo.com');
        expect(find.textContaining('Cambio pendiente'), findsOneWidget);
        await tester.enterText(_campoContrasenaGoogle(), '123456');
        await tester.tap(find.text('Confirmar correo'));
        await tester.pumpAndSettle();
        expect(find.text('El código es incorrecto o venció.'), findsOneWidget);
        await tester.tap(find.text('Reenviar código'));
        await tester.pumpAndSettle();
        await tester.enterText(_campoContrasenaGoogle().last, 'Clave1234');
        await tester.tap(find.text('Enviar código'));
        await tester.pumpAndSettle();
        await tester.enterText(_campoContrasenaGoogle(), '654321');
        await tester.tap(find.text('Confirmar correo'));
        await tester.pumpAndSettle();
        final peticiones = backend.a('POST /auth/perfil/correo/confirmar');
        expect(backend.cuerpo(peticiones.first), {
          'solicitud': ids.first,
          'codigo': '123456',
        });
        expect(backend.cuerpo(peticiones.last), {
          'solicitud': ids.last,
          'codigo': '654321',
        });
        expect(auth.solicitudCorreo, isNull);
        expect(auth.isAuthenticated, isFalse);
      });
    }

    for (final (estado, mensaje) in [
      (400, 'Ingresa un correo válido y sin espacios.'),
      (409, 'Este correo ya está registrado.'),
      (
        429,
        'Demasiadas actualizaciones de perfil. Intenta de nuevo más tarde.',
      ),
    ]) {
      testWidgets('$estado muestra el mensaje del backend', (tester) async {
        backend.rutas['PUT /auth/perfil'] = (_) =>
            errorBackend(estado, mensaje);
        await _montar(tester, const ProfileScreen());
        await _guardar(
          tester,
          correo: 'ana@correo.com',
          telefono: '3111234567',
        );
        expect(find.text(mensaje), findsOneWidget);
        expect(find.text('Guardar'), findsOneWidget); // sigue editando
      });
    }
  });

  testWidgets('el contacto del personal conserva la verificación de correo', (
    tester,
  ) async {
    const rol = 'Administrador';
    backend.loginComo(rol);
    final usuario = usuarioJson(rol: rol);
    backend.rutas['GET /auth/me'] = (_) => respuesta(usuario);
    backend.rutas['PUT /auth/perfil'] = (_) =>
        respuesta({...usuario, 'telefono': '3109876543'});
    await AuthService.instance.login('ana@correo.com', 'Clave1234');
    await _montar(tester, const personal.ProfileScreen());

    await _guardar(tester, correo: 'nuevo@correo.com', telefono: '3109876543');
    await tester.pumpAndSettle();
    expect(find.text('Cambiar correo electrónico'), findsOneWidget);
    expect(backend.cuerpo(backend.a('PUT /auth/perfil').single), {
      'telefono': '3109876543',
    });
    expect(backend.a('POST /auth/perfil/correo/solicitar'), isEmpty);
    await tester.tap(find.text('Cancelar').last);
    await tester.pumpAndSettle();

    expect(find.text('ana@correo.com'), findsOneWidget);
    expect(find.text('3109876543'), findsOneWidget);
    expect(find.byTooltip('Solo lectura'), findsNWidgets(3));
    expect(find.byType(TextField), findsNothing);
  });

  group('cuenta de Google en el perfil', () {
    late AuthService auth;
    const perfiles = [
      ('Cliente', ProfileScreen()),
      ('Administrador', personal.ProfileScreen()),
      ('Empleado', personal.ProfileScreen()),
    ];
    const permisosPersonal = [
      {
        'modulo': 'Compras',
        'nombre': 'Insumos',
        'privilegios': ['Ver'],
      },
    ];

    void simularGoogle({
      bool habilitado = true,
      Future<String?> Function()? obtenerToken,
    }) {
      auth.configurarGoogleParaPruebas(
        habilitado: habilitado,
        inicializar: () async {},
        obtenerToken: obtenerToken ?? () async => 'identidad-de-prueba',
      );
    }

    void perfilGoogle(Object? estado, {String rol = 'Cliente'}) {
      backend.rutas['GET /auth/me'] = (_) =>
          respuesta({...usuarioJson(rol: rol), 'googleVinculado': estado});
    }

    setUp(() {
      auth = AuthService.instance;
      simularGoogle();
      perfilGoogle(false);
    });
    tearDown(() => auth.configurarGoogleParaPruebas());

    testWidgets('se oculta cuando Google está deshabilitado', (tester) async {
      simularGoogle(habilitado: false);
      await _montar(tester, const ProfileScreen());
      expect(find.text('Cuenta de Google'), findsNothing);
      expect(find.text('Vincular'), findsNothing);
    });

    for (final (rol, pantalla, estado, etiqueta, accion) in [
      (
        'Cliente',
        const ProfileScreen() as Widget,
        false,
        'No vinculada',
        'Vincular',
      ),
      (
        'Administrador',
        const personal.ProfileScreen(),
        true,
        'Vinculada',
        'Desvincular',
      ),
      (
        'Empleado',
        const personal.ProfileScreen(),
        null,
        'Estado no disponible',
        'Actualizar perfil',
      ),
    ]) {
      testWidgets('muestra el estado y la acción permitida para $rol', (
        tester,
      ) async {
        // Emula una respuesta antigua que omite el campo.
        if (estado == null) {
          backend.rutas['GET /auth/me'] = (_) =>
              respuesta(usuarioJson(rol: rol));
        } else {
          perfilGoogle(estado, rol: rol);
        }
        backend.loginComo(rol);
        await auth.login('ana@correo.com', 'Clave de prueba');
        await _montar(tester, pantalla);
        expect(find.text('Cuenta de Google'), findsOneWidget);
        expect(find.text(etiqueta), findsOneWidget);
        expect(find.text(accion), findsOneWidget);
        for (final otra in ['Vincular', 'Desvincular', 'Actualizar perfil']) {
          if (otra != accion) expect(find.text(otra), findsNothing);
        }
        if (estado == true) {
          expect(
            find.descendant(
              of: find.byType(TarjetaCuentaGoogle),
              matching: find.byIcon(Icons.check_circle_outline),
            ),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
        if (_capturasGoogle && rol == 'Cliente') {
          perfilGoogle(true);
          await auth.refrescarPerfil();
          await tester.pumpAndSettle();
          await _capturarPerfil(tester, 'perfil-cliente-claro');
          await ModoOscuroController.instance.cambiar(true);
          await tester.pumpAndSettle();
          await _capturarPerfil(tester, 'perfil-cliente-oscuro');
        }
        if (estado == null) {
          perfilGoogle(false, rol: rol);
          await tester.ensureVisible(find.text(accion));
          await tester.tap(find.text(accion));
          await tester.pumpAndSettle();
          expect(find.text('No vinculada'), findsOneWidget);
          expect(find.text('Vincular'), findsOneWidget);
          expect(backend.a('GET /auth/me'), hasLength(2));
        }
      });
    }

    testWidgets('el estado desconocido solo ofrece volver a consultar', (
      tester,
    ) async {
      perfilGoogle(null);
      await _montar(tester, const ProfileScreen(), ancho: 360, letra: 1.3);
      expect(find.text('Estado no disponible'), findsOneWidget);
      perfilGoogle(false);
      final actualizar = find.text('Actualizar perfil');
      await tester.ensureVisible(actualizar);
      await tester.tap(actualizar);
      await tester.pumpAndSettle();
      expect(find.text('No vinculada'), findsOneWidget);
      expect(find.text('Vincular'), findsOneWidget);
      expect(backend.a('GET /auth/me'), hasLength(2));
      expect(backend.a('POST /auth/google/vincular'), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'el diálogo permite ver la contraseña y cancelar sin enviarla',
      (tester) async {
        await _montar(tester, const ProfileScreen());
        await _abrirDialogoGoogle(tester);
        await _capturarPerfil(tester, 'dialogo-vincular');
        final campo = _campoContrasenaGoogle();
        await tester.enterText(campo, 'Clave de prueba');
        expect(tester.widget<TextField>(campo).obscureText, isTrue);
        await tester.tap(find.byTooltip('Mostrar contraseña'));
        await tester.pump();
        expect(tester.widget<TextField>(campo).obscureText, isFalse);
        await tester.tap(find.byTooltip('Ocultar contraseña'));
        await tester.pump();
        expect(tester.widget<TextField>(campo).obscureText, isTrue);
        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(backend.a('POST /auth/google/vincular'), isEmpty);
        await _abrirDialogoGoogle(tester);
        expect(tester.widget<TextField>(campo).controller!.text, isEmpty);
      },
    );

    for (final (rol, pantalla) in perfiles) {
      testWidgets(
        '$rol espera la confirmación de /me y conserva el JWT y los permisos',
        (tester) async {
          final permisos = rol == 'Cliente'
              ? <Map<String, dynamic>>[]
              : permisosPersonal;
          final usuario = usuarioJson(rol: rol, permisos: permisos);
          backend.loginComo(rol, permisos: permisos);
          await auth.login('ana@correo.com', 'Clave de prueba');
          final efectivo = auth.rol;
          backend.rutas['GET /auth/me'] = (_) =>
              respuesta({...usuario, 'googleVinculado': false});
          final perfil = Completer<http.Response>();
          backend.rutas['POST /auth/google/vincular'] = (_) {
            backend.rutas['GET /auth/me'] = (_) => perfil.future;
            return http.Response('', 204);
          };
          await _montar(tester, pantalla);
          await _abrirDialogoGoogle(tester);
          await _confirmarGoogle(tester, esperar: false);

          expect(find.text('Vinculada'), findsNothing);
          expect(find.text('Estado no disponible'), findsOneWidget);
          final accion = tester.widget<TextButton>(
            find.descendant(
              of: find.byType(TarjetaCuentaGoogle),
              matching: find.byType(TextButton),
            ),
          );
          expect(accion.onPressed, isNull);
          expect(backend.a('POST /auth/google/vincular'), hasLength(1));
          expect(backend.a('GET /auth/me'), hasLength(2));
          perfil.complete(respuesta({...usuario, 'googleVinculado': true}));
          await tester.pumpAndSettle();

          expect(find.text('Vinculada'), findsOneWidget);
          expect(find.text('Cuenta de Google vinculada.'), findsOneWidget);
          expect(auth.usuario?.googleVinculado, isTrue);
          expect(auth.rol, efectivo);
          expect(auth.puedeVer('Compras', 'Insumos'), permisos.isNotEmpty);
          expect(
            auth.puedeVer('Compras', 'Insumos', privilegio: 'Editar'),
            isFalse,
          );
          expect(await TokenStorage.instance.read(), 'token-de-prueba');
          final solicitud = backend.a('POST /auth/google/vincular').single;
          expect(solicitud.headers['authorization'], 'Bearer token-de-prueba');
          expect(backend.cuerpo(solicitud), {
            'contrasena': 'Clave de prueba',
            'firebaseIdToken': 'identidad-de-prueba',
          });
        },
      );
    }

    testWidgets('tras un 204 fallido al actualizar, solo repite el GET', (
      tester,
    ) async {
      backend.rutas['POST /auth/google/vincular'] = (_) {
        backend.rutas['GET /auth/me'] = (_) =>
            errorBackend(503, 'Diagnóstico interno simulado');
        return http.Response('', 204);
      };
      await _montar(tester, const ProfileScreen());
      await _abrirDialogoGoogle(tester);
      await _confirmarGoogle(tester);
      expect(
        find.textContaining('La vinculación fue aceptada'),
        findsOneWidget,
      );
      expect(find.textContaining('Diagnóstico interno'), findsNothing);
      expect(find.text('Estado no disponible'), findsOneWidget);
      expect(find.text('Vincular'), findsNothing);
      expect(auth.isAuthenticated, isTrue);

      // El bloqueo sigue vigente si se sale del perfil y se abre otra vez.
      await tester.pumpWidget(const SizedBox.shrink());
      await _montar(tester, const ProfileScreen());
      expect(find.textContaining('Diagnóstico interno'), findsNothing);
      expect(find.text('Vincular'), findsNothing);
      perfilGoogle(true);
      final actualizar = find.text('Actualizar perfil');
      await tester.ensureVisible(actualizar);
      await tester.tap(actualizar);
      await tester.pumpAndSettle();
      expect(find.text('Vinculada'), findsOneWidget);
      expect(backend.a('POST /auth/google/vincular'), hasLength(1));
      expect(backend.a('GET /auth/me'), hasLength(4));
    });

    testWidgets('conserva el estado confirmado ante una lectura anterior', (
      tester,
    ) async {
      await _montar(tester, const ProfileScreen());
      final perfilAnterior = Completer<http.Response>();
      backend.rutas['GET /auth/me'] = (_) => perfilAnterior.future;
      final lecturaAnterior = auth.refrescarPerfil();
      await tester.pump();
      backend.rutas['POST /auth/google/vincular'] = (_) {
        perfilGoogle(true);
        return http.Response('', 204);
      };

      await _abrirDialogoGoogle(tester);
      await _confirmarGoogle(tester);
      expect(find.text('Vinculada'), findsOneWidget);
      perfilAnterior.complete(
        respuesta({...usuarioJson(), 'googleVinculado': false}),
      );
      await lecturaAnterior;
      await tester.pumpAndSettle();

      expect(find.text('Vinculada'), findsOneWidget);
      expect(auth.usuario?.googleVinculado, isTrue);
    });

    testWidgets(
      'cancelar el selector conserva el estado sin enviar la vinculación',
      (tester) async {
        simularGoogle(obtenerToken: () async => null);
        await _montar(tester, const ProfileScreen());
        await _abrirDialogoGoogle(tester);
        await _confirmarGoogle(tester);
        expect(find.text('No vinculada'), findsOneWidget);
        expect(backend.a('POST /auth/google/vincular'), isEmpty);
        expect(backend.a('GET /auth/me'), hasLength(1));
        expect(auth.isAuthenticated, isTrue);
      },
    );

    for (final (codigo, estado, mensaje) in [
      ('CONFIRMACION_LOCAL_RECHAZADA', 403, 'Revisa tu contraseña actual'),
      (
        'SESION_TRADICIONAL_REQUERIDA',
        403,
        'correo y contraseña para vincular',
      ),
      ('ACCESO_GOOGLE_NO_HABILITADO', 403, 'mismo correo verificado'),
      ('GOOGLE_VINCULO_EN_CONFLICTO', 409, 'Revisa la cuenta seleccionada'),
      ('GOOGLE_TOKEN_EXPIRADO', 401, 'Vuelve a autenticarte con Google'),
      ('GOOGLE_TOKEN_REVOCADO', 401, 'ya no es válida'),
      (
        'GOOGLE_SIGN_IN_DESHABILITADO',
        503,
        'acceso con Google no está disponible',
      ),
      (
        'AUTENTICACION_NO_DISPONIBLE',
        503,
        'no está disponible en este momento',
      ),
      ('DEMASIADOS_INTENTOS', 429, 'Demasiados intentos'),
    ]) {
      testWidgets('$codigo informa el fallo y mantiene el perfil', (
        tester,
      ) async {
        backend.rutas['POST /auth/google/vincular'] = (_) =>
            errorBackend(estado, 'Diagnóstico interno simulado', code: codigo);
        await _montar(tester, const ProfileScreen());
        await _abrirDialogoGoogle(tester);
        await _confirmarGoogle(tester);
        expect(find.textContaining(mensaje), findsOneWidget);
        expect(find.textContaining('Diagnóstico interno'), findsNothing);
        expect(find.text('No vinculada'), findsOneWidget);
        expect(auth.isAuthenticated, isTrue);
        expect(backend.a('GET /auth/me'), hasLength(1));
      });
    }

    testWidgets(
      'desvincular con contraseña incorrecta conserva el vínculo y el JWT',
      (tester) async {
        perfilGoogle(true);
        backend.rutas['POST /auth/google/desvincular'] = (_) => errorBackend(
          403,
          'Confirmación rechazada',
          code: 'CONFIRMACION_LOCAL_RECHAZADA',
        );
        await _montar(tester, const ProfileScreen());
        await _abrirDialogoGoogle(tester, desvincular: true);
        expect(
          find.textContaining('tendrás que iniciar sesión nuevamente'),
          findsOneWidget,
        );
        await _confirmarGoogle(tester, desvincular: true);
        expect(
          find.textContaining('Revisa tu contraseña actual'),
          findsOneWidget,
        );
        expect(find.text('Vinculada'), findsOneWidget);
        expect(await TokenStorage.instance.read(), 'token-de-prueba');
        expect(auth.isAuthenticated, isTrue);
      },
    );

    for (final (rol, pantalla) in perfiles) {
      testWidgets(
        '$rol desvincula, vuelve al login y puede entrar con su contraseña',
        (tester) async {
          final eventos = EventosFalsos()..instalar();
          addTearDown(eventos.cerrar);
          final gestor = SessionManager.instance..start();
          perfilGoogle(true, rol: rol);
          final esCliente = rol == 'Cliente';
          final token = esCliente ? 'token-de-prueba' : 'jwt-google-de-prueba';
          if (!esCliente) {
            backend.rutas['POST /auth/google'] = (_) =>
                respuesta({'token': token, 'usuario': usuarioJson(rol: rol)});
            await auth.loginConGoogle();
          }
          final efectivo = auth.rol;
          backend.rutas['POST /auth/google/desvincular'] = (_) =>
              http.Response('', 204);
          await _montar(tester, pantalla, gestor: gestor);
          await _abrirDialogoGoogle(tester, desvincular: true);
          if (esCliente) await _capturarPerfil(tester, 'dialogo-desvincular');
          await _confirmarGoogle(tester, desvincular: true);

          expect(find.byType(LoginScreen), findsOneWidget);
          expect(
            find.text(
              'Desvinculaste tu cuenta de Google. Inicia sesión nuevamente.',
            ),
            findsOneWidget,
          );
          expect(
            tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor,
            TipoMensaje.exito.color,
          );
          expect(await TokenStorage.instance.read(), isNull);
          expect(auth.isAuthenticated, isFalse);
          final solicitud = backend.a('POST /auth/google/desvincular').single;
          expect(solicitud.headers['authorization'], 'Bearer $token');
          expect(backend.cuerpo(solicitud), {'contrasena': 'Clave de prueba'});

          final gestorMensajes = gestor.messengerKey.currentState!;
          gestorMensajes.clearSnackBars();
          backend.rutas['POST /auth/google'] = (_) => errorBackend(
            403,
            'El acceso con Google no está habilitado para esta identidad.',
            code: 'ACCESO_GOOGLE_NO_HABILITADO',
          );
          final google = find.text('Continuar con Google');
          await tester.ensureVisible(google);
          await tester.tap(google);
          await tester.pumpAndSettle();
          expect(
            find.textContaining('Esta cuenta no tiene acceso con Google'),
            findsOneWidget,
          );
          expect(auth.isAuthenticated, isFalse);
          expect(await TokenStorage.instance.read(), isNull);

          backend.loginComo(rol);
          final campos = find.byType(TextFormField);
          await tester.enterText(campos.at(0), 'ana@correo.com');
          await tester.enterText(campos.at(1), 'Clave1234');
          final tradicional = find.text('Iniciar sesión');
          await tester.ensureVisible(tradicional);
          await tester.tap(tradicional);
          await tester.pumpAndSettle();
          expect(find.byType(LoginScreen), findsNothing);
          expect(auth.rol, efectivo);
          expect(await TokenStorage.instance.read(), 'token-de-prueba');
          await auth.logout();
          await tester.pump();
        },
      );
    }
  });
}
