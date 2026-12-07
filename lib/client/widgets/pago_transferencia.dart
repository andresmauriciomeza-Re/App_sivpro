import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../config/api_config.dart';
import '../../network/api_exception.dart';
import '../../shared/mensaje_app.dart';
import '../../theme/paleta_app.dart';
import '../services/comprobantes.dart';

const Color _splashRojo = Color(0xE6C32828);
const Color _fondoClaro = Color(0xFFFCF7F5);

typedef CuentaPago = ({
  String llave,
  String cuenta,
  String titular,
  Uri? qr,
  bool ejemplo,
});

/// Una opción se habilita al configurar todos sus datos oficiales.
abstract final class CuentasPago {
  static const List<String> metodos = ['Nequi', 'Bancolombia'];
  static const noDisponible = 'Transferencia no disponible por el momento.';

  @visibleForTesting
  static CuentaPago? Function(String)? cuentaParaPruebas;

  static List<String> get habilitados =>
      metodos.where((metodo) => cuenta(metodo) != null).toList(growable: false);

  static CuentaPago? cuenta(String metodo) {
    final paraPruebas = cuentaParaPruebas;
    if (paraPruebas != null) return paraPruebas(metodo);
    if (kDebugMode &&
        ApiConfig.esPilotoLocal &&
        const bool.fromEnvironment('SIVPRO_BREB_EJEMPLOS')) {
      return cuentaEjemplo(metodo);
    }
    final (llave, cuenta, titular, url) = switch (metodo) {
      'Nequi' => (
        const String.fromEnvironment('SIVPRO_NEQUI_LLAVE'),
        const String.fromEnvironment('SIVPRO_NEQUI_CUENTA'),
        const String.fromEnvironment('SIVPRO_NEQUI_TITULAR'),
        const String.fromEnvironment('SIVPRO_NEQUI_QR_HTTPS'),
      ),
      'Bancolombia' => (
        const String.fromEnvironment('SIVPRO_BANCOLOMBIA_LLAVE'),
        const String.fromEnvironment('SIVPRO_BANCOLOMBIA_CUENTA'),
        const String.fromEnvironment('SIVPRO_BANCOLOMBIA_TITULAR'),
        const String.fromEnvironment('SIVPRO_BANCOLOMBIA_QR_HTTPS'),
      ),
      _ => ('', '', '', ''),
    };
    final qr = Uri.tryParse(url);
    if (llave.isEmpty ||
        llave != llave.trim() ||
        !RegExp(r'^[^\x00-\x1f\x7f]+$').hasMatch(llave) ||
        _esLlaveDeEjemplo(llave) ||
        qr == null ||
        qr.scheme != 'https' ||
        qr.host.isEmpty ||
        qr.userInfo.isNotEmpty) {
      return null;
    }
    return (
      llave: llave,
      cuenta: cuenta.trim(),
      titular: titular.trim(),
      qr: qr,
      ejemplo: false,
    );
  }

  static bool _esLlaveDeEjemplo(String llave) {
    final compacta = llave.replaceAll(RegExp(r'[ -]'), '');
    return const {
      '3105551234',
      '900123456789',
      '00000000000',
      '3000000000',
    }.contains(compacta);
  }

  /// Datos de TransferPaymentStep.tsx, exclusivos de pruebas y del piloto.
  @visibleForTesting
  static CuentaPago? cuentaEjemplo(String metodo) => switch (metodo) {
    'Nequi' => (
      llave: '310 555 1234',
      cuenta: 'Número Nequi: 310 555 1234',
      titular: 'La Sirena Pizza',
      qr: null,
      ejemplo: true,
    ),
    'Bancolombia' => (
      llave: '900 123 456 789',
      cuenta: 'Cuenta de Ahorros: 690-1234567-89 · NIT: 900.123.456-7',
      titular: 'La Sirena Pizza SAS',
      qr: null,
      ejemplo: true,
    ),
    _ => null,
  };
}

/// Tarjeta blanca (o de la paleta oscura) de los pasos de pago.
class TarjetaPago extends StatelessWidget {
  const TarjetaPago({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.pal.tarjeta(Colors.white),
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    );
  }
}

/// Número de cuenta y QR del método elegido.
class TarjetaCuentaDestino extends StatelessWidget {
  const TarjetaCuentaDestino({super.key, required this.metodo});

  final String metodo;

  Future<void> _copiar(BuildContext context, String llave) async {
    try {
      await Clipboard.setData(ClipboardData(text: llave));
    } on PlatformException {
      if (context.mounted) {
        ScaffoldMessenger.of(context).mostrarMensaje(
          'No se pudo copiar la llave Bre-B.',
          tipo: TipoMensaje.error,
          sobreBarraPanel: false,
        );
      }
      return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).mostrarMensaje(
      'Llave Bre-B copiada.',
      tipo: TipoMensaje.exito,
      sobreBarraPanel: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cuenta = CuentasPago.cuenta(metodo);
    if (cuenta == null) {
      return const TarjetaPago(child: Text(CuentasPago.noDisponible));
    }
    final qr = cuenta.qr;
    final pal = context.pal;
    return TarjetaPago(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Llave Bre-B',
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: pal.texto(Colors.black87),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: pal.campo(_fondoClaro),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    cuenta.llave,
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      letterSpacing: 1,
                      color: pal.texto(Colors.black),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Copiar llave Bre-B',
                  onPressed: () => _copiar(context, cuenta.llave),
                  icon: Icon(
                    Icons.copy,
                    size: 18,
                    color: pal.atenuado(Colors.black45),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          if (cuenta.ejemplo)
            const Text('Datos de prueba. No hagas transferencias.'),
          if (cuenta.cuenta.isNotEmpty) Text(cuenta.cuenta),
          if (cuenta.titular.isNotEmpty) Text(cuenta.titular),
          if (qr != null) ...[
            const SizedBox(height: 18),
            Text(
              'O escanea el código QR',
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: pal.texto(Colors.black87),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 180,
                height: 180,
                clipBehavior: Clip.antiAlias,
                // En oscuro el QR queda sobre blanco para escanearlo.
                decoration: BoxDecoration(
                  color: pal.oscuro ? Colors.white : _fondoClaro,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.black.withValues(alpha: 0.08),
                  ),
                ),
                child: Image.network(
                  qr.toString(),
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) =>
                      const Center(child: Text('QR no disponible.')),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Vista y exportación explícita de un comprobante obtenido con la sesión.
class VistaComprobantePrivado extends StatefulWidget {
  const VistaComprobantePrivado({
    super.key,
    required this.referencia,
    this.altoMaximo = 224,
    this.etiquetaPdf = 'Abrir comprobante (PDF)',
  });
  final String referencia;
  final double altoMaximo;
  final String etiquetaPdf;

  @override
  State<VistaComprobantePrivado> createState() =>
      _VistaComprobantePrivadoState();
}

class _VistaComprobantePrivadoState extends State<VistaComprobantePrivado> {
  Future<ComprobantePrivado>? _carga;
  MemoryImage? _imagen;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    Comprobantes.cambios.addListener(_retirar);
    _carga = _cargar();
  }

  @override
  void didUpdateWidget(VistaComprobantePrivado anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.referencia != widget.referencia) {
      Comprobantes.olvidarImagen(_imagen);
      _imagen = null;
      _carga = _cargar();
    }
  }

  Future<ComprobantePrivado> _cargar() async {
    final referencia = widget.referencia;
    final archivo = await Comprobantes.descargar(referencia);
    archivo.comprobarAcceso();
    if (!mounted || referencia != widget.referencia) {
      throw ApiException.sesionCambiada;
    }
    if (!archivo.esPdf) _imagen = Comprobantes.imagen(archivo.bytes);
    return archivo;
  }

  void _retirar() {
    Comprobantes.olvidarImagen(_imagen);
    setState(() {
      _imagen = null;
      _carga = null;
    });
  }

  @override
  void dispose() {
    Comprobantes.cambios.removeListener(_retirar);
    Comprobantes.olvidarImagen(_imagen);
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_guardando) return;
    setState(() => _guardando = true);
    try {
      await Comprobantes.guardar(widget.referencia);
    } on ApiException catch (error) {
      if (mounted && error.code != 'SESION_CAMBIADA_LOCAL') {
        ScaffoldMessenger.of(
          context,
        ).mostrarMensaje(error.message, tipo: TipoMensaje.error);
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _abrirPdf(ComprobantePrivado archivo) {
    final tema = Theme.of(context);
    showDialog<void>(
      context: context,
      builder: (_) => Theme(
        data: tema,
        child: _VistaPdfPrivado(archivo: archivo),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_carga == null) return const Text('Comprobante no disponible.');
    return FutureBuilder<ComprobantePrivado>(
      future: _carga,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: 96,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final archivo = snapshot.data;
        if (archivo == null) {
          final error = snapshot.error;
          final estado = error is ApiException ? error.statusCode : null;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                error is ApiException
                    ? error.message
                    : 'No se pudo cargar el comprobante.',
              ),
              if (estado != 401 && estado != 403 && estado != 404)
                TextButton(
                  onPressed: () {
                    final carga = _cargar();
                    setState(() {
                      _carga = carga;
                    });
                  },
                  child: const Text('Reintentar'),
                ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (archivo.esPdf)
              TextButton.icon(
                onPressed: () => _abrirPdf(archivo),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: Text(widget.etiquetaPdf),
              )
            else if (_imagen case final imagen?)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: widget.altoMaximo),
                  child: Image(
                    image: imagen,
                    fit: BoxFit.contain,
                    semanticLabel: 'Comprobante de pago',
                    errorBuilder: (_, _, _) =>
                        const Text('No se pudo mostrar el comprobante.'),
                  ),
                ),
              ),
            TextButton.icon(
              onPressed: _guardando ? null : _guardar,
              icon: const Icon(Icons.download_outlined, size: 18),
              label: const Text('Descargar comprobante'),
            ),
          ],
        );
      },
    );
  }
}

class _VistaPdfPrivado extends StatefulWidget {
  const _VistaPdfPrivado({required this.archivo});
  final ComprobantePrivado archivo;

  @override
  State<_VistaPdfPrivado> createState() => _VistaPdfPrivadoState();
}

class _VistaPdfPrivadoState extends State<_VistaPdfPrivado> {
  Future<int>? _carga;
  MemoryImage? _imagen;
  int _pagina = 0;

  @override
  void initState() {
    super.initState();
    Comprobantes.cambios.addListener(_cerrarAcceso);
    _carga = _mostrarPagina(0);
  }

  void _cerrarAcceso() {
    Comprobantes.olvidarImagen(_imagen);
    setState(() {
      _imagen = null;
      _carga = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.isCurrentOf(context) == true) {
        Navigator.of(context).pop();
      }
    });
  }

  Future<int> _mostrarPagina(int pagina) async {
    final render = await Comprobantes.renderizarPdf(widget.archivo, pagina);
    widget.archivo.comprobarAcceso();
    if (!mounted) throw ApiException.sesionCambiada;
    Comprobantes.olvidarImagen(_imagen);
    _imagen = Comprobantes.imagen(render.bytes);
    _pagina = pagina;
    return render.paginas;
  }

  @override
  void dispose() {
    Comprobantes.cambios.removeListener(_cerrarAcceso);
    Comprobantes.olvidarImagen(_imagen);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Comprobante (PDF)'),
    backgroundColor: context.pal.tarjeta(Colors.white),
    scrollable: true,
    content: FutureBuilder<int>(
      future: _carga,
      builder: (_, snapshot) {
        if (_carga == null) return const Text('Comprobante no disponible.');
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: 96,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final paginas = snapshot.data;
        final imagen = _imagen;
        if (paginas == null || imagen == null) {
          final error = snapshot.error;
          return Text(
            error is ApiException
                ? error.message
                : 'No se pudo mostrar el PDF.',
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image(
              image: imagen,
              semanticLabel: 'Página ${_pagina + 1} del comprobante',
            ),
            if (paginas > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Página anterior',
                    onPressed: _pagina == 0
                        ? null
                        : () {
                            final carga = _mostrarPagina(_pagina - 1);
                            setState(() {
                              _carga = carga;
                            });
                          },
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('${_pagina + 1} / $paginas'),
                  IconButton(
                    tooltip: 'Página siguiente',
                    onPressed: _pagina + 1 >= paginas
                        ? null
                        : () {
                            final carga = _mostrarPagina(_pagina + 1);
                            setState(() {
                              _carga = carga;
                            });
                          },
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
          ],
        );
      },
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cerrar'),
      ),
    ],
  );
}

/// "Sube tu recibo": adjuntar, ver el avance de la subida y quitarlo.
class TarjetaComprobante extends StatelessWidget {
  const TarjetaComprobante({
    super.key,
    required this.comprobante,
    required this.subiendo,
    required this.bloqueado,
    required this.alElegir,
    required this.alQuitar,
  });

  final ComprobanteSubido? comprobante;
  final bool subiendo;

  /// Mientras se envía el pedido no se puede cambiar el comprobante.
  final bool bloqueado;
  final VoidCallback alElegir;
  final VoidCallback alQuitar;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final rojo = pal.rojo(_splashRojo);
    final comprobante = this.comprobante;
    return TarjetaPago(
      child: Column(
        children: [
          Text(
            'Sube tu recibo',
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w700,
              fontSize: 16,
              color: pal.texto(Colors.black87),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Antes de continuar: 1) Haz la transferencia al número de arriba. 2) Toma una captura de pantalla del comprobante. 3) Súbela aquí para que verifiquemos tu pago.',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 12.5,
              color: pal.secundario(Colors.black54),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: subiendo || bloqueado ? null : alElegir,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 26),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: rojo.withValues(alpha: 0.4)),
                color: rojo.withValues(alpha: 0.03),
              ),
              child: Column(
                children: [
                  if (subiendo)
                    SizedBox(
                      width: 32,
                      height: 32,
                      child: CircularProgressIndicator(
                        color: rojo,
                        strokeWidth: 3,
                      ),
                    )
                  else
                    Icon(
                      comprobante != null
                          ? Icons.check_circle
                          : Icons.cloud_upload_outlined,
                      color: comprobante != null
                          ? pal.exitoTexto(const Color(0xFF34A853))
                          : rojo,
                      size: 32,
                    ),
                  const SizedBox(height: 8),
                  Text(
                    subiendo
                        ? 'Subiendo comprobante…'
                        : comprobante?.nombre ??
                              'Toca para adjuntar tu comprobante de pago',
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: pal.texto(Colors.black87),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'JPG, PNG, WEBP o PDF (Máx. 5MB)',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: pal.atenuado(Colors.black38),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (comprobante != null && !subiendo)
            TextButton(
              onPressed: bloqueado ? null : alQuitar,
              child: Text(
                'Quitar comprobante',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: rojo,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
