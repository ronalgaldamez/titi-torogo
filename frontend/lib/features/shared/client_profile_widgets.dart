import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../models/user.dart';

/// Lo que el cliente ha pedido, sacado de sus pedidos entregados.
typedef ClientStats = ({int orders, int restaurants});

/// El perfil del cliente y, con menos filas, el del motorista.
class ClientProfileContent extends StatelessWidget {
  const ClientProfileContent({
    required this.user,
    required this.avatar,
    required this.stats,
    required this.savingAvatar,
    required this.onAvatar,
    required this.onOrders,
    required this.onAddresses,
    required this.onPersonalInfo,
    required this.onLogout,
    super.key,
  });
  final User user;
  final Widget avatar;

  /// Null = todavía no se sabe, o no se pudo consultar.
  final ClientStats? stats;
  final bool savingAvatar;
  final VoidCallback onAvatar;
  final VoidCallback? onOrders;

  /// Null = no maneja direcciones (el motorista).
  final VoidCallback? onAddresses;
  final VoidCallback onPersonalInfo;
  final VoidCallback? onLogout;

  @override
  Widget build(BuildContext context) {
    final phone = user.phone;
    final stats = this.stats;
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 22),
            child: Column(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ExcludeSemantics(child: avatar),
                    Positioned(
                      right: -8,
                      bottom: -8,
                      child: IconButton(
                        onPressed: savingAvatar ? null : onAvatar,
                        tooltip: 'Cambiar avatar',
                        icon: const Icon(Icons.edit_rounded, size: 16),
                        style: IconButton.styleFrom(
                          backgroundColor: AppTheme.ink,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: AppTheme.inkMuted,
                          disabledForegroundColor: Colors.white,
                          fixedSize: const Size.square(36),
                          minimumSize: const Size.square(36),
                          side: const BorderSide(color: Colors.white, width: 3),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  user.name,
                  key: const ValueKey('client-profile-name'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 24,
                    height: 1.2,
                    letterSpacing: -.4,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (phone != null && phone.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    phone.replaceFirstMapped(
                      RegExp(r'^(\d{4})(\d{4})$'),
                      (digits) => '${digits[1]}-${digits[2]}',
                    ),
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppTheme.inkMuted,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                // Los datos del motorista los cambia el administrador.
                if (user.role == 'client')
                  OutlinedButton(
                    onPressed: onPersonalInfo,
                    style: OutlinedButton.styleFrom(
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text('Editar perfil'),
                  ),
                if (stats != null && stats.orders > 0) ...[
                  const SizedBox(height: 18),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Stat(
                          stats.orders,
                          stats.orders == 1
                              ? 'pedido entregado'
                              : 'pedidos entregados',
                        ),
                        const SizedBox(width: 10),
                        _Stat(
                          stats.restaurants,
                          stats.restaurants == 1
                              ? 'negocio local apoyado'
                              : 'negocios locales apoyados',
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          _Group(
            title: 'TU CUENTA',
            rows: [
              if (onOrders != null)
                _ProfileRow(
                  icon: Icons.receipt_long_outlined,
                  title: 'Mis pedidos',
                  subtitle: 'En curso e historial',
                  onTap: onOrders,
                ),
              if (onAddresses != null)
                _ProfileRow(
                  icon: Icons.place_outlined,
                  title: 'Mis direcciones',
                  subtitle: 'Dónde te llevamos tus pedidos',
                  onTap: onAddresses,
                ),
              _ProfileRow(
                icon: Icons.person_outline_rounded,
                title: 'Datos personales',
                subtitle: user.email,
                onTap: onPersonalInfo,
              ),
            ],
          ),
          const _Group(
            title: 'PRÓXIMAMENTE',
            rows: [
              _ProfileRow(
                icon: Icons.notifications_none_rounded,
                title: 'Notificaciones',
                subtitle: 'Elegir qué avisos recibís',
              ),
              _ProfileRow(
                icon: Icons.help_outline_rounded,
                title: 'Centro de ayuda',
                subtitle: 'Problemas con un pedido',
              ),
            ],
          ),
          if (onLogout != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
              child: OutlinedButton.icon(
                onPressed: onLogout,
                icon: const Icon(Icons.logout_rounded, size: 20),
                label: const Text('Cerrar sesión'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  backgroundColor: const Color(0xFFFDF1EE),
                  foregroundColor: const Color(0xFFB53A22),
                  side: const BorderSide(color: Color(0xFFE9B4A9), width: 1.5),
                ),
              ),
            ),
          const SizedBox(height: 24),
          const Text(
            'toroGo.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              letterSpacing: -1,
              color: Color(0xFF9AA0A8),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final int value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.fill,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            '$value',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: AppTheme.inkMuted),
          ),
        ],
      ),
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.rows});
  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              letterSpacing: .6,
              fontWeight: FontWeight.w800,
              color: AppTheme.inkMuted,
            ),
          ),
        ),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) const Divider(indent: 16, endIndent: 16),
                rows[i],
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// Sin [onTap] la fila se ve apagada: es algo que todavía no existe.
class _ProfileRow extends StatelessWidget {
  const _ProfileRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    leading: Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: AppTheme.fill,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        icon,
        size: 20,
        color: onTap == null ? AppTheme.inkMuted : AppTheme.ink,
      ),
    ),
    title: Text(
      title,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: onTap == null ? AppTheme.inkMuted : AppTheme.ink,
      ),
    ),
    subtitle: Text(
      subtitle,
      style: const TextStyle(fontSize: 13, color: AppTheme.inkMuted),
    ),
    trailing: onTap == null
        ? null
        : const Icon(Icons.chevron_right_rounded, color: AppTheme.inkMuted),
  );
}

/// Hoja compartida. Con el tema claro (cliente) va sin adornos; con el oscuro
/// (restaurante) conserva su estilo hasta que se rediseñe.
class ProfileSheet extends StatelessWidget {
  const ProfileSheet({
    required this.title,
    required this.onClose,
    required this.children,
    this.punctuation = '.',
    this.eyebrow = 'TU PERFIL TOROGO',
    super.key,
  });
  final String title;
  final String eyebrow;
  final String punctuation;
  final VoidCallback? onClose;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final light = colors.brightness == Brightness.light;
    return DefaultTextStyle.merge(
      style: TextStyle(color: colors.onSurface),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            12,
            24,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 37,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.onSurfaceVariant.withValues(alpha: .4),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!light) ...[
                          _Eyebrow(eyebrow),
                          const SizedBox(height: 8),
                        ],
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: title),
                              if (!light || punctuation != '.')
                                TextSpan(
                                  text: punctuation,
                                  style: TextStyle(
                                    color: light ? null : colors.primary,
                                  ),
                                ),
                            ],
                          ),
                          style: const TextStyle(
                            fontSize: 27,
                            height: 1.15,
                            letterSpacing: -.9,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton(
                    onPressed: onClose,
                    tooltip: 'Cerrar',
                    icon: Icon(
                      Icons.close_rounded,
                      size: light ? 22 : 18,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 26),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class ProfilePrimaryButton extends StatelessWidget {
  const ProfilePrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon = Icons.check_rounded,
    super.key,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (colors.brightness == Brightness.light) {
      return FilledButton(
        onPressed: onPressed,
        child: Text(label, textAlign: TextAlign.center),
      );
    }
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        minimumSize: const Size.fromHeight(52),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 16, color: colors.onSurface),
          ),
        ],
      ),
    );
  }
}

class ClientAvatarSheet extends StatefulWidget {
  const ClientAvatarSheet({
    required this.selected,
    required this.avatarBuilder,
    super.key,
  });
  final int selected;
  final Widget Function(int index, double size) avatarBuilder;

  @override
  State<ClientAvatarSheet> createState() => _ClientAvatarSheetState();
}

class _ClientAvatarSheetState extends State<ClientAvatarSheet> {
  late int _selected = widget.selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ProfileSheet(
      title: 'Ponele tu toque',
      onClose: () => Navigator.pop(context),
      children: [
        Text(
          'Elegí cómo querés aparecer.\nTu avatar se guarda en este dispositivo.',
          style: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 22),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = (constraints.maxWidth - 20) / 3;
            return Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: List.generate(
                7,
                (index) => SizedBox(
                  width: width,
                  child: Semantics(
                    selected: index == _selected,
                    child: OutlinedButton(
                      key: ValueKey('client-avatar-$index'),
                      onPressed: () => setState(() => _selected = index),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: colors.surface,
                        foregroundColor: colors.onSurface,
                        padding: const EdgeInsets.symmetric(
                          vertical: 13,
                          horizontal: 4,
                        ),
                        minimumSize: const Size(48, 104),
                        side: BorderSide(
                          color: index == _selected
                              ? colors.primary
                              : Colors.transparent,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Stack(
                        children: [
                          Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ExcludeSemantics(
                                  child: widget.avatarBuilder(index, 52),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  index == 0 ? 'Iniciales' : 'Avatar $index',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: index == _selected
                                        ? colors.onSurface
                                        : colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (index == _selected)
                            Positioned(
                              top: 0,
                              right: 1,
                              child: Icon(
                                Icons.check_rounded,
                                size: 13,
                                color: colors.primary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 29),
        ProfilePrimaryButton(
          label: 'Usar este avatar',
          icon: Icons.north_east_rounded,
          onPressed: () => Navigator.pop(context, _selected),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            'Cancelar',
            style: TextStyle(fontSize: 14, color: colors.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class ClientLogoutSheet extends StatelessWidget {
  const ClientLogoutSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ProfileSheet(
      title: '¿Nos vemos luego',
      punctuation: '?',
      onClose: () => Navigator.pop(context, false),
      children: [
        Text(
          'Vas a salir de tu cuenta en este dispositivo. Tus pedidos y tus datos quedan guardados.',
          style: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 29),
        ProfilePrimaryButton(
          label: 'Sí, cerrar sesión',
          icon: Icons.logout_rounded,
          onPressed: () => Navigator.pop(context, true),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(
            'Me quedo por aquí',
            style: TextStyle(fontSize: 14, color: colors.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontSize: 9,
      letterSpacing: 1.6,
      height: 1.7,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w700,
    ),
  );
}
