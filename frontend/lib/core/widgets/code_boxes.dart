import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// Seis cuadros para escribir un código numérico.
class CodeBoxes extends StatelessWidget {
  const CodeBoxes({
    required this.code,
    required this.label,
    required this.onChanged,
    this.onSubmitted,
    this.enabled = true,
    this.textInputAction = TextInputAction.done,
    this.autofillHints,
    super.key,
  });
  final String code;

  /// Lo que anuncia el lector de pantalla.
  final String label;
  final ValueChanged<String> onChanged;
  final VoidCallback? onSubmitted;
  final bool enabled;
  final TextInputAction textInputAction;
  final List<String>? autofillHints;

  @override
  // Los cuadros solo dibujan: se escribe en un campo transparente encima.
  Widget build(BuildContext context) => Stack(
    children: [
      ExcludeSemantics(
        child: Row(
          children: [
            for (var i = 0; i < 6; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: Container(
                  height: 60,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppTheme.fill,
                    borderRadius: BorderRadius.circular(14),
                    border: i == code.length
                        ? Border.all(color: AppTheme.ink, width: 2)
                        : null,
                  ),
                  child: FittedBox(
                    child: Text(
                      i < code.length ? code[i] : '',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      Positioned.fill(
        child: Semantics(
          label: label,
          child: TextField(
            autofocus: true,
            enabled: enabled,
            expands: true,
            maxLines: null,
            maxLength: 6,
            keyboardType: TextInputType.number,
            textInputAction: textInputAction,
            autofillHints: autofillHints,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            showCursor: false,
            enableInteractiveSelection: false,
            style: const TextStyle(color: Colors.transparent),
            decoration: const InputDecoration(
              filled: false,
              border: InputBorder.none,
              counterText: '',
            ),
            onChanged: onChanged,
            onSubmitted: (_) => onSubmitted?.call(),
          ),
        ),
      ),
    ],
  );
}
