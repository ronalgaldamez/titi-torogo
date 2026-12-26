import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Los campos de texto de «Entrar», «Crear cuenta» y lo que pida la contraseña.
class AuthField extends StatefulWidget {
  const AuthField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.enabled,
    required this.validator,
    this.helper,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.onSubmitted,
    this.maxLength,
    super.key,
  });

  const AuthField.email({
    required this.controller,
    required this.enabled,
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
    super.key,
  }) : label = 'Correo electrónico',
       hint = 'tu@correo.com',
       helper = null,
       obscure = false,
       maxLength = 255,
       keyboardType = TextInputType.emailAddress,
       autofillHints = const [AutofillHints.email],
       validator = _validEmail;

  /// [isNew] exige el mínimo de 8 caracteres.
  const AuthField.password({
    required this.controller,
    required this.enabled,
    this.label = 'Contraseña',
    this.hint = 'Tu contraseña',
    this.helper,
    this.textInputAction = TextInputAction.done,
    this.onSubmitted,
    bool isNew = false,
    FormFieldValidator<String>? validator,
    super.key,
  }) : obscure = true,
       maxLength = null,
       keyboardType = null,
       autofillHints = isNew
           ? const [AutofillHints.newPassword]
           : const [AutofillHints.password],
       validator = validator ?? (isNew ? _newPassword : _anyPassword);

  final TextEditingController controller;
  final String label;
  final String hint;
  final String? helper;
  final bool enabled;

  /// Es una contraseña: se escribe oculta y trae el botón para verla.
  final bool obscure;
  final FormFieldValidator<String> validator;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;
  final int? maxLength;

  static String? _validEmail(String? value) {
    final email = (value ?? '').trim();
    if (email.isEmpty) {
      return 'Escribí tu correo.';
    }
    if (!email.contains('@') || !email.contains('.')) {
      return 'Ese correo no parece válido.';
    }
    return null;
  }

  static String? _anyPassword(String? value) =>
      (value ?? '').isEmpty ? 'Escribí tu contraseña.' : null;

  static String? _newPassword(String? value) =>
      _anyPassword(value) ??
      (value!.runes.length < 8 ? 'Usá al menos 8 caracteres.' : null);

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    enabled: widget.enabled,
    obscureText: widget.obscure && !_visible,
    keyboardType: widget.keyboardType,
    textInputAction: widget.textInputAction,
    autofillHints: widget.autofillHints,
    onFieldSubmitted: widget.onSubmitted,
    validator: widget.validator,
    maxLength: widget.maxLength,
    autocorrect: false,
    enableSuggestions: !widget.obscure,
    style: const TextStyle(color: AppTheme.ink, fontSize: 16),
    // UnderlineInputBorder deja la etiqueta dentro del cuadro, no en su borde.
    decoration: InputDecoration(
      counterText: '',
      labelText: widget.label,
      hintText: widget.hint,
      helperText: widget.helper,
      errorMaxLines: 3,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      suffixIcon: widget.obscure
          ? IconButton(
              onPressed: widget.enabled
                  ? () => setState(() => _visible = !_visible)
                  : null,
              tooltip: _visible ? 'Ocultar contraseña' : 'Mostrar contraseña',
              icon: Icon(
                _visible
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: AppTheme.inkMuted,
                size: 22,
              ),
            )
          : null,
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

/// El error de la API, anunciado por el lector de pantalla.
class AuthError extends StatelessWidget {
  const AuthError(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      message,
      style: const TextStyle(
        color: AppTheme.coralDeep,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
