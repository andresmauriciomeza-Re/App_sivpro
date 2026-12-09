import 'package:material_ui/material_ui.dart';
import '../../shared/tiempo_real.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../auth/auth_service.dart';
import '../../network/api_exception.dart';
import '../../shared/presentacion_perfil.dart';
import '../../shared/modo_oscuro_controller.dart';
import '../../shared/tarjeta_cuenta_google.dart';
import '../../shared/validators.dart';
import '../../theme/paleta_app.dart';
import '../../theme/tema_panel.dart';
import 'menu_screen.dart';
import '../../auth/login_screen.dart';
import '../widgets/bottom_nav.dart';
import '../../shared/mensaje_app.dart';
import '../../shared/initials.dart';

part 'profile_presentation.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) => const TemaCliente(child: _Perfil());
}

/// Cuerpo del perfil, bajo [TemaCliente] para que `context.pal` vea su tema.
class _Perfil extends StatefulWidget {
  const _Perfil();

  @override
  State<_Perfil> createState() => _PerfilState();
}

class _PerfilState extends State<_Perfil> with VistaTiempoReal<_Perfil> {
  late final TextEditingController _correoController;
  late final TextEditingController _telefonoController;

  Usuario? _usuario;
  bool _editando = false;
  bool _guardando = false;
  String _correoGuardado = '';
  String _telefonoGuardado = '';

  @override
  void initState() {
    super.initState();
    final usuario = AuthService.instance.usuario;
    _usuario = usuario;
    _correoController = TextEditingController(text: usuario?.correo ?? '');
    _telefonoController = TextEditingController(text: usuario?.telefono ?? '');
    _correoGuardado = _correoController.text;
    _telefonoGuardado = _telefonoController.text;
    _refrescarPerfil();
    escucharCambios(
      {'usuarios', 'clientes'},
      () => _refrescarPerfil(silenciosa: true),
      ocupada: () => _editando || _guardando,
    );
  }

  Future<void> _refrescarPerfil({bool silenciosa = false}) =>
      consultarUnaVez(() async {
        try {
          final usuario = await AuthService.instance.refrescarPerfil();
          if (!aceptarRecarga(silenciosa) || _editando) return;
          setState(() => _actualizarCampos(usuario));
        } on ApiException catch (error) {
          if (silenciosa) return;
          if (mounted) _showMessage(error.message);
        }
      });

  void _actualizarCampos(Usuario usuario) {
    _usuario = usuario;
    _correoController.text = usuario.correo;
    _telefonoController.text = usuario.telefono;
    _correoGuardado = usuario.correo;
    _telefonoGuardado = usuario.telefono;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).mostrarMensaje(message, tipo: TipoMensaje.error, sobreBarraPanel: false);
  }

  void _iniciarEdicion() {
    if (AuthService.instance.cambioGoogleEnCurso) return;
    setState(() => _editando = true);
  }

  void _cancelarEdicion() {
    setState(() {
      _correoController.text = _correoGuardado;
      _telefonoController.text = _telefonoGuardado;
      _editando = false;
    });
  }

  Future<void> _guardarPerfil() async {
    if (_guardando) return;
    FocusScope.of(context).unfocus();
    final correo = _correoController.text.trim().toLowerCase();
    final telefono = _telefonoController.text.trim();
    final cambiaCorreo = correo != _correoGuardado.trim().toLowerCase();
    final cambiaTelefono = telefono != _telefonoGuardado;
    final errorContacto =
        (cambiaCorreo ? profileEmailValidator(correo) : null) ??
        (cambiaTelefono || !cambiaCorreo
            ? (telefono.isEmpty
                  ? 'El teléfono es obligatorio'
                  : phoneValidator(telefono))
            : null);
    if (errorContacto != null) {
      _showMessage(errorContacto);
      return;
    }
    setState(() => _guardando = true);
    final auth = AuthService.instance;
    final revision = auth.revisionSesion;
    try {
      if (cambiaTelefono || !cambiaCorreo) {
        final usuario = await auth.actualizarTelefono(telefono);
        if (!mounted) return;
        setState(() => _actualizarCampos(usuario));
      }
      if (cambiaCorreo && mounted && revision == auth.revisionSesion) {
        setState(() => _guardando = false);
        await mostrarCambioCorreo(context, correo);
      }
      if (!mounted || revision != auth.revisionSesion) return;
      setState(() {
        _correoController.text = _correoGuardado;
        _editando = false;
      });
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  void dispose() {
    _correoController.dispose();
    _telefonoController.dispose();
    super.dispose();
  }

  Future<void> _cerrarSesion() async {
    await AuthService.instance.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  void _regresarAlPanel() {
    AuthService.instance.endStoreSession();
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pal.fondo(const Color(0xFFFAEBE4)),
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _EncabezadoPerfilCliente(nombre: _usuario?.nombre ?? ''),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _datosPersonales(),
                        const SizedBox(height: 10),
                        _datosContacto(),
                        const SizedBox(height: 10),
                        _preferencias(),
                        const SizedBox(height: 16),
                        _acciones(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: const AppBottomNav(currentIndex: 4),
    );
  }

  Widget _datosPersonales() => _TarjetaPerfilCliente(
    titulo: 'Datos personales',
    icono: Icons.person_outline,
    child: Column(
      children: [
        _DatoPerfilCliente(
          icono: Icons.person_outline,
          etiqueta: 'Nombre completo',
          valor: _usuario?.nombre ?? '',
          protegido: true,
        ),
        const _SeparadorPerfilCliente(),
        LayoutBuilder(
          builder: (context, constraints) {
            final documento = _usuario?.numeroDocumento.trim() ?? '';
            final tipo = _DatoPerfilCliente(
              icono: Icons.badge_outlined,
              etiqueta: 'Tipo de documento',
              valor: _usuario?.tipoDocumento ?? '',
            );
            final numero = _DatoPerfilCliente(
              icono: Icons.insert_drive_file_outlined,
              etiqueta: 'N.º de documento',
              valor: switch (documento.length) {
                0 => '',
                <= 4 => '••••',
                _ => '•••• ${documento.substring(documento.length - 4)}',
              },
              protegido: true,
            );
            final escala = MediaQuery.textScalerOf(context).scale(13) / 13;
            if (constraints.maxWidth < 278 * escala) {
              return Column(
                children: [tipo, const _SeparadorPerfilCliente(), numero],
              );
            }
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: tipo),
                  VerticalDivider(
                    width: 16,
                    indent: 4,
                    endIndent: 4,
                    color: context.pal.borde(_bordeInterior),
                  ),
                  Expanded(child: numero),
                ],
              ),
            );
          },
        ),
      ],
    ),
  );

  Widget _datosContacto() {
    final pal = context.pal;
    final telefono = _usuario?.telefono.trim() ?? '';
    final oculto = switch (telefono.length) {
      0 => '',
      < 7 => '••••',
      _ =>
        '${telefono.substring(0, 3)} ••• •${telefono.substring(telefono.length - 3)}',
    };
    return _TarjetaPerfilCliente(
      titulo: 'Datos de contacto',
      icono: Icons.email_outlined,
      accion: _editando
          ? null
          : OutlinedButton.icon(
              onPressed: _iniciarEdicion,
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Editar'),
              style: OutlinedButton.styleFrom(
                foregroundColor: pal.rojo(_rojoPerfil),
                side: BorderSide(color: pal.rojo(_rojoPerfil)),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                minimumSize: const Size(0, 36),
                textStyle: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_editando) ...[
            const SizedBox(height: 6),
            PerfilCampo(
              icono: Icons.email_outlined,
              etiqueta: 'Correo electrónico',
              controller: _correoController,
              keyboardType: TextInputType.emailAddress,
              maxLength: 60,
              editable: true,
              habilitado: !_guardando,
            ),
            PerfilCampo(
              icono: Icons.phone_outlined,
              etiqueta: 'Teléfono',
              controller: _telefonoController,
              keyboardType: TextInputType.phone,
              maxLength: 15,
              editable: true,
              habilitado: !_guardando,
              inputFormatters: profilePhoneFormatters(),
            ),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              children: [
                TextButton(
                  onPressed: _guardando ? null : _cancelarEdicion,
                  style: TextButton.styleFrom(
                    foregroundColor: pal.secundario(_secundarioPerfil),
                  ),
                  child: const Text('Cancelar'),
                ),
                FilledButton.icon(
                  onPressed: _guardando ? null : _guardarPerfil,
                  icon: _guardando
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check, size: 16),
                  label: Text(_guardando ? 'Guardando' : 'Guardar'),
                  style: FilledButton.styleFrom(
                    backgroundColor: pal.rojoBoton(_rojoPerfil),
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ] else ...[
            _DatoPerfilCliente(
              icono: Icons.email_outlined,
              etiqueta: 'Correo electrónico',
              valor: _usuario?.correo ?? '',
            ),
            const _SeparadorPerfilCliente(),
            _DatoPerfilCliente(
              icono: Icons.phone_outlined,
              etiqueta: 'Teléfono',
              valor: oculto,
            ),
          ],
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: CorreoPendientePerfil(bloqueado: _editando || _guardando),
          ),
        ],
      ),
    );
  }

  Widget _preferencias() => _TarjetaPerfilCliente(
    titulo: 'Preferencias y seguridad',
    icono: Icons.verified_user_outlined,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: ModoOscuroController.instance.interruptor,
          builder: (context, oscuro, _) {
            final pal = context.pal;
            return SwitchListTile(
              contentPadding: EdgeInsets.zero,
              minTileHeight: 52,
              secondary: const _IconoPerfilCliente(Icons.dark_mode_outlined),
              title: Text(
                'Modo oscuro',
                style: GoogleFonts.poppins(
                  color: pal.texto(_tintaPerfil),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                oscuro ? 'Activado' : 'Desactivado',
                style: GoogleFonts.poppins(
                  color: pal.secundario(_secundarioPerfil),
                  fontSize: 12,
                ),
              ),
              value: oscuro,
              onChanged: ModoOscuroController.instance.alternar,
              activeThumbColor: Colors.white,
              activeTrackColor: pal.rojoBoton(_rojoPerfil),
              inactiveThumbColor: pal.secundario(const Color(0xFF777777)),
              inactiveTrackColor: pal.campo(const Color(0xFFE5E5E5)),
              trackOutlineColor: const WidgetStatePropertyAll(
                Colors.transparent,
              ),
            );
          },
        ),
        TarjetaCuentaGoogle(
          bloqueada: _editando || _guardando,
          integrada: true,
          sobreBarraPanel: false,
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: BotonRevocarSesiones(
            bloqueado: _editando || _guardando,
            sobreBarraPanel: false,
          ),
        ),
      ],
    ),
  );

  Widget _acciones() {
    final pal = context.pal;
    final rojo = pal.rojo(_rojoPerfil);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: _cerrarSesion,
          icon: const Icon(Icons.logout, size: 18),
          label: const Text('Cerrar sesión'),
          style: _estiloAccion(
            frente: rojo,
            borde: rojo,
            peso: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          onPressed: () => Navigator.pushReplacement(
            context,
            noAnimationRoute(const MenuScreen()),
          ),
          icon: const Icon(Icons.arrow_back, size: 18),
          label: const Text('Volver al menú'),
          style: _estiloAccion(
            frente: pal.texto(_tintaPerfil),
            borde: pal.borde(const Color(0xFFD9C5BD)),
            fondo: pal.tarjeta(const Color(0xFFFFF9F5)),
            peso: FontWeight.w600,
          ),
        ),
        if (AuthService.instance.fromPanel) ...[
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: _regresarAlPanel,
            icon: const Icon(Icons.dashboard_outlined, size: 18),
            label: const Text('Regresar al panel'),
            style: _estiloAccion(
              frente: rojo,
              borde: rojo,
              peso: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }

  ButtonStyle _estiloAccion({
    required Color frente,
    required Color borde,
    required FontWeight peso,
    Color fondo = Colors.transparent,
  }) => OutlinedButton.styleFrom(
    foregroundColor: frente,
    backgroundColor: fondo,
    side: BorderSide(color: borde),
    minimumSize: const Size(0, 44),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    textStyle: GoogleFonts.poppins(fontSize: 14, fontWeight: peso),
  );
}
