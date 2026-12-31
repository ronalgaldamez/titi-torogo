import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api_client.dart';
import '../../../core/app_icons.dart';
import '../../../core/auth_storage.dart';
import '../../../core/session.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/web_layout.dart';
import '../../../models/restaurant.dart';
import '../../shared/brand_widgets.dart';
import '../../shared/client_profile_widgets.dart';
import '../pedidos/restaurant_history_screen.dart';
import 'restaurant_status_repository.dart';
import 'restaurant_local_content.dart';
import '../local_web.dart';
import 'restaurant_categories_dialog.dart';

/// El dashboard del restaurante: el estado de su local.
///
/// Es lo que la biblia pide para este perfil ("Estado del restaurante
/// (abierto/cerrado)" y "Modo Muy ocupado"), y no es un adorno: hoy es lo UNICO
/// que hace que un local pueda cerrar de verdad.
///
/// QUE HACE CERRAR (lo hace el backend, no esta pantalla):
///
///   - el local deja de aparecer en el Home del cliente,
///   - y si igual llega un pedido, se rechaza con un mensaje claro.
///
///   Sin esto, un restaurante que se quedo sin ingredientes seguia recibiendo
///   pedidos que no podia preparar, y el cliente esperando.
///
/// QUE HACE "MUY OCUPADO":
///
///   No cierra nada. Alarga el tiempo de entrega un 50% (15 minutos pasan a 23)
///   para no prometer lo que la cocina no puede cumplir.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({this.onRestaurant, this.onLogout, super.key});

  /// Cada vez que llega un estado del servidor.
  final ValueChanged<Restaurant>? onRestaurant;
  final VoidCallback? onLogout;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  final Session _session = Session(AuthStorage());

  /// El estado que devolvio el servidor. Null mientras carga.
  Restaurant? _restaurant;

  String? _error;
  bool _loading = true;
  bool _saving = false;

  /// Otro teléfono del local puede abrirlo o cerrarlo, y Pedidos lo muestra.
  Timer? _refreshTimer;

  /// Sube con cada carga o guardado: una respuesta vieja no pisa a la nueva.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _refreshTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _load(silent: true);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _load(silent: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    super.dispose();
  }

  /// [silent] = la pidió el reloj: ni círculo de carga ni mensaje de error.
  Future<void> _load({bool silent = false}) async {
    if (silent && (_saving || _loading)) {
      return;
    }
    final request = ++_request;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final ApiClient api = await _session.client();
      final Restaurant restaurant = await RestaurantStatusRepository(
        api,
      ).load();

      if (!mounted || request != _request) {
        return;
      }

      _show(restaurant);
      setState(() => _loading = false);
    } on ApiException catch (error) {
      if (!mounted || request != _request || silent) {
        return;
      }

      setState(() {
        _error = error.message;
        _loading = false;
      });
      // Se sigue viendo lo que ya había: hay que decir que no se actualizó.
      if (_restaurant != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  void _show(Restaurant restaurant) {
    setState(() => _restaurant = restaurant);
    widget.onRestaurant?.call(restaurant);
  }

  /// Manda el estado nuevo, cambiando solo el interruptor que se toco.
  ///
  /// Los dos valores viajan siempre porque el backend los exige juntos: asi un
  /// toque en "abierto" no puede borrar el "muy ocupado" sin querer.
  Future<void> _save({
    bool? isOpen,
    bool? isBusy,
    int? preparationMinimum,
    int? preparationMaximum,
  }) async {
    final Restaurant? current = _restaurant;

    // Sin estado cargado no hay nada que cambiar, y con un guardado en vuelo
    // tampoco: dos toques rapidos mandarian dos peticiones y la segunda
    // pisaria a la primera con datos viejos.
    if (current == null || _saving) {
      return;
    }

    _request++;
    setState(() {
      _saving = true;
      _loading = false;
    });

    try {
      final ApiClient api = await _session.client();
      final Restaurant saved = await RestaurantStatusRepository(api).save(
        isOpen: isOpen ?? current.isOpen,
        isBusy: isBusy ?? current.isBusy,
        preparationMinimum: preparationMinimum,
        preparationMaximum: preparationMaximum,
      );

      if (!mounted) {
        return;
      }

      _show(saved);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            preparationMinimum == null
                ? _confirmation(saved)
                : 'Tiempo de preparación actualizado.',
          ),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }

      // No se toca el estado que se ve: si el backend rechazo el cambio, lo que
      // esta en pantalla sigue siendo lo que dice la base. Nada de mentirle al
      // dueno con un interruptor que quedo al reves.
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _editPreparation() async {
    final restaurant = _restaurant;
    if (restaurant == null || _saving) {
      return;
    }
    final range = await showDialog<(int, int)>(
      context: context,
      builder: (_) => _PreparationDialog(
        minimum: restaurant.preparationMinimum,
        maximum: restaurant.preparationMaximum,
      ),
    );
    if (!mounted || range == null) {
      return;
    }
    await _save(preparationMinimum: range.$1, preparationMaximum: range.$2);
  }

  Future<void> _confirmLogout() async {
    final confirmed =
        await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.white,
          builder: (context) => ProfileSheet(
            title: '¿Cerrar sesión',
            punctuation: '?',
            onClose: () => Navigator.pop(context, false),
            children: [
              const Text(
                'Salir de tu cuenta no cierra tu local ni cambia sus pedidos, pero este teléfono deja de avisarte.',
                style: TextStyle(
                  fontSize: 15,
                  height: 1.5,
                  color: AppTheme.inkMuted,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Sí, cerrar sesión'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Me quedo aquí'),
              ),
            ],
          ),
        ) ??
        false;
    if (confirmed && mounted) {
      widget.onLogout?.call();
    }
  }

  /// Lo que se le dice al dueno despues de guardar.
  String _confirmation(Restaurant restaurant) {
    if (!restaurant.isOpen) {
      return 'Tu local quedó cerrado: no aparecés en la app y no te llegan '
          'pedidos nuevos.';
    }

    if (restaurant.isBusy) {
      return 'Estás abierto y muy ocupado: preparación estimada de ${restaurant.preparationTimeLabel}.';
    }

    return 'Estás abierto y recibiendo pedidos.';
  }

  @override
  Widget build(BuildContext context) =>
      Scaffold(body: SafeArea(bottom: false, child: _body()));

  Widget _body() {
    // Con el local ya en pantalla no se quita: se perdería la foto sin guardar.
    if (_loading && _restaurant == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final Restaurant? restaurant = _restaurant;

    return RefreshIndicator(
      onRefresh: () async {
        if (!_saving) {
          await _load();
        }
      },
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (isWide(context))
            LocalHeader(
              title: 'Mi local',
              actions: [
                if (widget.onLogout != null)
                  LocalButton(
                    key: const ValueKey('restaurant-local-logout'),
                    icon: AppIcons.logout,
                    label: 'Cerrar sesión',
                    onPressed: _saving ? null : _confirmLogout,
                  ),
              ],
            ),
          if (restaurant == null)
            EmptyNotice(
              icon: AppIcons.cloudOff,
              title: 'No pudimos cargar tu local',
              message: _error ?? '',
              action: FilledButton(
                onPressed: _load,
                child: const Text('Reintentar'),
              ),
            )
          else
            RestaurantLocalContent(
              restaurant: restaurant,
              saving: _saving,
              onOpen: (value) => _save(isOpen: value),
              onBusy: (value) => _save(isBusy: value),
              onPreparation: _editPreparation,
              onHistory: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => const RestaurantHistoryScreen(),
                ),
              ),
              onImagesSaving: (value) {
                if (mounted) {
                  _request++;
                  setState(() {
                    _saving = value;
                    _loading = false;
                  });
                }
              },
              onImagesSaved: (value) {
                if (mounted) {
                  _show(value);
                }
              },
              onCategories: () async {
                final saved = await showDialog<bool>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => const RestaurantCategoriesDialog(),
                );
                if (saved == true && mounted) {
                  await _load();
                }
              },
            ),
          if (widget.onLogout != null && !isWide(context))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
              child: FilledButton.icon(
                key: const ValueKey('restaurant-local-logout'),
                onPressed: _saving ? null : _confirmLogout,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.fill,
                  foregroundColor: AppTheme.ink,
                ),
                icon: const Icon(AppIcons.logout, size: 20),
                label: const Text('Cerrar sesión'),
              ),
            ),
        ],
      ),
    );
  }
}

class _PreparationDialog extends StatefulWidget {
  const _PreparationDialog({required this.minimum, required this.maximum});
  final int minimum;
  final int maximum;
  @override
  State<_PreparationDialog> createState() => _PreparationDialogState();
}

class _PreparationDialogState extends State<_PreparationDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _minimum;
  late final TextEditingController _maximum;
  @override
  void initState() {
    super.initState();
    _minimum = TextEditingController(text: widget.minimum.toString());
    _maximum = TextEditingController(text: widget.maximum.toString());
  }

  @override
  void dispose() {
    _minimum.dispose();
    _maximum.dispose();
    super.dispose();
  }

  String? _validate(String? value) {
    final minutes = int.tryParse(value?.trim() ?? '');
    return minutes == null || minutes < 10 || minutes > 45
        ? 'Usá entre 10 y 45 minutos.'
        : null;
  }

  Widget _field(
    String key,
    String label,
    TextEditingController controller,
    FormFieldValidator<String> validator,
  ) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Text(
            label,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 8),
        Semantics(
          label: label,
          child: TextFormField(
            key: ValueKey(key),
            controller: controller,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              suffixText: 'min',
              errorMaxLines: 8,
            ),
            validator: validator,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Colors.white,
    insetPadding: const EdgeInsets.all(16),
    title: const Text(
      'Tiempo de preparación',
      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
    ),
    content: SingleChildScrollView(
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Entre 10 y 45 minutos, sin contar el viaje del motorista.',
              style: TextStyle(
                fontSize: 15,
                height: 1.4,
                color: AppTheme.inkMuted,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _field('prep-minimum', 'Mínimo', _minimum, _validate),
                const SizedBox(width: 14),
                _field('prep-maximum', 'Máximo', _maximum, (value) {
                  final error = _validate(value);
                  if (error != null) {
                    return error;
                  }
                  final minimum = int.tryParse(_minimum.text.trim());
                  return minimum != null && int.parse(value!.trim()) < minimum
                      ? 'El máximo debe ser igual o mayor al mínimo.'
                      : null;
                }),
              ],
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Volver'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.of(context).pop((
              int.parse(_minimum.text.trim()),
              int.parse(_maximum.text.trim()),
            ));
          }
        },
        child: const Text('Guardar tiempo'),
      ),
    ],
  );
}
