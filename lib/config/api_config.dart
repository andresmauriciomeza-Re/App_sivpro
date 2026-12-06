import 'package:flutter/foundation.dart' show kDebugMode;

/// Configuración de conexión con el backend.
///
/// Por defecto se usa el backend de producción en Render. Para desarrollo
/// local, la URL se puede sobrescribir al ejecutar o compilar:
///
/// - Emulador:
///   `flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/api`
/// - Celular físico:
///   `flutter run --dart-define=API_BASE_URL=http://IP_DEL_PC:3000/api`
class ApiConfig {
  ApiConfig._();

  static const produccion = 'https://sivpro-backend.onrender.com/api';

  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: produccion,
  );

  static const encabezadoPiloto = String.fromEnvironment('SIVPRO_PILOT_HEADER');

  static const esPilotoLocal =
      encabezadoPiloto == 'personal-374' &&
      (baseUrl == 'http://127.0.0.1:3001/api' ||
          baseUrl == 'http://10.0.2.2:3001/api');

  /// Se activa explícitamente en las compilaciones contra el backend local.
  static const bool googleSignInEnabled = bool.fromEnvironment(
    'GOOGLE_SIGN_IN_ENABLED',
  );

  static const revocacionHabilitada =
      kDebugMode &&
      esPilotoLocal &&
      bool.fromEnvironment('SIVPRO_REVOCACION_HABILITADA');

  /// Render gratuito puede tardar casi un minuto en despertar.
  static const Duration timeout = Duration(seconds: 60);

  static const Duration inactivityTimeout = Duration(minutes: 15);
}
