import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api_client.dart';
import '../../core/app_icons.dart';
import '../../core/auth_storage.dart';
import '../../core/theme.dart';
import '../../core/widgets/torogo_wordmark.dart';
import '../../core/widgets/web_layout.dart';
import '../../models/user.dart';
import 'auth_field.dart';
import 'auth_repository.dart';
import 'recover_password_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    required this.onAuthenticated,
    required this.onSkip,
    this.repository,
    super.key,
  });
  final ValueChanged<User> onAuthenticated;
  final VoidCallback onSkip;
  final AuthRepository? repository;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _confirmation = TextEditingController();
  late final AuthRepository _repository;
  bool _loading = false;
  bool _registering = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _repository =
        widget.repository ?? AuthRepository(ApiClient(), AuthStorage());
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) {
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = _registering
          ? await _repository.register(
              name: _name.text.trim(),
              email: _email.text.trim(),
              password: _password.text,
              passwordConfirmation: _confirmation.text,
            )
          : await _repository.login(
              email: _email.text.trim(),
              password: _password.text,
            );
      if (!mounted) {
        return;
      }
      widget.onAuthenticated(result.user);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _error = error.message);
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  void _switchMode() {
    if (_loading) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      // Formulario nuevo: sin errores viejos y conservando el correo escrito.
      _formKey = GlobalKey<FormState>();
      _registering = !_registering;
      _error = null;
      _password.clear();
      _confirmation.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final overlay = _registering
        ? SystemUiOverlayStyle.dark
        : SystemUiOverlayStyle.light;
    return PopScope(
      // Atrás en «Crear cuenta» vuelve a «Entrar» en vez de cerrar la app.
      canPop: !_registering,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _switchMode();
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlay.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.white,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        child: isWide(context)
            ? _webPage()
            : Scaffold(
                backgroundColor: _registering
                    ? Colors.white
                    : AppTheme.brandNavy,
                body: _registering ? _registerPage() : _loginPage(),
              ),
      ),
    );
  }

  /// En computadora: la foto a un lado y el formulario al otro.
  Widget _webPage() => Scaffold(
    backgroundColor: Colors.white,
    appBar: WebBar(
      onHome: _loading ? () {} : widget.onSkip,
      actions: [
        TextButton(
          onPressed: _loading ? null : widget.onSkip,
          child: const Text('Ver restaurantes sin cuenta'),
        ),
      ],
    ),
    body: Padding(
      padding: pageSides(context) + const EdgeInsets.symmetric(vertical: 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _photo()),
          const SizedBox(width: 32),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: _registering ? 520 : 440,
                  ),
                  child: _form(
                    _registering
                        ? _registerFields(wide: true)
                        : _loginFields(wide: true),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _photo() => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(26),
      image: const DecorationImage(
        image: AssetImage('assets/entrar-pupusas.webp'),
        fit: BoxFit.cover,
      ),
    ),
    child: Container(
      padding: const EdgeInsets.all(36),
      alignment: Alignment.bottomLeft,
      // Más oscuro abajo, donde va el texto.
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [.35, .75],
          colors: [Color(0x000F0A06), Color(0xCC0F0A06)],
        ),
      ),
      // Se encoge si no cabe: una tablet baja con el teclado abierto.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _registering
                  ? 'Tu comida,\nhasta la puerta.'
                  : 'Pedí cerca.\nComé rico.',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 44,
                height: 1.1,
                fontWeight: FontWeight.w800,
                letterSpacing: -1.4,
              ),
            ),
            if (_registering)
              for (final (icon, text) in const [
                (AppIcons.store, 'Pedí a los negocios de tu zona'),
                (AppIcons.place, 'Seguí tu pedido en el mapa'),
                (AppIcons.cash, 'Pagá en efectivo al recibir'),
              ])
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, color: AppTheme.brandYellow, size: 22),
                      const SizedBox(width: 12),
                      Text(
                        text,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    ),
  );

  Widget _title(String text, double size) => Text(
    text,
    style: TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w800,
      letterSpacing: -size / 40,
    ),
  );

  Widget _subtitle(String text) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text(
      text,
      style: const TextStyle(color: AppTheme.inkMuted, fontSize: 15),
    ),
  );

  Widget _loginPage() => SafeArea(
    bottom: false,
    child: LayoutBuilder(
      builder: (context, constraints) {
        // Las alas ceden su espacio en pantallas bajas y con el teclado abierto.
        final wings = (constraints.maxHeight - 640).clamp(0.0, 155.0);
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: _centered(
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const ToroGoWordmark(color: Colors.white),
                      const SizedBox(height: 28),
                      if (wings >= 60) ...[
                        CustomPaint(
                          size: Size(wings * 2, wings),
                          painter: const _WingsPainter(),
                        ),
                        const SizedBox(height: 28),
                      ],
                      const Text(
                        'Pedí cerca. Comé rico.',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 32,
                          height: 1.19,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SliverFillRemaining(
              hasScrollBody: false,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: SafeArea(
                  top: false,
                  child: _centered(
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 26, 20, 16),
                      child: _form(_loginFields()),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _registerPage() => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: _centered(
        _form([
          Row(
            children: [
              IconButton.filled(
                onPressed: _loading ? null : _switchMode,
                tooltip: 'Volver a entrar',
                style: IconButton.styleFrom(
                  backgroundColor: AppTheme.fill,
                  foregroundColor: AppTheme.ink,
                  minimumSize: const Size.square(48),
                ),
                icon: const Icon(AppIcons.back),
              ),
              const Expanded(child: Center(child: ToroGoWordmark())),
              const SizedBox(width: 48),
            ],
          ),
          const SizedBox(height: 28),
          ..._registerFields(),
        ]),
      ),
    ),
  );

  List<Widget> _loginFields({bool wide = false}) => [
    _title('Entrá a tu cuenta', wide ? 32 : 22),
    if (wide) _subtitle('Para pedir y seguir tu comida hasta la puerta.'),
    SizedBox(height: wide ? 24 : 16),
    _emailField(),
    const SizedBox(height: 12),
    _passwordField(),
    Align(
      alignment: Alignment.centerRight,
      child: TextButton(
        onPressed: _loading ? null : _recover,
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFFB53A22),
          minimumSize: const Size(64, 48),
          padding: EdgeInsets.zero,
        ),
        child: const Text('¿Olvidaste tu contraseña?'),
      ),
    ),
    ..._errorAndSubmit('Entrar'),
    const SizedBox(height: 12),
    OutlinedButton(
      onPressed: _loading ? null : _switchMode,
      style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52)),
      child: const Text('Crear cuenta nueva'),
    ),
    // En computadora ese enlace está en la barra de arriba.
    if (!wide) ...[
      const SizedBox(height: 8),
      TextButton.icon(
        onPressed: _loading ? null : widget.onSkip,
        style: TextButton.styleFrom(
          foregroundColor: AppTheme.inkMuted,
          minimumSize: const Size(64, 48),
        ),
        iconAlignment: IconAlignment.end,
        icon: const Icon(AppIcons.chevronRight, size: 20),
        label: const Text('Ver restaurantes sin cuenta'),
      ),
    ],
  ];

  List<Widget> _registerFields({bool wide = false}) {
    final confirmation = AuthField.password(
      controller: _confirmation,
      label: 'Repetí la contraseña',
      hint: 'Una vez más',
      enabled: !_loading,
      isNew: true,
      onSubmitted: (_) => _submit(),
      validator: (value) {
        if ((value ?? '').isEmpty) {
          return 'Repetí tu contraseña.';
        }
        return value != _password.text ? 'Las contraseñas no coinciden.' : null;
      },
    );
    return [
      _title('Creá tu cuenta', wide ? 32 : 28),
      _subtitle('Para pedir y seguir tu comida hasta la puerta.'),
      const SizedBox(height: 20),
      AuthField(
        controller: _name,
        label: 'Tu nombre',
        hint: '¿Cómo te llamás?',
        enabled: !_loading,
        keyboardType: TextInputType.name,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.name],
        maxLength: 255,
        validator: (value) => (value ?? '').trim().runes.length < 2
            ? 'Escribí tu nombre, con al menos 2 letras.'
            : null,
      ),
      const SizedBox(height: 12),
      _emailField(),
      const SizedBox(height: 12),
      if (wide)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: [
            Expanded(child: _passwordField()),
            Expanded(child: confirmation),
          ],
        )
      else ...[
        _passwordField(),
        const SizedBox(height: 12),
        confirmation,
      ],
      ..._errorAndSubmit('Crear mi cuenta'),
      const SizedBox(height: 12),
      TextButton(
        onPressed: _loading ? null : _switchMode,
        style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
        child: const Text('¿Ya tenés cuenta? Entrá'),
      ),
    ];
  }

  Widget _centered(Widget child) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );

  Widget _form(List<Widget> children) => AutofillGroup(
    child: Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );

  Widget _emailField() =>
      AuthField.email(controller: _email, enabled: !_loading);

  Widget _passwordField() => AuthField.password(
    controller: _password,
    helper: _registering ? 'Al menos 8 caracteres' : null,
    enabled: !_loading,
    isNew: _registering,
    textInputAction: _registering ? TextInputAction.next : TextInputAction.done,
    onSubmitted: _registering ? null : (_) => _submit(),
  );

  Future<void> _recover() async {
    final user = await Navigator.push<User>(
      context,
      MaterialPageRoute(
        builder: (_) => RecoverPasswordScreen(
          repository: _repository,
          email: _email.text.trim(),
        ),
      ),
    );
    if (user != null && mounted) {
      widget.onAuthenticated(user);
    }
  }

  List<Widget> _errorAndSubmit(String label) => [
    if (_error case final error?) ...[
      const SizedBox(height: 14),
      AuthError(error),
    ],
    const SizedBox(height: 18),
    FilledButton(
      onPressed: _loading ? null : _submit,
      child: Text(_loading ? 'Un momento…' : label),
    ),
  ];
}

/// Las alas del torogoz, con los mismos trazos del icono de la app.
class _WingsPainter extends CustomPainter {
  const _WingsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 190);
    canvas.translate(-33.2, -84);
    canvas.drawPath(
      Path()
        ..moveTo(33.219, 139.382)
        ..cubicTo(44.310, 116.847, 55.400, 92.814, 66.491, 88.161)
        ..cubicTo(77.435, 83.465, 88.380, 84.631, 99.325, 85.097)
        ..cubicTo(121.214, 86.614, 143.104, 96.466, 164.993, 112.240)
        ..lineTo(164.993, 112.677)
        ..cubicTo(121.068, 106.401, 77.144, 102.324, 33.219, 140.258)
        ..close()
        ..moveTo(72.620, 171.341)
        ..cubicTo(85.170, 151.264, 97.720, 133.691, 110.270, 125.811)
        ..cubicTo(122.820, 120.273, 135.369, 123.380, 147.919, 123.184)
        ..cubicTo(173.019, 123.233, 198.119, 125.925, 223.219, 128.000)
        ..lineTo(223.219, 128.438)
        ..cubicTo(198.119, 131.574, 173.019, 135.082, 147.919, 141.134)
        ..cubicTo(122.820, 146.231, 97.720, 154.501, 72.620, 171.779)
        ..close(),
      Paint()..color = AppTheme.brandYellow,
    );
  }

  @override
  bool shouldRepaint(_WingsPainter oldDelegate) => false;
}
