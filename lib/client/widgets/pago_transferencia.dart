import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../shared/formato.dart';
import '../../network/api_exception.dart';
import '../../shared/mensaje_app.dart';
import '../../theme/paleta_app.dart';
import '../services/comprobantes.dart';

const Color _splashRojo = Color(0xE6C32828);
const Color _fondoClaro = Color(0xFFFCF7F5);

typedef CuentaPago = ({String llave, String titular, String qrAsset});

abstract final class CuentasPago {
  static const habilitados = ['Nequi', 'Bancolombia'];
  static const noDisponible = 'Transferencia no disponible por el momento.';

  static const CuentaPago _destino = (
    llave: '0092157845',
    titular: 'La Sirena Pizza',
    qrAsset: 'assets/img/bre_b_la_sirena.png',
  );

  static CuentaPago? cuenta(String metodo) =>
      habilitados.contains(metodo) ? _destino : null;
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

/// Destino Bre-B compartido por el pago inicial y el pago del saldo.
class TarjetaCuentaDestino extends StatefulWidget {
  const TarjetaCuentaDestino({
    super.key,
    required this.metodo,
    required this.importe,
  });

  final String metodo;
  final int importe;

  @override
  State<TarjetaCuentaDestino> createState() => _TarjetaCuentaDestinoState();
}

class _TarjetaCuentaDestinoState extends State<TarjetaCuentaDestino> {
  bool _guardando = false;

  void _mensaje(String texto, TipoMensaje tipo) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).mostrarMensaje(texto, tipo: tipo, sobreBarraPanel: false);
  }

  Future<void> _copiar(String valor, {required bool esLlave}) async {
    try {
      await Clipboard.setData(ClipboardData(text: valor));
      _mensaje(
        esLlave ? 'Llave Bre-B copiada.' : 'Importe copiado.',
        TipoMensaje.exito,
      );
    } on PlatformException {
      _mensaje(
        esLlave
            ? 'No se pudo copiar la llave Bre-B.'
            : 'No se pudo copiar el importe.',
        TipoMensaje.error,
      );
    }
  }

  Future<void> _guardarQr(String asset) async {
    if (_guardando) return;
    setState(() => _guardando = true);
    try {
      final png = await rootBundle.load(asset);
      final destino = await FilePicker.platform.saveFile(
        fileName: 'qr-bre-b-la-sirena-pizza.png',
        type: FileType.custom,
        allowedExtensions: const ['png'],
        bytes: png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
      );
      if (destino != null) _mensaje('QR guardado.', TipoMensaje.exito);
    } catch (_) {
      _mensaje('No se pudo guardar el QR.', TipoMensaje.error);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Widget _imagenQr(String asset) => Image.asset(
    asset,
    fit: BoxFit.contain,
    semanticLabel: 'QR Bre-B de La Sirena Pizza',
    errorBuilder: (_, _, _) => const Center(child: Text('QR no disponible.')),
  );

  void _ampliarQr(String asset) {
    showDialog<void>(
      context: context,
      builder: (dialogo) => Dialog(
        child: SizedBox(
          width: 520,
          height: 560,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Cerrar QR ampliado',
                    onPressed: () => Navigator.of(dialogo).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ),
                Expanded(
                  child: ColoredBox(
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: InteractiveViewer(child: _imagenQr(asset)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cuenta = CuentasPago.cuenta(widget.metodo);
    if (cuenta == null) {
      return const TarjetaPago(child: Text(CuentasPago.noDisponible));
    }
    final pal = context.pal;
    final etiqueta = GoogleFonts.poppins(
      fontSize: 12,
      color: pal.texto(Colors.black87),
      fontWeight: FontWeight.w600,
    );
    return TarjetaPago(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Transferencia mediante Bre-B', style: etiqueta),
          const SizedBox(height: 6),
          Text('${cuenta.titular} · ${widget.metodo}'),
          const SizedBox(height: 12),
          Text('Llave Bre-B', style: etiqueta),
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
                  onPressed: () => _copiar(cuenta.llave, esLlave: true),
                  icon: Icon(
                    Icons.copy,
                    size: 18,
                    color: pal.atenuado(Colors.black45),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text('O escanea el código QR', style: etiqueta),
          const SizedBox(height: 10),
          Center(
            child: Tooltip(
              message: 'Ampliar QR Bre-B',
              child: InkWell(
                onTap: () => _ampliarQr(cuenta.qrAsset),
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 220),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.black.withValues(alpha: 0.08),
                    ),
                  ),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: _imagenQr(cuenta.qrAsset),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton.icon(
              onPressed: _guardando ? null : () => _guardarQr(cuenta.qrAsset),
              icon: const Icon(Icons.download_outlined, size: 18),
              label: const Text('Guardar QR'),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Importe a transferir: ${formatCop(widget.importe)} COP',
                  style: etiqueta,
                ),
              ),
              IconButton(
                tooltip: 'Copiar importe',
                onPressed: () =>
                    _copiar(widget.importe.toString(), esLlave: false),
                icon: Icon(
                  Icons.copy,
                  size: 18,
                  color: pal.atenuado(Colors.black45),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Abre Bre-B en tu aplicación bancaria y escanea el QR o introduce la llave. '
            'Verifica el destinatario e ingresa el importe exacto. '
            'Guarda el comprobante y adjúntalo en SIVPRO.',
          ),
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
            'Antes de continuar: 1) Haz la transferencia con el QR o la llave Bre-B. 2) Toma una captura de pantalla del comprobante. 3) Súbela aquí para que verifiquemos tu pago.',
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
