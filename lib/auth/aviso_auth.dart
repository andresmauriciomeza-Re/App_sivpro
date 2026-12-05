import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

/// SnackBar de las pantallas de acceso: rojo con icono de error, o verde
/// para avisos de éxito (por ejemplo, correo de confirmación reenviado).
void mostrarAvisoAuth(
  BuildContext context,
  String mensaje, {
  bool error = true,
}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: error
          ? const Color(0xE6C32828)
          : const Color(0xFF34A853),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.all(16),
      content: Row(
        children: [
          Icon(
            error ? Icons.error_outline : Icons.mark_email_read_outlined,
            color: Colors.white,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              mensaje,
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Encabezado de regreso compartido por registro y recuperación.
class AuthBackHeader extends StatelessWidget {
  const AuthBackHeader({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(
            Icons.arrow_back_ios_new,
            color: Colors.black87,
            size: 20,
          ),
        ),
        Expanded(
          child: Text(
            title,
            style: GoogleFonts.montserrat(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
        ),
      ],
    );
  }
}

/// Fondo decorativo común a las cinco pantallas de acceso.
class AuthBackground extends StatelessWidget {
  const AuthBackground({
    super.key,
    required this.child,
    this.hasBackHeader = false,
    this.hasLongForm = false,
    this.bottomArtOpacity,
    this.statusBarStyle,
  });

  static const color = Color(0xFFFFF3EA);
  static const _art = AssetImage('assets/img/fondo_autenticacion.png');

  final Widget child;
  final bool hasBackHeader;
  final bool hasLongForm;
  final double? bottomArtOpacity;
  final SystemUiOverlayStyle? statusBarStyle;

  @override
  Widget build(BuildContext context) {
    final statusStyle = statusBarStyle;
    final topInset = MediaQuery.viewPaddingOf(context).top;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final height = constraints.maxHeight;
                  final bandHeight = width * 0.46;
                  final keyboardVisible =
                      View.of(context).viewInsets.bottom > 0;
                  final showBottom = !keyboardVisible && height >= width * 1.5;

                  return Stack(
                    children: [
                      if (height >= bandHeight)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: bandHeight,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              image: DecorationImage(
                                image: _art,
                                fit: BoxFit.fitWidth,
                                alignment: Alignment.topCenter,
                                opacity: hasBackHeader ? 0.48 : 1,
                              ),
                            ),
                          ),
                        ),
                      if (showBottom)
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          height: bandHeight,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              image: DecorationImage(
                                image: _art,
                                fit: BoxFit.fitWidth,
                                alignment: Alignment.bottomCenter,
                                opacity:
                                    bottomArtOpacity ??
                                    (hasLongForm ? 0.30 : 1),
                              ),
                            ),
                          ),
                        ),
                      if (statusStyle != null && topInset > 0)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: topInset * 1.55,
                          child: AnnotatedRegion<SystemUiOverlayStyle>(
                            value: statusStyle,
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0x80FFF3EA),
                                    Color(0x80FFF3EA),
                                    Color(0x00FFF3EA),
                                  ],
                                  stops: [0, 0.64, 1],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        SafeArea(child: child),
      ],
    );
  }
}
