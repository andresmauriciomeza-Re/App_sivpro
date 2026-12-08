part of 'profile_screen.dart';

const _rojoPerfil = Color(0xFFC32828);
const _rojoProfundoPerfil = Color(0xFF991B1B);
const _tintaPerfil = Color(0xFF211816);
const _secundarioPerfil = Color(0xFF716763);
const _bordeInterior = Color(0xFFF4E4DF);
const _cremaAvatar = Color(0xFFFFF1DF);

class _EncabezadoPerfilCliente extends StatelessWidget {
  const _EncabezadoPerfilCliente({required this.nombre});

  final String nombre;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final primerNombre = nombre.trim().split(RegExp(r'\s+')).first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) => Stack(
            clipBehavior: Clip.none,
            children: [
              ClipPath(
                clipper: const _CurvaPerfilCliente(),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [_rojoPerfil, _rojoProfundoPerfil],
                          ),
                        ),
                        child: CustomPaint(painter: _OndasPerfilCliente()),
                      ),
                    ),
                    Positioned(
                      top: 4,
                      right: 9,
                      width: constraints.maxWidth * 0.42,
                      height: 100,
                      child: const ExcludeSemantics(
                        child: CustomPaint(painter: _PizzaPerfilCliente()),
                      ),
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: constraints.maxWidth,
                        minHeight: 128,
                      ),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          28,
                          16,
                          constraints.maxWidth * 0.46,
                          46,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                'Mi Perfil',
                                style: GoogleFonts.montserrat(
                                  color: Colors.white,
                                  fontSize: 27,
                                  height: 1.14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              'La Sirena Pizza',
                              style: GoogleFonts.poppins(
                                color: Colors.white,
                                fontSize: 15,
                                height: 1.18,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: -16,
                child: Center(
                  child: ExcludeSemantics(
                    child: Container(
                      width: 76,
                      height: 76,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _cremaAvatar,
                        border: Border.all(color: Colors.white, width: 2.5),
                        boxShadow: [
                          BoxShadow(
                            color: pal.sombra(const Color(0x30864232)),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          getInitials(nombre),
                          style: GoogleFonts.montserrat(
                            color: _rojoPerfil,
                            fontSize: 27,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            primerNombre.isEmpty ? '¡Hola!' : '¡Hola, $primerNombre!',
            textAlign: TextAlign.center,
            style: GoogleFonts.montserrat(
              color: pal.texto(_tintaPerfil),
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Text(
          'Cliente',
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            color: pal.secundario(_secundarioPerfil),
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _CurvaPerfilCliente extends CustomClipper<Path> {
  const _CurvaPerfilCliente();

  @override
  Path getClip(Size size) {
    final w = size.width;
    final h = size.height;
    return Path()
      ..moveTo(0, 20)
      ..quadraticBezierTo(0, 0, 20, 0)
      ..lineTo(w - 20, 0)
      ..quadraticBezierTo(w, 0, w, 20)
      ..lineTo(w, h - 35)
      ..cubicTo(w * 0.86, h + 12, w * 0.16, h + 12, 0, h - 35)
      ..close();
  }

  @override
  bool shouldReclip(_CurvaPerfilCliente oldClipper) => false;
}

class _OndasPerfilCliente extends CustomPainter {
  const _OndasPerfilCliente();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final onda = Path()
      ..moveTo(0, h * 0.57)
      ..cubicTo(w * 0.24, h * 0.67, w * 0.28, h * 1.02, w * 0.56, h)
      ..cubicTo(w * 0.76, h * 0.99, w * 0.93, h * 0.61, w, h * 0.47)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(onda, Paint()..color = const Color(0xFFC42626));

    final sombra = Path()
      ..moveTo(w * 0.47, h)
      ..cubicTo(w * 0.77, h * 0.94, w * 0.91, h * 0.6, w, h * 0.31)
      ..lineTo(w, h * 0.56)
      ..cubicTo(w * 0.86, h * 0.78, w * 0.74, h, w * 0.47, h)
      ..close();
    canvas.drawPath(sombra, Paint()..color = const Color(0x4D760D13));
  }

  @override
  bool shouldRepaint(_OndasPerfilCliente oldDelegate) => false;
}

class _PizzaPerfilCliente extends CustomPainter {
  const _PizzaPerfilCliente();

  @override
  void paint(Canvas canvas, Size size) {
    const ancho = 144.0;
    const alto = 100.0;
    final escala = (size.width / ancho)
        .clamp(0.0, size.height / alto)
        .toDouble();
    canvas
      ..save()
      ..translate((size.width - ancho * escala) / 2, 0)
      ..scale(escala);

    final linea = Paint()
      ..color = _cremaAvatar
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Contorno y corteza de la porción, inclinada del borde al vértice.
    canvas.drawPath(
      Path()
        ..moveTo(26, 87)
        ..cubicTo(28, 76, 47, 49, 61, 32)
        ..quadraticBezierTo(69, 23, 77, 17)
        ..cubicTo(75, 10, 82, 4, 88, 5)
        ..cubicTo(107, 7, 127, 21, 138, 39)
        ..cubicTo(144, 50, 139, 53, 127, 55)
        ..cubicTo(102, 59, 61, 70, 36, 89)
        ..cubicTo(30, 94, 24, 95, 26, 87)
        ..close(),
      linea,
    );
    canvas.drawPath(
      Path()
        ..moveTo(77, 17)
        ..cubicTo(96, 15, 126, 33, 130, 46)
        ..cubicTo(111, 48, 65, 59, 34, 86)
        ..quadraticBezierTo(28, 92, 27, 89),
      linea,
    );
    canvas.drawPath(
      Path()
        ..moveTo(82, 13)
        ..quadraticBezierTo(84, 8, 91, 9)
        ..moveTo(100, 19)
        ..quadraticBezierTo(104, 14, 109, 17)
        ..moveTo(118, 28)
        ..quadraticBezierTo(122, 25, 125, 28)
        ..moveTo(128, 51)
        ..quadraticBezierTo(136, 39, 139, 47),
      linea..strokeWidth = 1.25,
    );

    for (final (x, y, ancho) in [
      (75.0, 34.0, 20.0),
      (98.0, 44.0, 21.0),
      (61.0, 55.0, 19.0),
      (43.0, 70.0, 10.0),
    ]) {
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(-0.36)
        ..drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: ancho,
            height: ancho * 0.55,
          ),
          linea,
        )
        ..drawLine(Offset(-ancho * 0.23, -2), Offset(ancho * 0.23, 2), linea)
        ..drawLine(Offset(-2, 3), Offset(3, -3), linea)
        ..restore();
    }
    for (final punto in [
      const Offset(54, 47),
      const Offset(79, 49),
      const Offset(88, 31),
      const Offset(111, 35),
      const Offset(79, 60),
      const Offset(115, 44),
    ]) {
      canvas.drawCircle(punto, 1.8, linea);
    }

    linea.strokeWidth = 2.1;
    canvas
      ..drawLine(const Offset(28, 31), const Offset(15, 21), linea)
      ..drawLine(const Offset(36, 26), const Offset(33, 19), linea)
      ..drawLine(const Offset(23, 41), const Offset(7, 38), linea)
      ..drawLine(const Offset(21, 52), const Offset(14, 54), linea)
      ..restore();
  }

  @override
  bool shouldRepaint(_PizzaPerfilCliente oldDelegate) => false;
}

class _TarjetaPerfilCliente extends StatelessWidget {
  const _TarjetaPerfilCliente({
    required this.titulo,
    required this.icono,
    required this.child,
    this.accion,
  });

  final String titulo;
  final IconData icono;
  final Widget child;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: pal.oscuro
          ? BorderSide(color: pal.borde(_bordeInterior))
          : BorderSide.none,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: pal.sombra(const Color(0x125C2722)),
            blurRadius: 11,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: pal.tarjeta(Colors.white),
        shape: forma,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _IconoPerfilCliente(icono),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        titulo,
                        style: GoogleFonts.montserrat(
                          color: pal.texto(_tintaPerfil),
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  if (accion case final accion?) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: accion,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _DatoPerfilCliente extends StatelessWidget {
  const _DatoPerfilCliente({
    required this.icono,
    required this.etiqueta,
    required this.valor,
    this.protegido = false,
  });

  final IconData icono;
  final String etiqueta;
  final String valor;
  final bool protegido;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final secundario = pal.secundario(_secundarioPerfil);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          _IconoPerfilCliente(icono),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  etiqueta,
                  style: GoogleFonts.poppins(fontSize: 12, color: secundario),
                ),
                Text(
                  valor.trim().isEmpty ? '—' : valor,
                  style: GoogleFonts.poppins(
                    color: pal.texto(_tintaPerfil),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (protegido) ...[
            const SizedBox(width: 4),
            Tooltip(
              message: 'Solo lectura',
              child: Icon(Icons.lock_outline, size: 16, color: secundario),
            ),
          ],
        ],
      ),
    );
  }
}

class _IconoPerfilCliente extends StatelessWidget {
  const _IconoPerfilCliente(this.icono);

  final IconData icono;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 16,
    backgroundColor: context.pal.rojoSuave(const Color(0xFFFCE8E5)),
    child: Icon(icono, size: 18, color: context.pal.rojo(_rojoPerfil)),
  );
}

class _SeparadorPerfilCliente extends StatelessWidget {
  const _SeparadorPerfilCliente();

  @override
  Widget build(BuildContext context) =>
      Divider(height: 1, color: context.pal.borde(_bordeInterior));
}
