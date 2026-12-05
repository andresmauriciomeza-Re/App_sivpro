import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sivpro_app/admin/screens/admin_dashboard_screen.dart';
import 'package:sivpro_app/admin/screens/purchases_screen.dart'
    show ModulesMenuScreen;
import 'package:sivpro_app/auth/auth_service.dart';
import 'package:sivpro_app/auth/forgot_password_screen.dart';
import 'package:sivpro_app/auth/login_screen.dart';
import 'package:sivpro_app/auth/register_screen.dart';
import 'package:sivpro_app/auth/session_manager.dart';
import 'package:sivpro_app/auth/token_storage.dart';
import 'package:sivpro_app/client/screens/home_screen.dart';
import 'package:sivpro_app/client/services/cart_service.dart';
import 'package:sivpro_app/client/services/limpieza_sesion_cliente.dart';
import 'package:sivpro_app/client/services/pedidos_repository.dart';
import 'package:sivpro_app/config/api_config.dart';
import 'package:sivpro_app/network/api_exception.dart';
import 'package:sivpro_app/shared/client_notification_service.dart';
import 'package:sivpro_app/shared/mensaje_app.dart';
import 'package:sivpro_app/shared/pending_sales_service.dart';
import 'package:sivpro_app/shared/tiempo_real.dart';
import 'package:sivpro_app/shared/validators.dart';

import 'support/backend_falso.dart';
import 'support/pedidos_falsos.dart';

const _verVentas = {
  'modulo': 'Ventas',
  'nombre': 'Ventas',
  'privilegios': ['Ver'],
};

const _reenvioOk =
    'Si tu cuenta está pendiente, te enviamos un nuevo correo de confirmación.';

const _identidadGooglePrueba = 'id-de-firebase-simulado';

String _jwtDePrueba({String? origen}) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'sub': 7, 'origen': ?origen})))
      .replaceAll('=', '');
  return 'cabecera.$payload.firma-simulada';
}

TypeMatcher<ApiException> _errorGoogle([String? codigo]) =>
    isA<ApiException>().having((error) => error.code, 'código', codigo);

Future<void> _llenarEstadoCliente(BackendFalso backend) async {
  CartService.instance.addItem(
    CartItem(
      id: 'p1',
      nombre: 'Pizza Cañon',
      imagen: '',
      tamanoNombre: 'Mediana',
      precioBase: 30000,
      adiciones: const [],
    ),
  );
  backend.rutas['GET /ventas/mias'] = (_) =>
      respuesta([ventaFila(estado: 'Por entregar')]);
  final [pedido] = await PedidosRepository.instance.listar(recargar: true);
  ClientNotificationService.instance
    ..lastReadyOrder.value = pedido
    ..unreadCount.value = 1;
}

void _esperarEstadoClienteVacio() {
  expect(CartService.instance.items, isEmpty);
  expect(PedidosRepository.instance.pedidos, isNull);
  expect(ClientNotificationService.instance.unreadCount.value, 0);
  expect(ClientNotificationService.instance.lastReadyOrder.value, isNull);
}

Future<void> _montarLogin(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
}

/// Los SnackBar se encolan: se cierran antes de esperar el siguiente.
Future<void> _cerrarAvisos(WidgetTester tester) async {
  tester
      .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
      .clearSnackBars();
  await tester.pumpAndSettle();
}

Future<void> _intentarLogin(WidgetTester tester, String correo) async {
  await _cerrarAvisos(tester);
  await tester.enterText(find.byType(TextFormField).at(0), correo);
  await tester.enterText(find.byType(TextFormField).at(1), 'Clave1234');
  await tester.tap(find.text('Iniciar sesión'));
  await tester.pump();
  await tester.pump();
}

void main() {
  late BackendFalso backend;

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    registrarLimpiezaCliente();
  });
  setUp(() => backend = BackendFalso());
  tearDown(() async => AuthService.instance.logout());

  group('validación del login', () {
    test('acepta hasta 255 caracteres y conserva los mensajes', () {
      expect(loginEmailValidator(''), 'Ingresa tu correo');
      expect(loginPasswordValidator(''), 'Ingresa tu contraseña');
      expect(loginEmailValidator('a' * 255), isNull);
      expect(loginPasswordValidator('a' * 255), isNull);
      expect(loginEmailValidator('a' * 256), isNotNull);
      expect(loginPasswordValidator('a' * 256), isNotNull);
    });
  });

  group('reenviar correo de confirmación desde el login', () {
    testWidgets('aparece solo tras un 403 y desaparece al editar el correo', (
      tester,
    ) async {
      backend.rutas['POST /auth/login'] = (_) =>
          errorBackend(401, 'Correo o contraseña incorrectos.');
      await _montarLogin(tester);
      await _intentarLogin(tester, 'ana@correo.com');
      expect(find.text('Reenviar correo de confirmación'), findsNothing);

      backend.rutas['POST /auth/login'] = (_) => errorBackend(
        403,
        'Tu cuenta aún no está activada. Revisa tu correo.',
      );
      await _intentarLogin(tester, 'ana@correo.com');
      expect(
        find.text('Tu cuenta aún no está activada. Revisa tu correo.'),
        findsOneWidget,
      );
      expect(find.text('Reenviar correo de confirmación'), findsOneWidget);

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'otra@correo.com',
      );
      await tester.pump();
      expect(find.text('Reenviar correo de confirmación'), findsNothing);
    });

    testWidgets('envía el correo escrito, muestra el mensaje y espera 60 s', (
      tester,
    ) async {
      backend.rutas['POST /auth/login'] = (_) => errorBackend(
        403,
        'Tu cuenta aún no está activada. Revisa tu correo.',
      );
      backend.rutas['POST /auth/verificacion/reenviar'] = (_) =>
          respuesta({'mensaje': _reenvioOk});
      await _montarLogin(tester);
      await _intentarLogin(tester, 'ana@correo.com');

      await _cerrarAvisos(tester);
      await tester.tap(find.text('Reenviar correo de confirmación'));
      await tester.pump();
      await tester.pump();
      final envios = backend.a('POST /auth/verificacion/reenviar');
      expect(envios, hasLength(1));
      expect(backend.cuerpo(envios.single), {'correo': 'ana@correo.com'});
      expect(find.text(_reenvioOk), findsOneWidget);
      expect(find.text('Reenviar en 60 s'), findsOneWidget);

      // Deshabilitado durante la espera: otro toque no envía nada.
      await tester.tap(find.text('Reenviar en 60 s'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Reenviar en 59 s'), findsOneWidget);
      expect(backend.a('POST /auth/verificacion/reenviar'), hasLength(1));

      await tester.pump(const Duration(seconds: 59));
      expect(find.text('Reenviar correo de confirmación'), findsOneWidget);
    });

    testWidgets('un 429 muestra el mensaje del backend y también espera', (
      tester,
    ) async {
      const limite =
          'Espera un momento antes de pedir otro correo de confirmación.';
      backend.rutas['POST /auth/login'] = (_) => errorBackend(
        403,
        'Tu cuenta aún no está activada. Revisa tu correo.',
      );
      backend.rutas['POST /auth/verificacion/reenviar'] = (_) =>
          errorBackend(429, limite);
      await _montarLogin(tester);
      await _intentarLogin(tester, 'ana@correo.com');

      await _cerrarAvisos(tester);
      await tester.tap(find.text('Reenviar correo de confirmación'));
      await tester.pump();
      await tester.pump();
      expect(find.text(limite), findsOneWidget);
      expect(find.text('Reenviar en 60 s'), findsOneWidget);
      await tester.pump(const Duration(seconds: 60));
    });
  });

  group('el estado del cliente se limpia al terminar la sesión', () {
    test('al cerrar sesión', () async {
      backend.loginComo('Cliente');
      await AuthService.instance.login('ana@correo.com', 'Clave1234');
      await _llenarEstadoCliente(backend);
      await AuthService.instance.logout();
      _esperarEstadoClienteVacio();
    });

    for (final codigo in ApiException.sessionCodes) {
      test('al invalidarse la sesión ($codigo)', () async {
        backend.loginComo('Cliente');
        await AuthService.instance.login('ana@correo.com', 'Clave1234');
        await _llenarEstadoCliente(backend);
        backend.rutas['GET /auth/me'] = (_) =>
            errorBackend(401, 'Sesión no válida.', code: codigo);
        await expectLater(
          AuthService.instance.refrescarPerfil(),
          throwsA(isA<ApiException>()),
        );
        expect(AuthService.instance.isAuthenticated, isFalse);
        _esperarEstadoClienteVacio();
      });
    }

    test('al iniciar otra sesión', () async {
      await _llenarEstadoCliente(backend);
      backend.loginComo('Cliente');
      await AuthService.instance.login('ana@correo.com', 'Clave1234');
      _esperarEstadoClienteVacio();
    });
  });

  group('tiempo real', () {
    testWidgets(
      'refresca al reconectar tras una caída y al volver al primer plano',
      (tester) async {
        final conexiones = List.generate(
          3,
          (_) => StreamController<List<int>>.broadcast(),
        );
        var intentos = 0;
        final servicio = TiempoReal(
          crearCliente: () => MockClient.streaming(
            (_, _) async =>
                http.StreamedResponse(conexiones[intentos++].stream, 200),
          ),
        );
        final avisos = <CambioTiempoReal>[];
        final suscripcion = servicio.cambios.listen(avisos.add);
        addTearDown(() {
          servicio.cerrarSesion();
          unawaited(suscripcion.cancel());
          for (final conexion in conexiones) {
            unawaited(conexion.close());
          }
        });

        servicio.iniciarSesion();
        await tester.pump();
        conexiones[0].add(utf8.encode('event: conectado\n\n'));
        await tester.pump();
        expect(avisos, hasLength(1));

        unawaited(conexiones[0].close());
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        expect(intentos, 2);
        expect(avisos, hasLength(1));
        conexiones[1].add(utf8.encode('event: conectado\n\n'));
        await tester.pump();
        expect(avisos, hasLength(2));

        servicio.didChangeAppLifecycleState(AppLifecycleState.paused);
        expect(conexiones[1].hasListener, isFalse);
        servicio.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await tester.pump();
        expect(intentos, 3);
        conexiones[2].add(utf8.encode('event: conectado\n\n'));
        await tester.pump();
        expect(avisos, hasLength(3));
        expect(
          avisos.every((aviso) => aviso.recurso == null && aviso.id == null),
          isTrue,
        );
        servicio.cerrarSesion();
      },
    );

    testWidgets('sale del segundo plano y se detiene si recibe 401', (
      tester,
    ) async {
      var conexiones = 0;
      final servicio = TiempoReal(
        crearCliente: () => MockClient.streaming((request, _) async {
          expect(request.url.path, endsWith('/api/eventos'));
          expect(request.headers['Accept'], 'text/event-stream');
          expect(request.headers['Authorization'], 'Bearer token-de-prueba');
          conexiones++;
          return http.StreamedResponse(
            const Stream.empty(),
            conexiones == 1 ? 503 : 401,
          );
        }),
      );
      backend.loginComo('Cliente');
      await AuthService.instance.login('ana@correo.com', 'Clave1234');
      servicio.iniciarSesion();
      await tester.pump();
      expect(conexiones, 1);

      servicio.didChangeAppLifecycleState(AppLifecycleState.paused);
      await tester.pump(const Duration(minutes: 1));
      expect(conexiones, 1);
      servicio.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump();
      expect(conexiones, 2);
      expect(AuthService.instance.isAuthenticated, isFalse);

      await tester.pump(const Duration(minutes: 1));
      expect(conexiones, 2);
    });
    test('separa eventos partidos, datos multilínea y latidos', () async {
      final bytes = utf8.encode(
        'event: conectado\r\n\r\n: ping\r\n\r\n'
        'event: cambio\r\ndata: {"recurso":"ventas",\r\n'
        'data: "id":"81","texto":"café"}\r\n\r\n',
      );
      final eventos = await TiempoReal.separarEventos(
        Stream.fromIterable([
          for (final b in bytes) [b],
        ]),
      ).toList();
      expect(eventos, [
        (evento: 'conectado', datos: ''),
        (
          evento: 'cambio',
          datos: '{"recurso":"ventas",\n"id":"81","texto":"café"}',
        ),
      ]);
    });

    testWidgets(
      'reintenta con esperas crecientes y emite respaldo a los 30 s',
      (tester) async {
        var intentos = 0;
        final servicio = TiempoReal(
          crearCliente: () => MockClient.streaming((_, _) async {
            intentos++;
            return http.StreamedResponse(const Stream.empty(), 503);
          }),
        );
        final avisos = <CambioTiempoReal>[];
        final suscripcion = servicio.cambios.listen(avisos.add);
        servicio.iniciarSesion();
        await tester.pump();
        expect(intentos, 1);
        for (final demora in [2, 4, 8, 16, 30]) {
          final anterior = intentos;
          await tester.pump(Duration(milliseconds: demora * 1000 - 1));
          expect(intentos, anterior);
          await tester.pump(const Duration(milliseconds: 1));
          expect(intentos, anterior + 1);
        }
        expect(avisos.map((c) => c.recurso), [null, null]);
        servicio.cerrarSesion();
        await tester.pump(const Duration(minutes: 1));
        expect(intentos, 6);
        expect(avisos, hasLength(2));
        unawaited(suscripcion.cancel());
      },
    );
  });

  group('servicios compartidos según el rol', () {
    late EventosFalsos eventos;

    setUp(() {
      eventos = EventosFalsos()..instalar();
    });
    tearDown(() => eventos.cerrar());
    Future<void> iniciar(
      WidgetTester tester,
      String rol, {
      List<Map<String, dynamic>> permisos = const [],
    }) async {
      SessionManager.instance.start();
      PendingSalesService.instance.start();
      backend.loginComo(rol, permisos: permisos);
      backend.rutas['GET /ventas'] = (_) => respuesta(<Object>[]);
      await AuthService.instance.login('ana@correo.com', 'Clave1234');
      await tester.pump();
    }

    testWidgets(
      'sesion-cerrada limpia la sesión, muestra el login y no reconecta',
      (tester) async {
        await iniciar(tester, 'Cliente');
        await _llenarEstadoCliente(backend);
        final sesiones = SessionManager.instance;
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: sesiones.navigatorKey,
            scaffoldMessengerKey: sesiones.messengerKey,
            home: const Scaffold(body: Text('Sesión activa')),
          ),
        );
        expect(eventos.tieneConexion, isTrue);

        eventos.enviar('event: sesion-cerrada\n\n');
        await tester.pumpAndSettle();

        expect(eventos.tieneConexion, isFalse);
        expect(AuthService.instance.isAuthenticated, isFalse);
        _esperarEstadoClienteVacio();
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(
          find.text('Tu sesión terminó. Inicia sesión de nuevo.'),
          findsOneWidget,
        );
        expect(
          tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor,
          TipoMensaje.error.color,
        );

        await tester.pump(const Duration(minutes: 1));
        TiempoReal.instance.didChangeAppLifecycleState(
          AppLifecycleState.paused,
        );
        TiempoReal.instance.didChangeAppLifecycleState(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(eventos.tieneConexion, isFalse);
      },
    );

    testWidgets('Cliente: sin cierre por inactividad ni consulta de ventas', (
      tester,
    ) async {
      await iniciar(tester, 'Cliente');
      expect(eventos.tieneConexion, isTrue);
      await _llenarEstadoCliente(backend);
      await tester.pump(
        ApiConfig.inactivityTimeout + const Duration(minutes: 5),
      );
      expect(AuthService.instance.isAuthenticated, isTrue);
      expect(backend.a('GET /ventas'), isEmpty);
      expect(CartService.instance.items, isNotEmpty);
      await AuthService.instance.logout();
      await tester.pump();
      expect(eventos.tieneConexion, isFalse);
    });

    for (final rol in ['Administrador', 'Empleado']) {
      testWidgets('$rol: consulta ventas y se cierra por inactividad', (
        tester,
      ) async {
        await iniciar(tester, rol, permisos: const [_verVentas]);
        expect(backend.a('GET /ventas'), isNotEmpty);
        await _llenarEstadoCliente(backend);
        await tester.pump(const Duration(minutes: 1));
        backend.rutas['GET /auth/me'] = (_) =>
            respuesta(usuarioJson(rol: rol, permisos: const [_verVentas]));
        await AuthService.instance.refrescarPerfil();
        await tester.pump(
          ApiConfig.inactivityTimeout - const Duration(minutes: 1),
        );
        await tester.pump();
        expect(AuthService.instance.isAuthenticated, isFalse);
        expect(eventos.tieneConexion, isFalse);
        _esperarEstadoClienteVacio();
      });
    }
  });

  group('inicio de sesión y vinculación con Google', () {
    late AuthService auth;
    final jwtGoogle = _jwtDePrueba(origen: 'google');
    late EventosFalsos eventos;

    void simularIdentidad({
      Future<void> Function()? inicializar,
      Future<String?> Function()? obtenerToken,
      bool habilitado = true,
    }) {
      auth.configurarGoogleParaPruebas(
        habilitado: habilitado,
        inicializar: inicializar ?? () async {},
        obtenerToken: obtenerToken ?? () async => _identidadGooglePrueba,
      );
    }

    void responderCanje({String? token, Map<String, dynamic>? usuario}) {
      backend.rutas['POST /auth/google'] = (_) => respuesta({
        'token': token ?? jwtGoogle,
        'usuario': usuario ?? usuarioJson(),
      });
    }

    setUp(() {
      auth = AuthService.instance;
      eventos = EventosFalsos()..instalar();
      simularIdentidad();
      responderCanje();
      backend.rutas['GET /auth/me'] = (_) => respuesta(usuarioJson());
    });

    tearDown(() async {
      auth.configurarGoogleParaPruebas();
      await auth.logout();
      await eventos.cerrar();
    });

    test(
      'valida el perfil con el JWT nuevo antes de publicar la sesión',
      () async {
        backend.rutas['GET /auth/me'] = (_) async {
          expect(auth.isAuthenticated, isFalse);
          expect(await TokenStorage.instance.read(), isNull);
          return respuesta(
            usuarioJson(rol: 'Empleado', permisos: [_verVentas]),
          );
        };

        final perfil = await auth.loginConGoogle();

        final canje = backend.a('POST /auth/google').single;
        expect(
          canje.headers['authorization'],
          'Bearer $_identidadGooglePrueba',
        );
        expect(canje.headers['accept'], 'application/json');
        expect(canje.headers['content-type'], isNull);
        expect(canje.body, isEmpty);
        final consulta = backend.a('GET /auth/me').single;
        expect(consulta.headers['authorization'], 'Bearer $jwtGoogle');
        expect(consulta.body, isEmpty);
        expect(perfil?.userRole, UserRole.empleado);
        expect(auth.puedeVer('Ventas', 'Ventas'), isTrue);
        expect(await TokenStorage.instance.read(), jwtGoogle);
      },
    );

    test('restaura el JWT guardado y reconoce el origen Google', () async {
      await auth.loginConGoogle();
      final tokenGuardado = await TokenStorage.instance.read();
      await auth.logout();
      await TokenStorage.instance.write(tokenGuardado!);

      expect(await auth.restoreSession(), isTrue);
      expect(auth.rol, UserRole.cliente);
      expect(
        backend.a('GET /auth/me').last.headers['authorization'],
        'Bearer $jwtGoogle',
      );
      await expectLater(
        auth.vincularGoogle('Clave de prueba'),
        throwsA(_errorGoogle('SESION_TRADICIONAL_REQUERIDA')),
      );
      expect(backend.a('POST /auth/google/vincular'), isEmpty);
    });

    test('rechaza el JWT vacío y omite la consulta del perfil', () async {
      responderCanje(token: '   ');

      await expectLater(auth.loginConGoogle(), throwsA(_errorGoogle()));
      expect(backend.a('GET /auth/me'), isEmpty);
      expect(auth.isAuthenticated, isFalse);
      expect(await TokenStorage.instance.read(), isNull);
    });

    test('un JWT nuevo inválido no sustituye una sesión vigente', () async {
      backend.loginComo('Cliente');
      await auth.login('cliente@correo.com', 'Clave de prueba');
      backend.rutas['GET /auth/me'] = (_) =>
          errorBackend(401, 'JWT inválido', code: 'TOKEN_INVALIDO');

      await expectLater(
        auth.loginConGoogle(),
        throwsA(_errorGoogle('TOKEN_INVALIDO')),
      );
      expect(auth.isAuthenticated, isTrue);
      expect(await TokenStorage.instance.read(), 'token-de-prueba');
    });

    for (final (caso, perfil) in <(String, Object)>[
      ('estructura inesperada', <Object>[]),
      ('campos de identidad ausentes', <String, dynamic>{'rol': 'Cliente'}),
      ('usuario distinto', {...usuarioJson(), 'id': 8}),
      ('rol no reconocido', usuarioJson(rol: 'Invitado')),
    ]) {
      test('rechaza el perfil con $caso', () async {
        backend.rutas['GET /auth/me'] = (_) => respuesta(perfil);

        await expectLater(auth.loginConGoogle(), throwsA(_errorGoogle()));
        expect(auth.isAuthenticated, isFalse);
        expect(await TokenStorage.instance.read(), isNull);
      });
    }

    for (final (caso, estado, codigo) in [
      ('cuenta sin vincular', 403, 'ACCESO_GOOGLE_NO_HABILITADO'),
      ('cuenta inactiva', 403, 'ACCESO_GOOGLE_NO_HABILITADO'),
      ('Google deshabilitado', 503, 'GOOGLE_SIGN_IN_DESHABILITADO'),
      ('Firebase no disponible', 503, 'FIREBASE_NO_DISPONIBLE'),
      ('autenticación no disponible', 503, 'AUTENTICACION_NO_DISPONIBLE'),
      ('demasiados intentos', 429, 'DEMASIADOS_INTENTOS'),
    ]) {
      test('canje rechazado por $caso', () async {
        backend.rutas['POST /auth/google'] = (_) =>
            errorBackend(estado, 'Diagnóstico de prueba', code: codigo);

        await expectLater(
          auth.loginConGoogle(),
          throwsA(
            _errorGoogle(codigo).having(
              (error) => error.message,
              'mensaje',
              isNot(contains('Diagnóstico de prueba')),
            ),
          ),
        );
        expect(backend.a('GET /auth/me'), isEmpty);
        expect(await TokenStorage.instance.read(), isNull);
      });
    }

    for (final codigo in [
      'GOOGLE_TOKEN_INVALIDO',
      'GOOGLE_TOKEN_EXPIRADO',
      'GOOGLE_TOKEN_REVOCADO',
    ]) {
      test(
        'un 401 de Firebase conserva una sesión vigente ($codigo)',
        () async {
          backend.loginComo('Cliente');
          await auth.login('cliente@correo.com', 'Clave de prueba');
          backend.rutas['POST /auth/google'] = (_) =>
              errorBackend(401, 'Credencial rechazada', code: codigo);

          await expectLater(
            auth.loginConGoogle(),
            throwsA(_errorGoogle(codigo)),
          );
          expect(auth.isAuthenticated, isTrue);
          expect(await TokenStorage.instance.read(), 'token-de-prueba');
        },
      );
    }

    test('respeta la cancelación de la selección sin enviar HTTP', () async {
      simularIdentidad(
        obtenerToken: () async => throw const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
        ),
      );

      expect(await auth.loginConGoogle(), isNull);
      expect(backend.peticiones, isEmpty);
      expect(auth.isAuthenticated, isFalse);
    });

    test('la configuración deshabilitada evita iniciar el selector', () async {
      simularIdentidad(
        habilitado: false,
        inicializar: () async => fail('El SDK no debe inicializarse'),
      );

      await expectLater(
        auth.loginConGoogle(),
        throwsA(_errorGoogle('GOOGLE_SIGN_IN_DESHABILITADO')),
      );
      expect(backend.peticiones, isEmpty);
    });

    test('puede reinicializar Google después de un intento fallido', () async {
      var inicializaciones = 0;
      simularIdentidad(
        inicializar: () async {
          if (++inicializaciones == 1) {
            throw const GoogleSignInException(
              code: GoogleSignInExceptionCode.clientConfigurationError,
            );
          }
        },
      );

      await expectLater(auth.loginConGoogle(), throwsA(_errorGoogle()));
      expect(backend.peticiones, isEmpty);
      expect((await auth.loginConGoogle())?.userRole, UserRole.cliente);
      expect(inicializaciones, 2);
    });

    test(
      'un corte de red al validar el perfil deja la sesión sin consolidar',
      () async {
        backend.rutas['GET /auth/me'] = (_) =>
            throw http.ClientException('Corte de red simulado');

        await expectLater(auth.loginConGoogle(), throwsA(_errorGoogle()));
        expect(auth.isAuthenticated, isFalse);
        expect(await TokenStorage.instance.read(), isNull);
      },
    );

    test('vincula con el JWT tradicional y confirma con HTTP 204', () async {
      final token = _jwtDePrueba();
      await TokenStorage.instance.write(token);
      expect(await auth.restoreSession(), isTrue);
      backend.rutas['POST /auth/google/vincular'] = (_) =>
          http.Response('', 204);

      expect(await auth.vincularGoogle('Clave de prueba'), isTrue);
      final solicitud = backend.a('POST /auth/google/vincular').single;
      expect(solicitud.headers['authorization'], 'Bearer $token');
      expect(solicitud.headers['content-type'], startsWith('application/json'));
      expect(backend.cuerpo(solicitud), {
        'contrasena': 'Clave de prueba',
        'firebaseIdToken': _identidadGooglePrueba,
      });
      expect(backend.a('POST /auth/google'), isEmpty);
      expect(auth.isAuthenticated, isTrue);
      expect(await TokenStorage.instance.read(), token);
    });

    test(
      'conserva o invalida la sesión según el código del 401 al vincular',
      () async {
        backend.loginComo('Cliente');
        await auth.login('cliente@correo.com', 'Clave de prueba');
        backend.rutas['POST /auth/google/vincular'] = (_) => errorBackend(
          401,
          'Credencial vencida',
          code: 'GOOGLE_TOKEN_EXPIRADO',
        );

        await expectLater(
          auth.vincularGoogle('Clave de prueba'),
          throwsA(_errorGoogle('GOOGLE_TOKEN_EXPIRADO')),
        );
        expect(auth.isAuthenticated, isTrue);
        expect(await TokenStorage.instance.read(), 'token-de-prueba');

        backend.rutas['POST /auth/google/vincular'] = (_) =>
            errorBackend(401, 'Sesión invalidada', code: 'SESION_INVALIDADA');

        await expectLater(
          auth.vincularGoogle('Clave de prueba'),
          throwsA(_errorGoogle('SESION_INVALIDADA')),
        );
        expect(auth.isAuthenticated, isFalse);
        expect(await TokenStorage.instance.read(), isNull);
      },
    );

    for (final (rol, permisos, pantalla) in [
      (
        'Administrador',
        [
          {
            'modulo': 'Dashboard',
            'nombre': 'Dashboard',
            'privilegios': ['Ver'],
          },
        ],
        AdminDashboardScreen,
      ),
      ('Empleado', [_verVentas], ModulesMenuScreen),
      ('Cliente', <Map<String, dynamic>>[], HomeScreen),
    ]) {
      testWidgets('el botón navega según el perfil de $rol', (tester) async {
        backend.rutas['GET /auth/me'] = (_) =>
            respuesta(usuarioJson(rol: rol, permisos: permisos));
        await _montarLogin(tester);

        await tester.tap(find.text('Continuar con Google'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump(const Duration(milliseconds: 700));

        expect(find.byType(pantalla), findsOneWidget);
        expect(find.byType(LoginScreen), findsNothing);
        await auth.logout();
        await tester.pump();
      });
    }

    testWidgets(
      'mantiene el login activo mientras Google verifica la identidad',
      (tester) async {
        final seleccion = Completer<String?>();
        simularIdentidad(obtenerToken: () => seleccion.future);
        await _montarLogin(tester);

        await tester.tap(find.text('Continuar con Google'));
        await tester.pump();
        expect(find.text('Verificando con Google…'), findsOneWidget);
        await tester.tap(find.text('¿Olvidaste tu contraseña?'));
        await tester.tap(find.text('Regístrate aquí'));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(ForgotPasswordScreen), findsNothing);
        expect(find.byType(RegisterScreen), findsNothing);
        expect(find.byType(LoginScreen), findsOneWidget);

        seleccion.complete(null);
        await tester.pumpAndSettle();
        expect(find.text('Continuar con Google'), findsOneWidget);
        expect(backend.peticiones, isEmpty);
      },
    );

    testWidgets('desvincular con 204 borra el JWT y vuelve al login', (
      tester,
    ) async {
      final gestor = SessionManager.instance..start();
      await auth.loginConGoogle();
      backend.rutas['POST /auth/google/desvincular'] = (_) =>
          http.Response('', 204);
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: gestor.navigatorKey,
          scaffoldMessengerKey: gestor.messengerKey,
          home: const Scaffold(body: Text('Sesión activa')),
        ),
      );

      await auth.desvincularGoogle('Clave de prueba');
      await tester.pumpAndSettle();

      final solicitud = backend.a('POST /auth/google/desvincular').single;
      expect(solicitud.headers['authorization'], 'Bearer $jwtGoogle');
      expect(solicitud.headers['content-type'], startsWith('application/json'));
      expect(backend.cuerpo(solicitud), {'contrasena': 'Clave de prueba'});
      expect(auth.isAuthenticated, isFalse);
      expect(await TokenStorage.instance.read(), isNull);
      expect(find.byType(LoginScreen), findsOneWidget);
    });
  });
}
