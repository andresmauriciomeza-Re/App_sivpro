part of '../purchases_screen.dart';

const _recursosDelPerfil = {'usuarios', 'empleados', 'roles'};

/// Perfil del personal con los datos vigentes de la sesión.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key}) : _escuchaCambios = true;

  // Dentro del panel, Inicio refresca el perfil para todas sus rutas.
  const ProfileScreen._desdeInicio() : _escuchaCambios = false;

  final bool _escuchaCambios;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with VistaTiempoReal<ProfileScreen> {
  final _auth = AuthService.instance;
  late final TextEditingController _nameController;
  late final TextEditingController _documentController;
  late final TextEditingController _documentTypeController;
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;

  Usuario? _usuario;
  String _savedEmail = '';
  String _savedPhone = '';
  bool _editing = false;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    final usuario = AuthService.instance.usuario;
    _usuario = usuario;
    _nameController = TextEditingController(text: usuario?.nombre ?? '');
    _documentController = TextEditingController(
      text: usuario?.numeroDocumento ?? '',
    );
    _documentTypeController = TextEditingController(
      text: usuario?.tipoDocumento ?? '',
    );
    _emailController = TextEditingController(text: usuario?.correo ?? '');
    _phoneController = TextEditingController(text: usuario?.telefono ?? '');
    _savedEmail = _emailController.text;
    _savedPhone = _phoneController.text;
    ModoOscuroController.instance.cargar();
    _auth.addListener(_alCambiarPerfil);
    _refrescarPerfil();
    if (widget._escuchaCambios) {
      escucharCambios(
        _recursosDelPerfil,
        () => _refrescarPerfil(silenciosa: true),
        ocupada: () => _editing || _guardando,
      );
    }
  }

  void _alCambiarPerfil() {
    final usuario = _auth.usuario;
    if (usuario == null ||
        identical(usuario, _usuario) ||
        _editing ||
        _guardando) {
      return;
    }
    setState(() => _actualizarCampos(usuario));
  }

  Future<void> _refrescarPerfil({bool silenciosa = false}) =>
      consultarUnaVez(() async {
        try {
          await _auth.refrescarPerfil();
        } on ApiException catch (error) {
          if (mounted && !silenciosa) _showMessage(error.message);
        } catch (_) {
          if (mounted && !silenciosa) {
            _showMessage('No se pudo completar la operación.');
          }
        }
      });

  void _actualizarCampos(Usuario usuario) {
    _usuario = usuario;
    _nameController.text = usuario.nombre;
    _documentController.text = usuario.numeroDocumento;
    _documentTypeController.text = usuario.tipoDocumento;
    _emailController.text = usuario.correo;
    _phoneController.text = usuario.telefono;
    _savedEmail = usuario.correo;
    _savedPhone = usuario.telefono;
  }

  @override
  void dispose() {
    _auth.removeListener(_alCambiarPerfil);
    _nameController.dispose();
    _documentController.dispose();
    _documentTypeController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _startEditing() {
    if (AuthService.instance.cambioGoogleEnCurso) return;
    setState(() {
      _savedEmail = _emailController.text;
      _savedPhone = _phoneController.text;
      _editing = true;
    });
  }

  void _cancelEditing() {
    setState(() {
      _emailController.text = _savedEmail;
      _phoneController.text = _savedPhone;
      _editing = false;
    });
    _alCambiarPerfil();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).mostrarMensaje(message, tipo: TipoMensaje.error);
  }

  Future<void> _saveProfile() async {
    if (_guardando) return;
    FocusScope.of(context).unfocus();
    final email = _emailController.text.trim().toLowerCase();
    final phone = _phoneController.text.trim();
    final cambiaCorreo = email != _savedEmail.trim().toLowerCase();
    final cambiaTelefono = phone != _savedPhone;
    final errorContacto =
        (cambiaCorreo ? profileEmailValidator(email) : null) ??
        (cambiaTelefono || !cambiaCorreo ? profilePhoneValidator(phone) : null);
    if (errorContacto != null) {
      _showMessage(errorContacto);
      return;
    }
    setState(() => _guardando = true);
    final revision = _auth.revisionSesion;
    try {
      if (cambiaTelefono || !cambiaCorreo) {
        final usuario = await _auth.actualizarTelefono(phone);
        if (!mounted) return;
        setState(() => _actualizarCampos(usuario));
      }
      if (cambiaCorreo && mounted && revision == _auth.revisionSesion) {
        setState(() => _guardando = false);
        await mostrarCambioCorreo(context, email);
      }
      if (!mounted || revision != _auth.revisionSesion) return;
      setState(() {
        _emailController.text = _savedEmail;
        _editing = false;
      });
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (_) {
      if (mounted) _showMessage('No se pudo completar la operación.');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pal.fondoPanel,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: CuerpoConEncabezado(
                encabezado: _header(),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Mi Perfil',
                        style: GoogleFonts.montserrat(
                          color: context.pal.texto(AppColors.ink),
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Tu información de contacto',
                        style: GoogleFonts.poppins(
                          color: context.pal.secundario(AppColors.muted),
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _headerCard(),
                      const SizedBox(height: 12),
                      _fieldsCard(),
                      const SizedBox(height: 12),
                      ValueListenableBuilder<bool>(
                        valueListenable:
                            ModoOscuroController.instance.interruptor,
                        builder: (context, oscuro, _) => TarjetaModoOscuro(
                          oscuro: oscuro,
                          onChanged: ModoOscuroController.instance.alternar,
                        ),
                      ),
                      TarjetaCuentaGoogle(bloqueada: _editing || _guardando),
                      BotonRevocarSesiones(bloqueado: _editing || _guardando),
                      const SizedBox(height: 14),
                      _actions(),
                    ],
                  ),
                ),
              ),
            ),
            _bottomNavigation(context),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    final nombre = _usuario?.nombre ?? '';
    return AppHeader(title: 'La Sirena Pizza', initials: getInitials(nombre));
  }

  Widget _headerCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.pal.tarjeta(Colors.white),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: context.pal.borde(AppColors.profileCardBorder),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: context.pal.rojoBoton(AppColors.red),
            child: Text(
              getInitials(_usuario?.nombre ?? ''),
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontSize: 18,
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
                  _usuario?.nombre ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: context.pal.texto(AppColors.ink),
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _usuario?.rol ?? '',
                  style: GoogleFonts.poppins(
                    color: context.pal.secundario(AppColors.muted),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: _guardando
                ? null
                : (_editing ? _saveProfile : _startEditing),
            icon: _guardando
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : Icon(_editing ? Icons.check : Icons.edit_outlined, size: 16),
            label: Text(
              _guardando ? 'Guardando' : (_editing ? 'Guardar' : 'Editar'),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: context.pal.rojoBoton(AppColors.red),
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              textStyle: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fieldsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: context.pal.tarjeta(Colors.white),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: context.pal.borde(AppColors.profileCardBorder),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _field(
            icon: Icons.person_outline,
            label: 'Nombre completo',
            controller: _nameController,
            keyboardType: TextInputType.text,
            editable: false,
          ),
          const SizedBox(height: 14),
          _field(
            icon: Icons.badge_outlined,
            label: 'Número de documento',
            controller: _documentController,
            keyboardType: TextInputType.number,
            editable: false,
          ),
          const SizedBox(height: 14),
          _field(
            icon: Icons.badge_outlined,
            label: 'Tipo de documento',
            controller: _documentTypeController,
            keyboardType: TextInputType.text,
            editable: false,
          ),
          const SizedBox(height: 14),
          _field(
            icon: Icons.mail_outline,
            label: 'Correo electrónico',
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            editable: true,
          ),
          CorreoPendientePerfil(bloqueado: _editing || _guardando),
          const SizedBox(height: 14),
          _field(
            icon: Icons.phone_outlined,
            label: 'Número de teléfono',
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            editable: true,
            inputFormatters: profilePhoneFormatters(),
          ),
        ],
      ),
    );
  }

  Widget _field({
    required IconData icon,
    required String label,
    required TextEditingController controller,
    required TextInputType keyboardType,
    required bool editable,
    List<TextInputFormatter> inputFormatters = const [],
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              icon,
              color: context.pal.secundario(AppColors.profileLabelIcon),
              size: 16,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: GoogleFonts.poppins(
                color: context.pal.secundario(AppColors.profileLabel),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          enabled: _editing && editable,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          style: GoogleFonts.poppins(
            color: context.pal.texto(AppColors.ink),
            fontSize: 14.5,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: _editing && editable
                ? context.pal.borde(AppColors.profileFieldFillActive)
                : context.pal.campo(AppColors.profileFieldFill),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 13,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ],
    );
  }

  Widget _actions() {
    if (_editing) {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _guardando ? null : _cancelEditing,
          icon: const Icon(Icons.close, size: 16),
          label: const Text('Cancelar'),
          style: OutlinedButton.styleFrom(
            foregroundColor: context.pal.texto(AppColors.ink),
            side: BorderSide(color: context.pal.borde(AppColors.cardBorder)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.symmetric(vertical: 12),
            textStyle: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () =>
                Navigator.of(context).popUntil((route) => route.isFirst),
            icon: const Icon(Icons.arrow_back, size: 16),
            label: const Text('Volver al inicio'),
            style: OutlinedButton.styleFrom(
              foregroundColor: context.pal.texto(AppColors.profileLabel),
              backgroundColor: context.pal.campo(AppColors.buttonSoftBg),
              side: BorderSide.none,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              textStyle: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => _confirmSignOut(context),
            icon: const Icon(Icons.logout, size: 16),
            label: const Text('Cerrar sesión'),
            style: OutlinedButton.styleFrom(
              foregroundColor: context.pal.rojo(AppColors.red),
              side: BorderSide(color: context.pal.rojo(AppColors.logOutBorder)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              textStyle: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Center(
          child: Text(
            'La Sirena Pizza – S.I.V.PRO',
            style: GoogleFonts.poppins(
              color: context.pal.secundario(AppColors.muted),
              fontSize: 12,
            ),
          ),
        ),
      ],
    );
  }

  Widget _bottomNavigation(BuildContext context) =>
      const ModuleBottomNav(selected: 4);
}
