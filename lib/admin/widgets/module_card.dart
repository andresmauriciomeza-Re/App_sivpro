import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../screens/purchases_screen.dart' show PurchasesScreen;
import '../../theme/app_colors.dart';
import '../../theme/paleta_app.dart';

/// Tarjeta grande de módulo de los hubs (Compras, Producción e Inicio):
/// ícono en cuadro gris, cuarto de círculo rosado decorativo, título en
/// negrita y descripción en gris.
///
/// Mide 288 de alto como mínimo; si el texto no cabe (letra del sistema
/// ampliada o pantalla angosta) crece en lugar de desbordar.
class ModuleCard extends StatelessWidget {
  const ModuleCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.onTap,
    this.conOndas = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback? onTap;

  /// Diseño con ondas, puntos y flecha (las tarjetas de la pantalla Compras).
  final bool conOndas;

  static const double altoMinimo = 288;
  static const double altoMinimoConOndas = 320;

  @override
  Widget build(BuildContext context) {
    if (conOndas) return _buildConOndas(context);
    return GestureDetector(
      onTap: onTap,
      child: IntrinsicHeight(
        child: Container(
          constraints: const BoxConstraints(minHeight: altoMinimo),
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(25, 25, 18, 20),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: context.pal.tarjeta(PurchasesScreen.page),
            borderRadius: BorderRadius.circular(17),
            border: Border.all(
              color: context.pal.borde(Color(0xFFE8C7C4)),
              width: 1.5,
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                top: -72,
                right: -58,
                child: Container(
                  width: 164,
                  height: 164,
                  decoration: BoxDecoration(
                    color: context.pal.rojoSuave(Color(0xFFF2C9CA)),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: context.pal.campo(Color(0xFFEDE9E8)),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      icon,
                      color: context.pal.texto(Colors.black87),
                      size: 38,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    title,
                    style: GoogleFonts.poppins(
                      color: context.pal.texto(PurchasesScreen.ink),
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    description,
                    style: GoogleFonts.poppins(
                      color: context.pal.secundario(PurchasesScreen.muted),
                      fontSize: 19,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Variante con degradado, ondas, puntos, barra junto al título y flecha.
  Widget _buildConOndas(BuildContext context) {
    final pal = context.pal;
    final rojo = pal.rojo(AppColors.red);
    final sangria = _anchoBarra + _separacionBarra;
    return Semantics(
      container: true,
      button: true,
      label: '$title. $description',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Container(
            constraints: const BoxConstraints(minHeight: altoMinimoConOndas),
            width: double.infinity,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: pal.oscuro
                    ? const [PaletaApp.tarjetaOscura, Color(0xFF2B1A1F)]
                    : const [
                        Colors.white,
                        Color(0xFFFFF6F8),
                        Color(0xFFFDE3EA),
                      ],
              ),
              borderRadius: BorderRadius.circular(17),
              border: Border.all(
                color: pal.borde(const Color(0xFFF6B8C5)),
                width: 1.2,
              ),
            ),
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: _OndasPainter(tenue: pal.oscuro)),
                ),
                Padding(
                  // Márgenes iguales a los lados: la flecha queda al centro.
                  padding: const EdgeInsets.fromLTRB(24, 25, 24, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: pal.campo(const Color(0xFFEDE9E8)),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Icon(
                          icon,
                          color: pal.texto(Colors.black87),
                          size: 38,
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Container(
                            key: const ValueKey('barra-titulo'),
                            width: _anchoBarra,
                            height: 32,
                            decoration: BoxDecoration(
                              color: rojo,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: _separacionBarra),
                          Expanded(
                            // Una palabra larga se reduce en vez de partirse.
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                title,
                                style: GoogleFonts.poppins(
                                  color: pal.texto(PurchasesScreen.ink),
                                  fontSize: 28,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: EdgeInsets.only(left: sangria),
                        child: Text(
                          description,
                          style: GoogleFonts.poppins(
                            color: pal.secundario(PurchasesScreen.muted),
                            fontSize: 18,
                            height: 1.35,
                          ),
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(height: 20),
                      _filaFlecha(context, rojo),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const double _anchoBarra = 4;
  static const double _separacionBarra = 14;

  /// Botón circular con la flecha entre dos líneas finas.
  Widget _filaFlecha(BuildContext context, Color rojo) {
    final pal = context.pal;
    Widget linea() => Expanded(
      flex: 3,
      child: Container(
        height: 1.4,
        color: const Color(0xFFF27E98).withValues(alpha: pal.oscuro ? 0.4 : 1),
      ),
    );
    return Row(
      children: [
        const Spacer(),
        linea(),
        const SizedBox(width: 14),
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            color: pal.superficie(Colors.white),
            shape: BoxShape.circle,
            border: Border.all(color: pal.borde(const Color(0xFFFBD3DC))),
            boxShadow: [
              BoxShadow(
                color: pal.sombra(const Color(0x40E8486B)),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(Icons.arrow_forward, color: rojo, size: 26),
        ),
        const SizedBox(width: 14),
        linea(),
        const Spacer(),
      ],
    );
  }
}

/// Decoración de la variante con ondas: curvas rosadas en las esquinas y una
/// cuadrícula de puntos (3 × 4). Las medidas van en proporción al ancho.
class _OndasPainter extends CustomPainter {
  const _OndasPainter({required this.tenue});

  /// Modo oscuro: mismos dibujos, mucho más suaves.
  final bool tenue;

  static const Color _claro = Color(0xFFFFC9D5);
  static const Color _medio = Color(0xFFFF98AE);
  static const Color _fuerte = Color(0xFFF65F80);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    void onda(Color color, double opacidad, Path camino) => canvas.drawPath(
      camino,
      Paint()
        ..isAntiAlias = true
        ..color = color.withValues(alpha: opacidad * (tenue ? 0.22 : 1)),
    );

    // Esquina superior derecha: tres capas, cada una más intensa.
    onda(
      _claro,
      0.55,
      Path()
        ..moveTo(w * 0.48, 0)
        ..cubicTo(w * 0.66, w * 0.15, w * 0.77, w * 0.01, w * 0.87, w * 0.19)
        ..cubicTo(w * 0.93, w * 0.31, w * 0.95, w * 0.35, w, w * 0.44)
        ..lineTo(w, 0)
        ..close(),
    );
    onda(
      _medio,
      0.6,
      Path()
        ..moveTo(w * 0.61, 0)
        ..cubicTo(w * 0.72, w * 0.11, w * 0.82, w * 0.01, w * 0.89, w * 0.13)
        ..cubicTo(w * 0.93, w * 0.21, w * 0.96, w * 0.23, w, w * 0.29)
        ..lineTo(w, 0)
        ..close(),
    );
    onda(
      _fuerte,
      0.85,
      Path()
        ..moveTo(w * 0.76, 0)
        ..cubicTo(w * 0.85, w * 0.03, w * 0.86, w * 0.10, w, w * 0.17)
        ..lineTo(w, 0)
        ..close(),
    );

    // Esquina inferior izquierda.
    onda(
      _claro,
      0.6,
      Path()
        ..moveTo(0, h - w * 0.34)
        ..cubicTo(
          w * 0.09,
          h - w * 0.23,
          w * 0.17,
          h - w * 0.23,
          w * 0.25,
          h - w * 0.13,
        )
        ..cubicTo(w * 0.33, h - w * 0.04, w * 0.41, h - w * 0.05, w * 0.50, h)
        ..lineTo(0, h)
        ..close(),
    );
    onda(
      _medio,
      0.65,
      Path()
        ..moveTo(0, h - w * 0.23)
        ..cubicTo(
          w * 0.10,
          h - w * 0.14,
          w * 0.17,
          h - w * 0.12,
          w * 0.23,
          h - w * 0.07,
        )
        ..cubicTo(w * 0.28, h - w * 0.03, w * 0.31, h - w * 0.01, w * 0.35, h)
        ..lineTo(0, h)
        ..close(),
    );
    onda(
      _fuerte,
      0.7,
      Path()
        ..moveTo(0, h - w * 0.12)
        ..cubicTo(w * 0.07, h - w * 0.09, w * 0.11, h - w * 0.03, w * 0.19, h)
        ..lineTo(0, h)
        ..close(),
    );

    // Remate pequeño abajo a la derecha, como en la referencia.
    onda(
      _claro,
      0.6,
      Path()
        ..moveTo(w, h - w * 0.23)
        ..cubicTo(
          w * 0.93,
          h - w * 0.13,
          w * 0.87,
          h - w * 0.12,
          w * 0.81,
          h - w * 0.05,
        )
        ..cubicTo(w * 0.78, h - w * 0.01, w * 0.74, h, w * 0.70, h)
        ..lineTo(w, h)
        ..close(),
    );
    onda(
      _medio,
      0.6,
      Path()
        ..moveTo(w, h - w * 0.13)
        ..cubicTo(w * 0.95, h - w * 0.07, w * 0.91, h - w * 0.05, w * 0.86, h)
        ..lineTo(w, h)
        ..close(),
    );

    // Puntos: 3 filas por 4 columnas, bajo la onda de arriba.
    final punto = Paint()
      ..isAntiAlias = true
      ..color = _fuerte.withValues(alpha: tenue ? 0.35 : 0.8);
    for (var fila = 0; fila < 3; fila++) {
      for (var columna = 0; columna < 4; columna++) {
        canvas.drawCircle(
          Offset(w * 0.765 + columna * w * 0.047, w * 0.265 + fila * w * 0.047),
          w * 0.0085,
          punto,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_OndasPainter oldDelegate) => oldDelegate.tenue != tenue;
}
