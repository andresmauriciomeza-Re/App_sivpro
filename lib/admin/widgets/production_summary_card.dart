import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../network/api_exception.dart';
import '../../shared/tarjeta_animada.dart';
import '../../shared/tiempo_real.dart';
import '../services/production_summary_service.dart';
import '../../theme/paleta_app.dart';

/// Tarjeta "Resumen de Hoy" con las órdenes de producción reales.
class ProductionSummaryCard extends StatefulWidget {
  const ProductionSummaryCard({super.key, this.recarga = 0});

  final int recarga;

  @override
  State<ProductionSummaryCard> createState() => _ProductionSummaryCardState();
}

class _ProductionSummaryCardState extends State<ProductionSummaryCard>
    with VistaTiempoReal<ProductionSummaryCard> {
  static const _page = Color(0xFFFFFBFA);
  static const _ink = Color(0xFF211616);
  static const _muted = Color(0xFF6E5A58);
  static const _valueRed = Color(0xFFC62828);
  static const _valueGreen = Color(0xFF2E7D32);

  ProductionSummary? _summary;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
    escucharCambios({'ordenes-produccion'}, () => _load(silenciosa: true));
  }

  @override
  void didUpdateWidget(ProductionSummaryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.recarga != oldWidget.recarga) _load();
  }

  Future<void> _load({bool silenciosa = false}) => consultarUnaVez(() async {
    if (!silenciosa) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final summary = await ProductionSummaryService.instance.cargar();
      if (!aceptarRecarga(silenciosa)) return;
      setState(() {
        _summary = summary;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!aceptarRecarga(silenciosa)) return;
      setState(() {
        _loading = false;
        _summary = null;
        _error = switch (error) {
          ApiException(statusCode: 403) =>
            'No tienes autorización para consultar las órdenes de producción.',
          ApiException(:final message) => message,
          _ => 'No se pudo cargar el resumen de producción.',
        };
      });
    }
  });

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    return Container(
      margin: const EdgeInsets.only(top: 34),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(36, 34, 36, 36),
      decoration: BoxDecoration(
        color: context.pal.tarjeta(_page),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: context.pal.borde(Color(0xFFE8C7C4))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Resumen de Hoy',
            style: GoogleFonts.poppins(
              color: context.pal.texto(_ink),
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 30),
          Row(
            children: [
              Expanded(
                child: _summaryValue(
                  'ÓRDENES ACTIVAS',
                  summary?.ordenesActivas,
                  'Pendientes y en proceso',
                  _valueRed,
                ),
              ),
              Expanded(
                child: _summaryValue(
                  'COMPLETADAS HOY',
                  summary?.completadasHoy,
                  'Terminadas hoy',
                  _valueGreen,
                ),
              ),
            ],
          ),
          if (_loading) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(minHeight: 2),
          ],
          if (!_loading &&
              summary?.ordenesActivas == 0 &&
              summary?.completadasHoy == 0) ...[
            const SizedBox(height: 16),
            Text(
              'No hay órdenes activas ni completadas hoy.',
              style: GoogleFonts.poppins(color: context.pal.secundario(_muted)),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(
              _error!,
              style: GoogleFonts.poppins(color: _valueRed, fontSize: 14),
            ),
            TextButton(onPressed: _load, child: const Text('Reintentar')),
          ],
        ],
      ),
    );
  }

  Widget _summaryValue(String label, int? value, String hint, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            color: context.pal.secundario(_muted),
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        ValorAnimadoTarjeta(
          valor: value?.toDouble(),
          duracion: const Duration(milliseconds: 600),
          builder: (context, actual) => Text(
            actual == null ? '—' : '${actual.round()}',
            style: GoogleFonts.poppins(color: color, fontSize: 42),
          ),
        ),
        Text(
          hint,
          style: GoogleFonts.poppins(
            color: context.pal.secundario(_muted),
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}
