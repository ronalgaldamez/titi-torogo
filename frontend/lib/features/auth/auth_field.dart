import 'package:flutter/material.dart';

import '../../core/app_icons.dart';
import '../../core/theme.dart';
import '../../core/widgets/web_layout.dart';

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
  Widget build(BuildContext context) {
    if (!isWide(context)) return _field();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Text(
            widget.label,
            style: const TextStyle(
              color: AppTheme.ink,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Stack(
          children: [
            // El lector de pantalla lee la etiqueta junto con el campo.
            MergeSemantics(
              child: Semantics(label: widget.label, child: _field(wide: true)),
            ),
            if (widget.obscure) Positioned(top: 2, right: 4, child: _eye()),
          ],
        ),
      ],
    );
  }

  Widget _eye() => IconButton(
    onPressed: widget.enabled
        ? () => setState(() => _visible = !_visible)
        : null,
    tooltip: _visible ? 'Ocultar contraseña' : 'Mostrar contraseña',
    icon: Icon(
      _visible ? AppIcons.hide : AppIcons.show,
      color: AppTheme.inkMuted,
      size: 22,
    ),
  );

  Widget _field({bool wide = false}) => TextFormField(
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
      labelText: wide ? null : widget.label,
      hintText: widget.hint,
      helperText: widget.helper,
      errorMaxLines: 3,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      suffixIcon: widget.obscure && !wide ? _eye() : null,
      filled: wide ? false : null,
      contentPadding: wide
          ? EdgeInsets.fromLTRB(15, 16, widget.obscure ? 52 : 15, 16)
          : null,
      border: _border(wide, _quiet(wide)),
      enabledBorder: _border(wide, _quiet(wide)),
      disabledBorder: _border(wide, _quiet(wide)),
      focusedBorder: _border(
        wide,
        const BorderSide(color: AppTheme.ink, width: 2),
      ),
      errorBorder: _border(wide, const BorderSide(color: AppTheme.coralDeep)),
      focusedErrorBorder: _border(
        wide,
        const BorderSide(color: AppTheme.coralDeep, width: 2),
      ),
    ),
  );

  static BorderSide _quiet(bool wide) =>
      wide ? const BorderSide(color: Color(0xFF8B919B)) : BorderSide.none;

  static InputBorder _border(bool wide, BorderSide side) {
    const radius = BorderRadius.all(Radius.circular(14));
    return wide
        ? OutlineInputBorder(borderRadius: radius, borderSide: side)
        : UnderlineInputBorder(borderRadius: radius, borderSide: side);
  }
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
