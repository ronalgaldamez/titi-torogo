import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_icons.dart';
import '../../core/theme.dart';
import '../../core/widgets/code_boxes.dart';
import '../../models/user.dart';
import '../shared/help_screen.dart';
import 'auth_field.dart';
import 'auth_repository.dart';

/// Recupera la contraseña en dos pasos: el correo, y el código con la clave
/// nueva. Se cierra devolviendo el [User] que quedó con la sesión abierta.
class RecoverPasswordScreen extends StatefulWidget {
  const RecoverPasswordScreen({
    required this.repository,
    this.email = '',
    super.key,
  });
  final AuthRepository repository;

  /// Lo que ya había escrito en «Entrar».
  final String email;

  @override
  State<RecoverPasswordScreen> createState() => _RecoverPasswordScreenState();
}

class _RecoverPasswordScreenState extends State<RecoverPasswordScreen> {
  /// El servidor acepta un código por minuto para cada correo.
  static const _wait = 60;

  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _password = TextEditingController();
  Timer? _timer;
  int _seconds = 0;
  String _code = '';
  bool _codeSent = false;

  /// A quién se le mandó el último código.
  String? _sentTo;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_loading) {
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await action();
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _sendCode() async {
    if (!_codeSent && !_form.currentState!.validate()) {
      return;
    }
    final email = _email.text.trim();
    // Volvió atrás y el código que ya tiene sirve: el servidor no daría otro.
    if (_seconds > 0 && email == _sentTo) {
      setState(() => _codeSent = true);
      return;
    }
    await _run(() async {
      await widget.repository.sendPasswordCode(email);
      if (!mounted) {
        return;
      }
      setState(() {
        _codeSent = true;
        _sentTo = email;
        _seconds = _wait;
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        setState(() => _seconds--);
        if (_seconds == 0) {
          timer.cancel();
        }
      });
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      return;
    }
    if (_code.length != 6) {
      setState(() => _error = 'Escribí los 6 números del código.');
      return;
    }
    await _run(() async {
      final result = await widget.repository.resetPassword(
        email: _email.text.trim(),
        code: _code,
        password: _password.text,
      );
      if (mounted) {
        Navigator.pop<User>(context, result.user);
      }
    });
  }

  void _back() {
    if (_loading) {
      return;
    }
    if (!_codeSent) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _codeSent = false;
      _code = '';
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_codeSent && !_loading,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) {
        _back();
      }
    },
    child: Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: _loading ? null : _back,
          tooltip: 'Volver',
          icon: const Icon(AppIcons.back),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _codeSent ? _codeStep() : _emailStep(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _emailStep() => [
    const _Title('Recuperá tu contraseña'),
    const Text(
      'Escribí el correo de tu cuenta y te mandamos un código de 6 números.',
      style: _body,
    ),
    const SizedBox(height: 24),
    AuthField.email(
      controller: _email,
      enabled: !_loading,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _sendCode(),
    ),
    ..._errorText(),
    const SizedBox(height: 18),
    FilledButton(
      onPressed: _loading ? null : _sendCode,
      child: Text(_loading ? 'Un momento…' : 'Mandarme el código'),
    ),
    const SizedBox(height: 12),
    TextButton(
      onPressed: _loading
          ? null
          : () => Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => const HelpScreen()),
            ),
      style: TextButton.styleFrom(
        foregroundColor: AppTheme.inkMuted,
        minimumSize: const Size(64, 48),
      ),
      child: const Text('No recuerdo mi correo'),
    ),
  ];

  List<Widget> _codeStep() => [
    const _Title('Revisá tu correo'),
    Text.rich(
      TextSpan(
        text: 'Si ',
        children: [
          TextSpan(
            text: _email.text.trim(),
            style: const TextStyle(
              color: AppTheme.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          const TextSpan(
            text: ' tiene una cuenta, ahí está tu código. Vence en 15 minutos.',
          ),
        ],
      ),
      style: _body,
    ),
    const SizedBox(height: 20),
    CodeBoxes(
      code: _code,
      label: 'Código de 6 números',
      enabled: !_loading,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.oneTimeCode],
      onChanged: (value) => setState(() => _code = value),
    ),
    const SizedBox(height: 6),
    Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text(
          '¿No llegó? Mirá en spam.',
          style: TextStyle(fontSize: 14, color: AppTheme.inkMuted),
        ),
        TextButton(
          onPressed: _loading || _seconds > 0 ? null : _sendCode,
          style: TextButton.styleFrom(
            minimumSize: const Size(64, 48),
            padding: EdgeInsets.zero,
            disabledForegroundColor: AppTheme.inkMuted,
          ),
          child: Text(
            _seconds > 0
                ? 'Pedir otro en ${_seconds ~/ 60}:${'${_seconds % 60}'.padLeft(2, '0')}'
                : 'Pedir otro código',
          ),
        ),
      ],
    ),
    const SizedBox(height: 6),
    AuthField.password(
      controller: _password,
      label: 'Contraseña nueva',
      hint: 'Mínimo 8 caracteres',
      enabled: !_loading,
      isNew: true,
      onSubmitted: (_) => _save(),
    ),
    ..._errorText(),
    const SizedBox(height: 18),
    FilledButton(
      onPressed: _loading ? null : _save,
      child: Text(_loading ? 'Un momento…' : 'Guardar y entrar'),
    ),
    const SizedBox(height: 12),
    const Text(
      'Por seguridad, se cierra la sesión en tus otros teléfonos.',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 13, height: 1.4, color: AppTheme.inkMuted),
    ),
  ];

  List<Widget> _errorText() => [
    if (_error case final error?) ...[
      const SizedBox(height: 14),
      AuthError(error),
    ],
  ];
}

const _body = TextStyle(fontSize: 15, height: 1.45, color: AppTheme.inkMuted);

class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 28,
        height: 1.2,
        fontWeight: FontWeight.w800,
        letterSpacing: -.6,
      ),
    ),
  );
}
