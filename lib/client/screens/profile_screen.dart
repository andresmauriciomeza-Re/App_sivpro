import 'package:material_ui/material_ui.dart';
import '../../shared/tiempo_real.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../auth/auth_service.dart';
import '../../network/api_exception.dart';
import '../../shared/presentacion_perfil.dart';
import '../../shared/modo_oscuro_controller.dart';
import '../../shared/tarjeta_cuenta_google.dart';
import '../../shared/tarjeta_modo_oscuro.dart';
import '../../shared/validators.dart';
import '../../theme/paleta_app.dart';
import '../../theme/tema_panel.dart';
import 'menu_screen.dart';
import '../../auth/login_screen.dart';
import '../widgets/bottom_nav.dart';
import '../../shared/mensaje_app.dart';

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
  static const Color splashRojo = Color(0xE6C32828);

  late final TextEditingController _nombreController;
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
    _nombreController = TextEditingController(text: usuario?.nombre ?? '');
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
    _nombreController.text = usuario.nombre;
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
    _nombreController.dispose();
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
      backgroundColor: context.pal.fondoPanel,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mi Perfil',
                style: GoogleFonts.montserrat(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: context.pal.texto(Colors.black87),
                ),
              ),
              const SizedBox(height: 12),
              PerfilIdentidad(
                nombre: _nombreController.text,
                rol: AuthService.instance.rol,
              ),
              const SizedBox(height: 12),
              _datosPersonales(),
              const SizedBox(height: 14),
              const PerfilTitulo('Configuración de la cuenta'),
              const SizedBox(height: 8),
              ValueListenableBuilder<bool>(
                valueListenable: ModoOscuroController.instance.interruptor,
                builder: (context, oscuro, _) => TarjetaModoOscuro(
                  oscuro: oscuro,
                  onChanged: ModoOscuroController.instance.alternar,
                  radio: 16,
                ),
              ),
              const SizedBox(height: 8),
              TarjetaCuentaGoogle(
                bloqueada: _editando || _guardando,
                radio: 16,
                sobreBarraPanel: false,
              ),
              BotonRevocarSesiones(
                bloqueado: _editando || _guardando,
                sobreBarraPanel: false,
              ),
              const SizedBox(height: 20),

              if (_editando) ...[
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _guardando ? null : _cancelarEdicion,
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              if (AuthService.instance.fromPanel) ...[
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _regresarAlPanel,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.pal.rojo(splashRojo),
                      side: BorderSide(color: context.pal.rojo(splashRojo)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.dashboard_outlined, size: 16),
                    label: Text(
                      'Regresar al panel',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pushReplacement(
                        context,
                        noAnimationRoute(const MenuScreen()),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.pal.texto(Colors.black87),
                      side: BorderSide(
                        color: context.pal.borde(Colors.black12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.arrow_back, size: 16),
                    label: Text(
                      'Volver al menú',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _cerrarSesion,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.pal.rojo(splashRojo),
                      side: BorderSide(
                        color: context.pal.borde(Colors.black12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.logout, size: 16),
                    label: Text(
                      'Cerrar sesión',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const AppBottomNav(currentIndex: 4),
    );
  }

  Widget _datosPersonales() => PerfilTarjeta(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const PerfilTitulo('Información personal'),
            PerfilAccionEdicion(
              editando: _editando,
              guardando: _guardando,
              alEditar: _iniciarEdicion,
              alGuardar: _guardarPerfil,
            ),
          ],
        ),
        const SizedBox(height: 6),
        PerfilCampo(
          icono: Icons.person_outline,
          etiqueta: 'Nombre',
          valor: _nombreController.text,
        ),
        PerfilCampo(
          icono: Icons.badge_outlined,
          etiqueta: 'Tipo de documento',
          valor: _usuario?.tipoDocumento ?? '',
        ),
        PerfilCampo(
          icono: Icons.badge_outlined,
          etiqueta: 'Número de documento',
          valor: _usuario?.numeroDocumento ?? '',
        ),
        PerfilCampo(
          icono: Icons.email_outlined,
          etiqueta: 'Correo electrónico',
          controller: _correoController,
          keyboardType: TextInputType.emailAddress,
          maxLength: 60,
          editable: true,
          habilitado: _editando && !_guardando,
        ),
        CorreoPendientePerfil(bloqueado: _editando || _guardando),
        PerfilCampo(
          icono: Icons.phone_outlined,
          etiqueta: 'Teléfono',
          controller: _telefonoController,
          keyboardType: TextInputType.phone,
          maxLength: 15,
          editable: true,
          habilitado: _editando && !_guardando,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(15),
          ],
        ),
      ],
    ),
  );
}
