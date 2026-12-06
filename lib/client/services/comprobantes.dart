import 'dart:typed_data' show BytesBuilder;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/foundation.dart';

import '../../network/api_client.dart';
import '../../network/api_exception.dart';

/// Archivo elegido por el cliente para el comprobante de pago.
class ArchivoComprobante {
  const ArchivoComprobante({required this.nombre, required this.bytes});

  final String nombre;
  final Uint8List bytes;
}

/// Comprobante ya subido a `POST /uploads`.
class ComprobanteSubido {
  const ComprobanteSubido({required this.url, required this.nombre});

  final String url;
  final String nombre;
}

/// Comprobantes de pago: validación local, selección y subida.
abstract final class Comprobantes {
  static const int maximoBytes = 5 * 1024 * 1024;

  static const String tipoInvalido =
      'Usa una imagen JPG, PNG o WEBP, o un PDF.';
  static const String muyGrande = 'El archivo supera el máximo de 5 MB.';
  static final _imagenes = <NetworkImage>{};

  static Uri? enlace(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri;
  }

  static ImageProvider imagen(String url) {
    final imagen = NetworkImage(url);
    _imagenes.add(imagen);
    return imagen;
  }

  static void limpiarCache() {
    for (final imagen in _imagenes) {
      PaintingBinding.instance.imageCache.evict(imagen);
    }
    _imagenes.clear();
  }

  /// Selector del archivo (galería o archivos); las pruebas lo reemplazan.
  /// null = el cliente cerró el selector sin elegir.
  @visibleForTesting
  static Future<ArchivoComprobante?> Function() elegir = _elegirArchivo;

  static Future<ArchivoComprobante?> _elegirArchivo() async {
    final resultado = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
      withData: false,
      withReadStream: true,
    );
    final archivo = resultado?.files.firstOrNull;
    if (archivo == null) return null;
    if (archivo.size > maximoBytes) throw const ApiException(muyGrande);
    final flujo = archivo.readStream;
    if (flujo == null) {
      throw const ApiException('No se pudo leer el comprobante.');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final bloque in flujo) {
      if (bloque.length > maximoBytes - bytes.length) {
        throw const ApiException(muyGrande);
      }
      bytes.add(bloque);
    }
    return ArchivoComprobante(nombre: archivo.name, bytes: bytes.takeBytes());
  }

  /// Identifica el formato por su firma. La estructura se comprueba al subir.
  static String? tipoDe(Uint8List bytes) {
    bool empieza(List<int> firma, [int desde = 0]) =>
        bytes.length >= desde + firma.length &&
        listEquals(bytes.sublist(desde, desde + firma.length), firma);
    if (empieza([0xFF, 0xD8, 0xFF])) return 'image/jpeg';
    if (empieza([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
      return 'image/png';
    }
    if (empieza('RIFF'.codeUnits) && empieza('WEBP'.codeUnits, 8)) {
      return 'image/webp';
    }
    if (empieza('%PDF-'.codeUnits)) return 'application/pdf';
    return null;
  }

  /// Error de validación local, o null si el archivo se puede subir.
  static String? validar(ArchivoComprobante archivo) =>
      _errorDe(archivo.bytes, tipoDe(archivo.bytes));

  static String? _errorDe(Uint8List bytes, String? tipo) {
    if (bytes.length > maximoBytes) return muyGrande;
    if (tipo == null) return tipoInvalido;

    final datos = ByteData.sublistView(bytes);
    bool contiene(List<int> firma, int desde) {
      var indice = bytes.indexOf(firma.first, desde);
      while (indice >= 0 && indice <= bytes.length - firma.length) {
        var parte = 1;
        while (parte < firma.length && bytes[indice + parte] == firma[parte]) {
          parte++;
        }
        if (parte == firma.length) return true;
        indice = bytes.indexOf(firma.first, indice + 1);
      }
      return false;
    }

    final valida = switch (tipo) {
      'application/pdf' =>
        RegExp(
              r'^%PDF-\d\.\d(?:\r\n?|\n)',
            ).hasMatch(String.fromCharCodes(bytes.take(16))) &&
            RegExp(r'startxref\s+\d+\s+%%EOF\s*$').hasMatch(
              String.fromCharCodes(
                bytes.skip(bytes.length > 1024 ? bytes.length - 1024 : 0),
              ),
            ),
      'image/jpeg' =>
        bytes.length > 12 &&
            contiene(const [0xff, 0xda], 3) &&
            datos.getUint16(bytes.length - 2) == 0xffd9,
      'image/png' =>
        bytes.length >= 57 &&
            datos.getUint32(8) == 13 &&
            String.fromCharCodes(bytes, 12, 16) == 'IHDR' &&
            datos.getUint32(16) > 0 &&
            datos.getUint32(20) > 0 &&
            contiene(const [73, 68, 65, 84], 33) &&
            datos.getUint32(bytes.length - 12) == 0 &&
            String.fromCharCodes(bytes, bytes.length - 8, bytes.length - 4) ==
                'IEND' &&
            datos.getUint32(bytes.length - 4) == 0xae426082,
      'image/webp' =>
        bytes.length >= 20 &&
            datos.getUint32(4, Endian.little) == bytes.length - 8 &&
            const {
              'VP8 ',
              'VP8L',
              'VP8X',
            }.contains(String.fromCharCodes(bytes, 12, 16)) &&
            datos.getUint32(16, Endian.little) > 0 &&
            datos.getUint32(16, Endian.little) <= bytes.length - 20,
      _ => false,
    };
    if (valida) return null;
    return tipo == 'application/pdf'
        ? 'El archivo no es un PDF válido.'
        : 'El contenido de la imagen no coincide con su tipo.';
  }

  /// Abre el selector, valida y sube el archivo. null si el cliente no eligió
  /// nada; [alSubir] avisa cuando empieza la subida. Los errores llegan como
  /// [ApiException] con el mensaje para el cliente.
  static Future<ComprobanteSubido?> elegirYSubir({
    required VoidCallback alSubir,
  }) async {
    final api = ApiClient.instance;
    final revision = api.revisionSesion;
    final ArchivoComprobante? archivo;
    try {
      archivo = await elegir();
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException('No se pudo abrir el selector de archivos.');
    }
    api.comprobarSesion(revision);
    if (archivo == null) return null;
    return subir(archivo, alSubir: alSubir);
  }

  /// Sube el comprobante (carpeta "comprobantes") y devuelve su URL. Los
  /// errores HTTP del backend llegan como [ApiException].
  static Future<ComprobanteSubido> subir(
    ArchivoComprobante archivo, {
    VoidCallback? alSubir,
  }) async {
    final tipo = tipoDe(archivo.bytes);
    final error = _errorDe(archivo.bytes, tipo);
    if (error != null) throw ApiException(error);
    alSubir?.call();
    final data = await ApiClient.instance.postMultipart(
      '/uploads',
      campos: const {'carpeta': 'comprobantes'},
      campoArchivo: 'archivo',
      bytes: archivo.bytes,
      nombreArchivo: archivo.nombre,
      tipoContenido: tipo!,
    );
    final url = data is Map<String, dynamic> ? data['url'] : null;
    if (url is! String || enlace(url) == null) {
      throw const ApiException('No se pudo subir el comprobante.');
    }
    return ComprobanteSubido(url: url, nombre: archivo.nombre);
  }
}
