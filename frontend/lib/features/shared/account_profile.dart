import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api_client.dart';
import '../../core/auth_storage.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../cliente/direcciones/addresses_screen.dart';
import '../cliente/pedido/order_repository.dart';
import '../motorizado/courier_profile_content.dart';
import '../../models/user.dart';
import 'client_personal_info_sheet.dart';
import 'client_profile_widgets.dart';
import 'delete_account_screen.dart';

class AccountProfile extends StatefulWidget {
  const AccountProfile({
    required this.onLogout,
    this.onOrders,
    this.onDeleted,
    this.courier = false,
    super.key,
  });

  final bool courier;

  final VoidCallback? onLogout;

  /// Lleva a la pestaña de pedidos del cliente.
  final VoidCallback? onOrders;

  /// La cuenta ya no existe: hay que salir a «Entrar».
  final VoidCallback? onDeleted;

  @override
  State<AccountProfile> createState() => _AccountProfileState();
}

class _AccountProfileState extends State<AccountProfile> {
  late Future<User> _user;
  int _avatar = 0;
  bool _savingAvatar = false;
  ClientStats? _stats;

  @override
  void initState() {
    super.initState();
    _user = _load();
    if (!widget.courier) {
      unawaited(_loadStats());
    }
  }

  /// Un adorno del perfil: si falla, simplemente no se muestra.
  Future<void> _loadStats() async {
    try {
      final api = await Session(AuthStorage()).client();
      final delivered = (await OrderRepository(
        api,
      ).loadHistory()).where((order) => order.status == 'delivered');
      final stats = (
        orders: delivered.length,
        restaurants: {
          for (final order in delivered) order.restaurant.id,
        }.length,
      );
      if (mounted) {
        setState(() => _stats = stats);
      }
    } on ApiException catch (error) {
      debugPrint('Perfil: no se pudo contar los pedidos ($error)');
    }
  }

  Future<User> _load() async {
    final api = await Session(AuthStorage()).client();
    final user = User.fromJson(await api.get('/me'));
    final preferences = await SharedPreferences.getInstance();
    final saved =
        preferences.getInt('torogo_${user.role}_avatar_${user.id}') ?? 0;
    _avatar = saved >= 0 && saved <= 6 ? saved : 0;
    return user;
  }

  Future<void> _chooseAvatar(User user, String initials) async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => ClientAvatarSheet(
        selected: _avatar,
        avatarBuilder: (index, size) =>
            _profileAvatar(initials, index, size: size),
      ),
    );

    if (!mounted || selected == null || selected == _avatar) {
      return;
    }
    setState(() {
      _savingAvatar = true;
    });
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = await preferences.setInt(
        'torogo_${user.role}_avatar_${user.id}',
        selected,
      );
      if (!saved) {
        throw StateError('Avatar no guardado');
      }
      if (mounted) {
        setState(() {
          _avatar = selected;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tu avatar se actualizó.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No pudimos guardar tu avatar. Probá de nuevo.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _savingAvatar = false;
        });
      }
    }
  }

  Widget _profileAvatar(String initials, int index, {required double size}) =>
      ClipRRect(
        borderRadius: BorderRadius.circular(size / 2),
        child: ColoredBox(
          color: AppTheme.fill,
          child: SizedBox(
            width: size,
            height: size,
            child: index == 0
                ? Center(
                    child: Text(
                      initials,
                      style: TextStyle(
                        color: AppTheme.ink,
                        fontSize: size == 96 ? 32 : 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1,
                      ),
                    ),
                  )
                : Image.asset(
                    'assets/avatars/avatar_$index.png',
                    fit: BoxFit.cover,
                  ),
          ),
        ),
      );

  Future<void> _showPersonalInfo(User user) async {
    if (user.role == 'client') {
      final updated = await showModalBottomSheet<User>(
        context: context,
        isScrollControlled: true,
        isDismissible: false,
        enableDrag: false,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        builder: (_) => ClientPersonalInfoSheet(user: user),
      );
      if (mounted && updated != null) {
        setState(() {
          _user = Future.value(updated);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tus datos se guardaron.')),
        );
      }
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => CourierPersonalInfoSheet(user: user),
    );
  }

  Future<void> _deleteAccount() async {
    final messenger = ScaffoldMessenger.of(context);
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const DeleteAccountScreen()),
    );
    if (deleted == true) {
      widget.onDeleted?.call();
      messenger.showSnackBar(
        const SnackBar(content: Text('Tu cuenta se eliminó.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => DefaultTextStyle.merge(
    style: const TextStyle(color: AppTheme.ink),
    child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: Colors.white,
        child: SafeArea(
          bottom: false,
          child: Container(
            color: AppTheme.fill,
            constraints: const BoxConstraints.expand(),
            child: FutureBuilder<User>(
              future: _user,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  final error = snapshot.error;
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            error is ApiException
                                ? error.message
                                : 'No pudimos cargar tu perfil.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            final pending = _load();
                            setState(() {
                              _user = pending;
                            });
                          },
                          child: const Text('Reintentar'),
                        ),
                        if (widget.onLogout != null)
                          TextButton(
                            onPressed: widget.onLogout,
                            child: const Text('Cerrar sesión'),
                          ),
                      ],
                    ),
                  );
                }
                final user = snapshot.data!;
                final names = user.name
                    .trim()
                    .split(RegExp(r'\s+'))
                    .where((name) => name.isNotEmpty);
                final initials = names.isEmpty
                    ? '?'
                    : names
                          .take(2)
                          .map((name) => name.characters.first)
                          .join()
                          .toUpperCase();
                return ClientProfileContent(
                  user: user,
                  avatar: _profileAvatar(initials, _avatar, size: 96),
                  stats: _stats,
                  savingAvatar: _savingAvatar,
                  onAvatar: () => _chooseAvatar(user, initials),
                  onOrders: widget.onOrders,
                  onAddresses: widget.courier
                      ? null
                      : () => Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => const AddressesScreen(),
                          ),
                        ),
                  onPersonalInfo: () => _showPersonalInfo(user),
                  onLogout: widget.onLogout,
                  onDelete: widget.onDeleted == null ? null : _deleteAccount,
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}
