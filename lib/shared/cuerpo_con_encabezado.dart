import 'package:material_ui/material_ui.dart';

/// Cuerpo de una pantalla del panel: el encabezado no queda fijo, se desplaza
/// con el contenido (como en el Inicio del cliente) y vuelve al subir.
///
/// [child] conserva su propio scroll y su "jalar para actualizar": basta con
/// que su lista no declare un controlador propio.
class CuerpoConEncabezado extends StatelessWidget {
  const CuerpoConEncabezado({
    super.key,
    required this.encabezado,
    required this.child,
  });

  final Widget encabezado;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return NestedScrollView(
      headerSliverBuilder: (context, _) => [
        SliverToBoxAdapter(child: encabezado),
      ],
      body: child,
    );
  }
}
