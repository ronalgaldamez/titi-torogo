import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_icons.dart';
import '../../core/auth_storage.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import 'client_profile_widgets.dart';
import '../../models/user.dart';
import '../auth/auth_repository.dart';

class ClientPersonalInfoSheet extends StatefulWidget {
  const ClientPersonalInfoSheet({
    required this.user,
    this.forOrder = false,
    super.key,
  });

  final User user;

  /// Solo pide el teléfono, y es obligatorio: lo abre el checkout.
  final bool forOrder;

  static Future<User?> show(
    BuildContext context,
    User user, {
    bool forOrder = false,
  }) => showModalBottomSheet<User>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => ClientPersonalInfoSheet(user: user, forOrder: forOrder),
  );

  @override
  State<ClientPersonalInfoSheet> createState() =>
      _ClientPersonalInfoSheetState();
}

class _ClientPersonalInfoSheetState extends State<ClientPersonalInfoSheet> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.user.name);
  late final _phone = TextEditingController(text: widget.user.phone ?? '');
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final storage = AuthStorage();
      final api = await Session(storage).client();
      final user = await AuthRepository(api, storage).updateProfile(
        name: _name.text.trim(),
        phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
      );
      if (mounted) {
        Navigator.pop(context, user);
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // UnderlineInputBorder deja la etiqueta dentro del cuadro, no en su borde.
    const decoration = InputDecoration(
      border: UnderlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
        borderSide: BorderSide.none,
      ),
      floatingLabelBehavior: FloatingLabelBehavior.always,
      helperMaxLines: 3,
      errorMaxLines: 3,
      counterText: '',
    );
    return PopScope(
      canPop: !_saving,
      child: Form(
        key: _form,
        child: ProfileSheet(
          title: widget.forOrder ? 'Agregá tu teléfono' : 'Editar perfil',
          onClose: _saving ? null : () => Navigator.pop(context),
          children: [
            if (!widget.forOrder) ...[
              TextFormField(
                controller: _name,
                enabled: !_saving,
                decoration: decoration.copyWith(labelText: 'Nombre'),
                autofillHints: const [AutofillHints.name],
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                maxLength: 255,
                validator: (value) {
                  final name = value?.trim() ?? '';
                  if (name.isEmpty) {
                    return 'Escribí tu nombre.';
                  }
                  if (name.runes.length < 2) {
                    return 'El nombre debe tener al menos 2 caracteres.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
            ],
            TextFormField(
              controller: _phone,
              enabled: !_saving,
              autofocus: widget.forOrder,
              decoration: decoration.copyWith(
                labelText: 'Teléfono',
                hintText: 'Ej. 7123 4567',
                helperText:
                    'Lo necesitás para pedir. Es privado: no lo ven el motorista ni el restaurante.',
              ),
              autofillHints: const [AutofillHints.telephoneNumber],
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              maxLength: 30,
              onFieldSubmitted: (_) => _save(),
              validator: (value) {
                final phone = (value ?? '').replaceAll(RegExp(r'[\s-]+'), '');
                if ((widget.forOrder || phone.isNotEmpty) &&
                    !RegExp(r'^(?:\+503)?[267][0-9]{7}$').hasMatch(phone)) {
                  return 'Usá 8 dígitos que comiencen con 2, 6 o 7.';
                }
                return null;
              },
            ),
            if (!widget.forOrder) ...[
              const SizedBox(height: 16),
              TextFormField(
                initialValue: widget.user.email,
                readOnly: true,
                style: const TextStyle(color: AppTheme.inkMuted),
                decoration: decoration.copyWith(
                  labelText: 'Correo electrónico',
                  helperText: 'El correo no se puede cambiar desde el perfil.',
                  suffixIcon: const Icon(
                    AppIcons.lock,
                    size: 18,
                    color: AppTheme.inkMuted,
                  ),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppTheme.coralDeep,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 29),
            ProfilePrimaryButton(
              label: _saving
                  ? 'Guardando…'
                  : widget.forOrder
                  ? 'Guardar y pedir'
                  : 'Guardar cambios',
              onPressed: _saving ? null : _save,
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: _saving ? null : () => Navigator.pop(context),
              child: Text(
                widget.forOrder ? 'Volver al pedido' : 'Volver al perfil',
                style: const TextStyle(fontSize: 14, color: AppTheme.inkMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
