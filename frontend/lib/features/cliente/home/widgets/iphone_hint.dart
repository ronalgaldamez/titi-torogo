import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/app_icons.dart';
import '../../../../core/theme.dart';

/// En iPhone no hay app: explica como dejar esta pagina en el inicio.
///
/// No sale si ya se abrio desde ese icono (el manifest agrega `?app=1`).
class IphoneHint extends StatefulWidget {
  const IphoneHint({super.key});

  @override
  State<IphoneHint> createState() => _IphoneHintState();
}

class _IphoneHintState extends State<IphoneHint> {
  static const _key = 'iphone_hint_closed';
  bool _show = false;

  @override
  void initState() {
    super.initState();
    if (kIsWeb &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        !Uri.base.queryParameters.containsKey('app')) {
      _load();
    }
  }

  Future<void> _load() async {
    final closed = (await SharedPreferences.getInstance()).getBool(_key);
    if (mounted && closed != true) setState(() => _show = true);
  }

  Future<void> _close() async {
    setState(() => _show = false);
    await (await SharedPreferences.getInstance()).setBool(_key, true);
  }

  @override
  Widget build(BuildContext context) => _show
      ? Container(
          margin: const EdgeInsets.only(top: AppSpacing.md),
          padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
          decoration: BoxDecoration(
            color: AppTheme.fill,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const Icon(AppIcons.share, color: AppTheme.ink),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Poné ToroGo en tu iPhone: tocá Compartir y después '
                  '«Agregar a inicio».',
                  style: TextStyle(color: AppTheme.ink, fontSize: 14),
                ),
              ),
              IconButton(
                tooltip: 'Cerrar aviso',
                onPressed: _close,
                icon: const Icon(AppIcons.close),
              ),
            ],
          ),
        )
      : const SizedBox.shrink();
}
