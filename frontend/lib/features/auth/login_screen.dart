import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api_client.dart';
import '../../core/auth_storage.dart';
import '../../core/theme.dart';
import '../../core/widgets/torogo_wordmark.dart';
import '../../models/user.dart';
import 'auth_repository.dart';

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
  bool _showPassword = false;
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
      _showPassword = false;
      _password.clear();
      _confirmation.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final overlay = _registering
        ? SystemUiOverlayStyle.dark
        : SystemUiOverlayStyle.light;
    return Theme(
      data: AppTheme.client(Theme.of(context)),
      child: PopScope(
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
          child: Scaffold(
            backgroundColor: _registering ? Colors.white : AppTheme.brandNavy,
            body: _registering ? _registerPage() : _loginPage(),
          ),
        ),
      ),
    );
  }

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
                      child: _form([
                        const Text(
                          'Entrá a tu cuenta',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -.4,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _emailField(),
                        const SizedBox(height: 12),
                        _passwordField(),
                        ..._errorAndSubmit('Entrar'),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _loading ? null : _switchMode,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(64, 52),
                          ),
                          child: const Text('Crear cuenta nueva'),
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: _loading ? null : widget.onSkip,
                          style: TextButton.styleFrom(
                            foregroundColor: AppTheme.inkMuted,
                            minimumSize: const Size(64, 48),
                          ),
                          iconAlignment: IconAlignment.end,
                          icon: const Icon(Icons.chevron_right, size: 20),
                          label: const Text('Ver restaurantes sin cuenta'),
                        ),
                      ]),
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
                icon: const Icon(Icons.arrow_back),
              ),
              const Expanded(child: Center(child: ToroGoWordmark())),
              const SizedBox(width: 48),
            ],
          ),
          const SizedBox(height: 28),
          const Text(
            'Creá tu cuenta',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              letterSpacing: -.7,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Para pedir y seguir tu comida hasta la puerta.',
            style: TextStyle(color: AppTheme.inkMuted, fontSize: 15),
          ),
          const SizedBox(height: 20),
          _Field(
            controller: _name,
            label: 'Tu nombre',
            hint: '¿Cómo te llamás?',
            enabled: !_loading,
            keyboardType: TextInputType.name,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            maxLength: 255,
            validator: (value) =>
                (value ?? '').trim().isEmpty ? 'Escribí tu nombre.' : null,
          ),
          const SizedBox(height: 12),
          _emailField(),
          const SizedBox(height: 12),
          _passwordField(),
          const SizedBox(height: 12),
          _Field(
            controller: _confirmation,
            label: 'Repetí la contraseña',
            hint: 'Una vez más',
            enabled: !_loading,
            obscure: !_showPassword,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            suffix: _passwordToggle(),
            validator: (value) {
              if ((value ?? '').isEmpty) {
                return 'Repetí tu contraseña.';
              }
              return value != _password.text
                  ? 'Las contraseñas no coinciden.'
                  : null;
            },
          ),
          ..._errorAndSubmit('Crear mi cuenta'),
          const SizedBox(height: 12),
          TextButton(
            onPressed: _loading ? null : _switchMode,
            style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
            child: const Text('¿Ya tenés cuenta? Entrá'),
          ),
        ]),
      ),
    ),
  );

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

  Widget _emailField() => _Field(
    controller: _email,
    label: 'Correo electrónico',
    hint: 'tu@correo.com',
    enabled: !_loading,
    maxLength: 255,
    keyboardType: TextInputType.emailAddress,
    textInputAction: TextInputAction.next,
    autofillHints: const [AutofillHints.email],
    validator: (value) {
      final email = (value ?? '').trim();
      if (email.isEmpty) {
        return 'Escribí tu correo.';
      }
      if (!email.contains('@') || !email.contains('.')) {
        return 'Ese correo no parece válido.';
      }
      return null;
    },
  );

  Widget _passwordField() => _Field(
    controller: _password,
    label: 'Contraseña',
    hint: 'Tu contraseña',
    helper: _registering ? 'Al menos 8 caracteres' : null,
    enabled: !_loading,
    obscure: !_showPassword,
    textInputAction: _registering ? TextInputAction.next : TextInputAction.done,
    autofillHints: [
      _registering ? AutofillHints.newPassword : AutofillHints.password,
    ],
    onSubmitted: _registering ? null : (_) => _submit(),
    suffix: _passwordToggle(),
    validator: (value) {
      if ((value ?? '').isEmpty) {
        return 'Escribí tu contraseña.';
      }
      if (_registering && value!.runes.length < 8) {
        return 'Usá al menos 8 caracteres.';
      }
      return null;
    },
  );

  Widget _passwordToggle() => IconButton(
    onPressed: _loading
        ? null
        : () => setState(() => _showPassword = !_showPassword),
    tooltip: _showPassword ? 'Ocultar contraseña' : 'Mostrar contraseña',
    icon: Icon(
      _showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
      color: AppTheme.inkMuted,
      size: 22,
    ),
  );

  List<Widget> _errorAndSubmit(String label) => [
    if (_error case final error?) ...[
      const SizedBox(height: 14),
      Semantics(
        liveRegion: true,
        child: Text(
          error,
          style: const TextStyle(
            color: AppTheme.coralDeep,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ],
    const SizedBox(height: 18),
    FilledButton(
      onPressed: _loading ? null : _submit,
      child: Text(_loading ? 'Un momento…' : label),
    ),
  ];
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.hint,
    required this.enabled,
    required this.validator,
    this.suffix,
    this.helper,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.onSubmitted,
    this.maxLength,
  });
  final TextEditingController controller;
  final String label;
  final String hint;
  final String? helper;
  final bool enabled;
  final bool obscure;
  final FormFieldValidator<String> validator;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<String>? autofillHints;
  final Widget? suffix;
  final ValueChanged<String>? onSubmitted;
  final int? maxLength;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    enabled: enabled,
    obscureText: obscure,
    keyboardType: keyboardType,
    textInputAction: textInputAction,
    autofillHints: autofillHints,
    onFieldSubmitted: onSubmitted,
    validator: validator,
    maxLength: maxLength,
    autocorrect: false,
    enableSuggestions: !obscure,
    style: const TextStyle(color: AppTheme.ink, fontSize: 16),
    // UnderlineInputBorder deja la etiqueta dentro del cuadro, no en su borde.
    decoration: InputDecoration(
      counterText: '',
      labelText: label,
      hintText: hint,
      helperText: helper,
      errorMaxLines: 3,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      suffixIcon: suffix,
      border: _border(BorderSide.none),
      enabledBorder: _border(BorderSide.none),
      disabledBorder: _border(BorderSide.none),
      focusedBorder: _border(const BorderSide(color: AppTheme.ink, width: 2)),
      errorBorder: _border(const BorderSide(color: AppTheme.coralDeep)),
      focusedErrorBorder: _border(
        const BorderSide(color: AppTheme.coralDeep, width: 2),
      ),
    ),
  );

  static InputBorder _border(BorderSide side) => UnderlineInputBorder(
    borderRadius: const BorderRadius.all(Radius.circular(14)),
    borderSide: side,
  );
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
