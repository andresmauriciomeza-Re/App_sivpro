import 'package:material_ui/material_ui.dart';

/// Símbolo de la entidad para los selectores y el resumen de transferencia.
class LogoMetodoPago extends StatelessWidget {
  const LogoMetodoPago({super.key, required this.metodo, this.alternativo});

  final String? metodo;
  final Widget? alternativo;

  @override
  Widget build(BuildContext context) {
    final marca = switch (metodo) {
      'Nequi' => ('assets/img/logo_nequi.png', 28.0),
      'Bancolombia' => ('assets/img/logo_bancolombia.png', 18.0),
      _ => null,
    };
    if (marca == null) return alternativo ?? const SizedBox.shrink();
    final (asset, lado) = marca;
    return Image.asset(
      asset,
      width: lado,
      height: lado,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
    );
  }
}
