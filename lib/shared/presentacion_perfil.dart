import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/paleta_app.dart';
import 'initials.dart';

class PerfilTarjeta extends StatelessWidget {
  const PerfilTarjeta({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: context.pal.tarjeta(Colors.white),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: context.pal.borde(AppColors.profileCardBorder)),
    ),
    child: child,
  );
}

class PerfilIdentidad extends StatelessWidget {
  const PerfilIdentidad({super.key, required this.nombre, required this.rol});

  final String nombre;
  final UserRole? rol;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final cargo = switch (rol) {
      UserRole.admin => 'Administrador',
      UserRole.empleado => 'Empleado',
      UserRole.cliente => 'Cliente',
      null => '',
    };
    return PerfilTarjeta(
      child: Row(
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: pal.rojoBoton(AppColors.red),
            child: Text(
              getInitials(nombre),
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'La Sirena Pizza',
                  style: GoogleFonts.poppins(
                    color: pal.rojo(AppColors.red),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  nombre,
                  style: GoogleFonts.montserrat(
                    color: pal.texto(AppColors.ink),
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (cargo.isNotEmpty)
                  Text(
                    cargo,
                    style: GoogleFonts.poppins(
                      color: pal.secundario(AppColors.muted),
                      fontSize: 13,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PerfilTitulo extends StatelessWidget {
  const PerfilTitulo(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) => Text(
    texto,
    style: GoogleFonts.montserrat(
      fontSize: 16,
      fontWeight: FontWeight.w700,
      color: context.pal.texto(AppColors.ink),
    ),
  );
}

class PerfilAccionEdicion extends StatelessWidget {
  const PerfilAccionEdicion({
    super.key,
    required this.editando,
    required this.guardando,
    required this.alEditar,
    required this.alGuardar,
  });

  final bool editando;
  final bool guardando;
  final VoidCallback alEditar;
  final VoidCallback alGuardar;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: guardando ? null : (editando ? alGuardar : alEditar),
    icon: guardando
        ? const SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(editando ? Icons.check : Icons.edit_outlined, size: 16),
    label: Text(guardando ? 'Guardando' : (editando ? 'Guardar' : 'Editar')),
    style: FilledButton.styleFrom(
      backgroundColor: context.pal.rojoBoton(AppColors.red),
      foregroundColor: Colors.white,
      minimumSize: const Size(0, 38),
      textStyle: GoogleFonts.poppins(fontWeight: FontWeight.w600),
    ),
  );
}

class PerfilCampo extends StatelessWidget {
  const PerfilCampo({
    super.key,
    required this.etiqueta,
    required this.icono,
    this.controller,
    this.valor,
    this.editable = false,
    this.habilitado = false,
    this.keyboardType,
    this.maxLength,
    this.inputFormatters = const [],
  }) : assert(controller != null || valor != null);

  final String etiqueta;
  final IconData icono;
  final TextEditingController? controller;
  final String? valor;
  final bool editable;
  final bool habilitado;
  final TextInputType? keyboardType;
  final int? maxLength;
  final List<TextInputFormatter> inputFormatters;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: pal.borde(AppColors.profileCardBorder)),
    );
    final foreground = pal.texto(AppColors.ink);
    final secondary = pal.secundario(AppColors.muted);
    final style = GoogleFonts.poppins(color: foreground, fontSize: 13);
    final decoration = InputDecoration(
      isDense: true,
      filled: true,
      fillColor: editable
          ? pal.tarjeta(Colors.white)
          : pal.campo(const Color(0xFFFCF7F5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      counterText: '',
      border: border,
      enabledBorder: border,
      disabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: pal.rojo(AppColors.red), width: 1.5),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icono, size: 15, color: secondary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  etiqueta,
                  style: GoogleFonts.poppins(
                    color: secondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Tooltip(
                message: editable ? 'Editable' : 'Solo lectura',
                child: Icon(
                  editable ? Icons.edit_outlined : Icons.lock_outline,
                  size: 15,
                  color: editable ? pal.rojo(AppColors.red) : secondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          if (controller case final campo?)
            TextField(
              controller: campo,
              enabled: editable && habilitado,
              keyboardType: keyboardType,
              maxLength: maxLength,
              inputFormatters: inputFormatters,
              style: style,
              decoration: decoration,
            )
          else
            InputDecorator(
              decoration: decoration,
              child: SizedBox(
                width: double.infinity,
                child: Text(valor!.isEmpty ? '—' : valor!, style: style),
              ),
            ),
        ],
      ),
    );
  }
}
