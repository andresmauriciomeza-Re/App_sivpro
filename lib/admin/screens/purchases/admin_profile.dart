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
    _emailController.text = usuario.correo;
    _phoneController.text = usuario.telefono;
    _savedEmail = usuario.correo;
    _savedPhone = usuario.telefono;
  }

  @override
  void dispose() {
    _auth.removeListener(_alCambiarPerfil);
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
      backgroundColor: context.pal.fondo(const Color(0xFFFAEBE4)),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 5,
                              height: 27,
                              margin: const EdgeInsetsDirectional.only(
                                start: 3,
                                end: 10,
                              ),
                              decoration: BoxDecoration(
                                color: context.pal.rojo(_rojoPerfilPersonal),
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            Expanded(
                              child: Semantics(
                                header: true,
                                child: Text(
                                  'Mi Perfil',
                                  style: GoogleFonts.montserrat(
                                    color: context.pal.texto(
                                      _tintaPerfilPersonal,
                                    ),
                                    fontSize: 25,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _IdentidadPerfilPersonal(
                          nombre: _usuario?.nombre ?? '',
                          rol: _usuario?.userRole,
                        ),
                        const SizedBox(height: 12),
                        _datosPersonales(),
                        const SizedBox(height: 10),
                        _datosContacto(context),
                        const SizedBox(height: 10),
                        _preferencias(),
                        if (!_editing) ...[
                          const SizedBox(height: 12),
                          _acciones(context),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const ModuleBottomNav(selected: 4),
          ],
        ),
      ),
    );
  }

  Widget _datosPersonales() => _TarjetaPerfilPersonal(
    titulo: 'Datos personales',
    icono: Icons.person_outline,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DatoPerfilPersonal(
          icono: Icons.person_outline,
          etiqueta: 'Nombre completo',
          valor: _usuario?.nombre ?? '',
          protegido: true,
        ),
        const _SeparadorPerfilPersonal(),
        LayoutBuilder(
          builder: (context, constraints) {
            final tipo = _DatoPerfilPersonal(
              icono: Icons.badge_outlined,
              etiqueta: 'Tipo de documento',
              valor: _usuario?.tipoDocumento ?? '',
              protegido: true,
            );
            final numero = _DatoPerfilPersonal(
              icono: Icons.insert_drive_file_outlined,
              etiqueta: 'N.º de documento',
              valor: _usuario?.numeroDocumento ?? '',
              protegido: true,
            );
            final escala = MediaQuery.textScalerOf(context).scale(13) / 13;
            if (constraints.maxWidth < 285 * escala) {
              return Column(
                children: [tipo, const _SeparadorPerfilPersonal(), numero],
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
                    color: context.pal.borde(_bordePerfilPersonal),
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

  Widget _datosContacto(BuildContext context) {
    final pal = context.pal;
    final rojo = pal.rojo(_rojoPerfilPersonal);
    final estiloAccion = GoogleFonts.poppins(
      fontSize: 13,
      fontWeight: FontWeight.w600,
    );
    return _TarjetaPerfilPersonal(
      titulo: 'Datos de contacto',
      icono: Icons.mail_outline,
      accion: _editing
          ? null
          : OutlinedButton.icon(
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Editar'),
              onPressed: _startEditing,
              style: OutlinedButton.styleFrom(
                foregroundColor: rojo,
                side: BorderSide(color: rojo),
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                textStyle: estiloAccion,
              ),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_editing) ...[
            _campoContacto(
              context,
              controller: _emailController,
              etiqueta: 'Correo electrónico',
              icono: Icons.mail_outline,
              tipo: TextInputType.emailAddress,
            ),
            const SizedBox(height: 10),
            _campoContacto(
              context,
              controller: _phoneController,
              etiqueta: 'Número de teléfono',
              icono: Icons.phone_outlined,
              tipo: TextInputType.phone,
              formatos: profilePhoneFormatters(),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              children: [
                TextButton(
                  onPressed: _guardando ? null : _cancelEditing,
                  style: TextButton.styleFrom(
                    foregroundColor: pal.secundario(AppColors.muted),
                    textStyle: estiloAccion,
                  ),
                  child: const Text('Cancelar'),
                ),
                FilledButton.icon(
                  onPressed: _guardando ? null : _saveProfile,
                  icon: _guardando
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check, size: 17),
                  label: Text(_guardando ? 'Guardando' : 'Guardar'),
                  style: FilledButton.styleFrom(
                    backgroundColor: pal.rojoBoton(_rojoPerfilPersonal),
                    foregroundColor: Colors.white,
                    textStyle: estiloAccion,
                  ),
                ),
              ],
            ),
          ] else ...[
            _DatoPerfilPersonal(
              icono: Icons.mail_outline,
              etiqueta: 'Correo electrónico',
              valor: _usuario?.correo ?? '',
            ),
            const _SeparadorPerfilPersonal(),
            _DatoPerfilPersonal(
              icono: Icons.phone_outlined,
              etiqueta: 'Teléfono',
              valor: _usuario?.telefono ?? '',
            ),
          ],
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: CorreoPendientePerfil(bloqueado: _editing || _guardando),
          ),
        ],
      ),
    );
  }

  Widget _campoContacto(
    BuildContext context, {
    required TextEditingController controller,
    required String etiqueta,
    required IconData icono,
    required TextInputType tipo,
    List<TextInputFormatter> formatos = const [],
  }) {
    final pal = context.pal;
    final rojo = pal.rojo(_rojoPerfilPersonal);
    final borde = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: pal.borde(AppColors.profileCardBorder)),
    );
    return TextField(
      controller: controller,
      enabled: !_guardando,
      keyboardType: tipo,
      inputFormatters: formatos,
      style: GoogleFonts.poppins(
        color: pal.texto(_tintaPerfilPersonal),
        fontSize: 14,
      ),
      decoration: InputDecoration(
        labelText: etiqueta,
        labelStyle: TextStyle(color: pal.secundario(AppColors.muted)),
        prefixIcon: Icon(icono, size: 19, color: rojo),
        border: borde,
        enabledBorder: borde,
        disabledBorder: borde,
        focusedBorder: borde.copyWith(borderSide: BorderSide(color: rojo)),
      ),
    );
  }

  Widget _preferencias() => _TarjetaPerfilPersonal(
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
              secondary: _IconoPerfilPersonal(
                oscuro ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              ),
              title: Text(
                'Modo oscuro',
                style: GoogleFonts.poppins(
                  color: pal.texto(_tintaPerfilPersonal),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                oscuro ? 'Activado' : 'Desactivado',
                style: GoogleFonts.poppins(
                  color: pal.secundario(AppColors.muted),
                  fontSize: 12,
                ),
              ),
              value: oscuro,
              onChanged: ModoOscuroController.instance.alternar,
              activeThumbColor: Colors.white,
              activeTrackColor: pal.rojoBoton(_rojoPerfilPersonal),
              inactiveTrackColor: pal.campo(const Color(0xFFE8E6E4)),
              trackOutlineColor: const WidgetStatePropertyAll(
                Colors.transparent,
              ),
            );
          },
        ),
        TarjetaCuentaGoogle(bloqueada: _editing || _guardando, integrada: true),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: BotonRevocarSesiones(bloqueado: _editing || _guardando),
        ),
      ],
    ),
  );

  Widget _acciones(BuildContext context) {
    final pal = context.pal;
    final rojo = pal.rojo(_rojoPerfilPersonal);
    final estilo = GoogleFonts.poppins(
      fontSize: 13,
      fontWeight: FontWeight.w600,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: () => _confirmSignOut(context),
          icon: const Icon(Icons.logout, size: 18),
          label: const Text('Cerrar sesión'),
          style: OutlinedButton.styleFrom(
            foregroundColor: rojo,
            side: BorderSide(color: rojo),
            minimumSize: const Size(0, 44),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            textStyle: estilo,
          ),
        ),
        TextButton.icon(
          onPressed: () => navigateToBottomModule(context, 0),
          icon: const Icon(Icons.arrow_back, size: 16),
          label: const Text('Volver al inicio'),
          style: TextButton.styleFrom(
            foregroundColor: pal.secundario(AppColors.muted),
            minimumSize: const Size(0, 48),
            textStyle: estilo,
          ),
        ),
      ],
    );
  }
}

const _rojoProfundoPerfilPersonal = Color(0xFF991B1B);
const _rojoPerfilPersonal = Color(0xFFC32828);
const _tintaPerfilPersonal = Color(0xFF241919);
const _bordePerfilPersonal = Color(0xFFF0E5E1);

class _IdentidadPerfilPersonal extends StatelessWidget {
  const _IdentidadPerfilPersonal({required this.nombre, required this.rol});

  final String nombre;
  final UserRole? rol;

  @override
  Widget build(BuildContext context) {
    final cargo = switch (rol) {
      UserRole.admin => 'Administrador',
      UserRole.empleado => 'Empleado',
      _ => null,
    };
    final esquinas = BorderRadius.circular(18);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: esquinas,
        boxShadow: [
          BoxShadow(
            color: context.pal.sombra(const Color(0x26991B1B)),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: esquinas,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.centerStart,
              end: AlignmentDirectional.centerEnd,
              colors: [_rojoProfundoPerfilPersonal, _rojoPerfilPersonal],
            ),
          ),
          child: Stack(
            children: [
              const PositionedDirectional(
                bottom: -104,
                end: -96,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0x19FFFFFF),
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox.square(dimension: 210),
                ),
              ),
              const PositionedDirectional(
                bottom: -170,
                end: -8,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0x24991B1B),
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox.square(dimension: 244),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: IntrinsicHeight(
                  child: Row(
                    children: [
                      ExcludeSemantics(
                        child: CircleAvatar(
                          radius: 34,
                          backgroundColor: const Color(0xFFFFEBDA),
                          child: SizedBox(
                            width: 52,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                getInitials(nombre),
                                style: GoogleFonts.montserrat(
                                  color: _rojoProfundoPerfilPersonal,
                                  fontSize: 26,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const VerticalDivider(
                        width: 28,
                        indent: 3,
                        endIndent: 3,
                        color: Color(0x59FFFFFF),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'La Sirena Pizza',
                              style: GoogleFonts.poppins(
                                color: const Color(0xFFFFEBDA),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              nombre,
                              style: GoogleFonts.montserrat(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (cargo != null) ...[
                              const SizedBox(height: 6),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: const Color(0x26FFFFFF),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.person_outline,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          cargo,
                                          style: GoogleFonts.poppins(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TarjetaPerfilPersonal extends StatelessWidget {
  const _TarjetaPerfilPersonal({
    required this.titulo,
    required this.child,
    required this.icono,
    this.accion,
  });

  final String titulo;
  final Widget child;
  final IconData icono;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      decoration: BoxDecoration(
        color: pal.tarjeta(Colors.white),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: pal.borde(const Color(0xFFF1E2DE))),
        boxShadow: [
          BoxShadow(
            color: pal.sombra(const Color(0x0E5C2722)),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 29,
                  height: 29,
                  decoration: BoxDecoration(
                    color: pal.rojoSuave(const Color(0xFFFCE5E3)),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    icono,
                    color: pal.rojo(_rojoPerfilPersonal),
                    size: 19,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      titulo,
                      style: GoogleFonts.montserrat(
                        color: pal.texto(_tintaPerfilPersonal),
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                if (accion case final accion?) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: accion,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),
            child,
          ],
        ),
      ),
    );
  }
}

class _DatoPerfilPersonal extends StatelessWidget {
  const _DatoPerfilPersonal({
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
    final secundario = pal.secundario(AppColors.muted);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          _IconoPerfilPersonal(icono),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  etiqueta,
                  style: GoogleFonts.poppins(color: secundario, fontSize: 12),
                ),
                Text(
                  valor.trim().isEmpty ? '—' : valor,
                  style: GoogleFonts.poppins(
                    color: pal.texto(_tintaPerfilPersonal),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (protegido) ...[
            const SizedBox(width: 4),
            Tooltip(
              message: 'Solo lectura',
              child: Icon(Icons.lock_outline, color: secundario, size: 14),
            ),
          ],
        ],
      ),
    );
  }
}

class _IconoPerfilPersonal extends StatelessWidget {
  const _IconoPerfilPersonal(this.icono);

  final IconData icono;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 16,
    backgroundColor: context.pal.rojoSuave(const Color(0xFFFCE5E3)),
    child: Icon(icono, color: context.pal.rojo(_rojoPerfilPersonal), size: 17),
  );
}

class _SeparadorPerfilPersonal extends StatelessWidget {
  const _SeparadorPerfilPersonal();

  @override
  Widget build(BuildContext context) =>
      Divider(height: 1, color: context.pal.borde(_bordePerfilPersonal));
}
