import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_icons.dart';
import '../../core/auth_storage.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../auth/auth_field.dart';
import '../auth/auth_repository.dart';

/// Elimina la cuenta del cliente. Se cierra con `true` si la eliminó.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  static const _danger = Color(0xFFB53A22);

  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  bool _deleting = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_deleting || !_form.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      final storage = AuthStorage();
      final api = await Session(storage).client();
      await AuthRepository(api, storage).deleteAccount(_password.text);
      if (mounted) {
        Navigator.pop(context, true);
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _deleting = false;
          _error = error.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_deleting,
    child: Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '¿Eliminar tu cuenta?',
                  style: TextStyle(
                    fontSize: 28,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.6,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'No se puede deshacer. Si querés volver, tendrás que crear una cuenta nueva.',
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.45,
                    color: AppTheme.inkMuted,
                  ),
                ),
                const SizedBox(height: 18),
                const _Box(
                  title: 'Se borra',
                  color: _danger,
                  background: Color(0xFFFDF1EE),
                  icon: AppIcons.delete,
                  lines: [
                    'Tu nombre, correo y teléfono',
                    'Tus direcciones guardadas',
                  ],
                ),
                const SizedBox(height: 14),
                const _Box(
                  title: 'Se conserva',
                  color: AppTheme.ink,
                  background: AppTheme.fill,
                  icon: AppIcons.info,
                  lines: [
                    'Los productos, montos y fechas de tus pedidos, sin tus datos, para las cuentas de los negocios',
                  ],
                ),
                const SizedBox(height: 28),
                AuthField.password(
                  controller: _password,
                  label: 'Tu contraseña, para confirmar',
                  enabled: !_deleting,
                ),
                if (_error case final error?) ...[
                  const SizedBox(height: 14),
                  AuthError(error),
                ],
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: _deleting ? null : _delete,
                  style: FilledButton.styleFrom(
                    backgroundColor: _danger,
                    minimumSize: const Size.fromHeight(54),
                  ),
                  child: Text(
                    _deleting ? 'Eliminando…' : 'Eliminar para siempre',
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _deleting ? null : () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                  ),
                  child: const Text('Conservar mi cuenta'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Box extends StatelessWidget {
  const _Box({
    required this.title,
    required this.color,
    required this.background,
    required this.icon,
    required this.lines,
  });
  final String title;
  final Color color;
  final Color background;
  final IconData icon;
  final List<String> lines;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        for (final line in lines) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  line,
                  style: const TextStyle(fontSize: 15, height: 1.4),
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}
