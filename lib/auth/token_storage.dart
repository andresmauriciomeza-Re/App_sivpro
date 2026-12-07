import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Guarda el JWT en almacenamiento seguro y serializa las transiciones.
class TokenStorage {
  TokenStorage._();

  static final TokenStorage instance = TokenStorage._();

  static const _clave = 'sivpro_access_token';
  static const _checkout = 'sivpro_checkout_pendiente';
  static const _bloqueo = 'sivpro_bloquear_restauracion';
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  Future<void>? _pendiente;

  Future<T> _serializar<T>(Future<T> Function() operacion) {
    final anterior = _pendiente;
    final siguiente = anterior == null
        ? operacion()
        : anterior.then((_) => operacion());
    late final Future<void> fin;
    void liberar() {
      if (identical(_pendiente, fin)) _pendiente = null;
    }

    fin = siguiente.then<void>(
      (_) => liberar(),
      onError: (Object _) => liberar(),
    );
    _pendiente = fin;
    return siguiente;
  }

  Future<String?> read() => _serializar(() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_bloqueo) == true) {
      try {
        await _borrar();
      } catch (_) {
        // Se conserva el bloqueo para el siguiente arranque.
      }
      return null;
    }
    return _storage.read(key: _clave);
  });

  Future<void> write(String token) => _serializar(() async {
    try {
      await _marcarBloqueo(true);
      await _storage.delete(key: _checkout);
      await _storage.write(key: _clave, value: token);
      await _marcarBloqueo(false);
    } catch (_) {
      // Si la persistencia falla, se intenta retirar cualquier JWT previo.
      await _borrar();
      rethrow;
    }
  });

  Future<String?> leerCheckout() =>
      _serializar(() => _storage.read(key: _checkout));

  Future<void> guardarCheckout(String datos) =>
      _serializar(() => _storage.write(key: _checkout, value: datos));

  Future<void> borrarCheckout() =>
      _serializar(() => _storage.delete(key: _checkout));

  Future<void> delete() => _serializar(_borrar);

  Future<void> _borrar() async {
    try {
      await _marcarBloqueo(true);
    } catch (_) {
      // El borrado seguro todavía puede impedir que se restaure la sesión.
    }
    await _storage.delete(key: _clave);
    await _storage.delete(key: _checkout);
    await _marcarBloqueo(false);
  }

  Future<void> _marcarBloqueo(bool bloqueado) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_bloqueo, bloqueado)) {
      throw StateError('No se pudo guardar el estado de restauración.');
    }
  }
}
