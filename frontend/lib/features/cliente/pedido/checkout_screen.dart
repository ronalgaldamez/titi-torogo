import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api_client.dart';
import '../../../core/auth_storage.dart';
import '../../../core/money.dart';
import '../../../core/session.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/torogo_map.dart';
import '../../../models/address.dart';
import '../../../models/order.dart';
import '../../../models/product.dart';
import '../carrito/cart.dart';
import '../carrito/cart_provider.dart';
import '../checkout_appearance.dart';
import '../direcciones/address_form_screen.dart';
import '../direcciones/address_repository.dart';
import '../direcciones/addresses_screen.dart';
import '../restaurante/restaurant_detail_repository.dart';
import 'order_repository.dart';
import 'order_sent_screen.dart';
import 'pending_order_storage.dart';

/// El carrito y el checkout en una sola pantalla: cambiar cantidades, elegir
/// a donde se entrega y confirmar el pedido.
///
/// Es la pantalla donde el cliente dice "si" por primera vez, asi que todo lo
/// que va a pagar tiene que estar a la vista ANTES del boton: los platos, el
/// envio y el total.
class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({this.canAddMore = false, super.key});

  /// true si atras esta la carta del mismo restaurante del pedido.
  final bool canAddMore;

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  OrderRepository? _repository;
  PendingOrder? _pending;

  Cart get _cart => _pending?.cart ?? ref.read(cartProvider);

  final Session _session = Session(AuthStorage());

  List<Address> _addresses = <Address>[];
  Address? _address;

  /// La tarifa de envio PARA LA DIRECCION elegida. null puede significar dos
  /// cosas distintas, y por eso existe [_feeReady]:
  ///
  ///   _feeReady == false  -> todavia la estamos resolviendo
  ///   _feeReady == true   -> el backend dijo que NO se puede entregar ahi
  String? _deliveryFee;
  bool _feeReady = false;
  int _feeVersion = 0;

  bool _loading = true;
  bool _sending = false;

  /// Mira sin cuenta: ve su carrito, pero para pedir tiene que entrar.
  bool _guest = false;
  String? _error;
  final ScrollController _scroll = ScrollController();
  String _selectedTip = '0.00';
  bool _customTip = false;
  final TextEditingController _tipController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  /// El menu del restaurante, que ya llega con la tarifa: de ahi salen las
  /// sugerencias.
  List<Product> _menu = const <Product>[];

  @override
  void dispose() {
    _tipController.dispose();
    _notesController.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String? get _tipError {
    if (!_customTip || _pending != null) {
      return null;
    }
    final String value = _tipController.text.trim().replaceAll(',', '.');
    if (!RegExp(r'^\d{1,3}(?:\.\d{1,2})?$').hasMatch(value) ||
        Money.toCents(value) > 10000) {
      return 'Ingresá entre \$0.00 y \$100.00, con hasta dos decimales.';
    }
    return null;
  }

  String get _tipAmount =>
      _pending?.tipAmount ??
      (_customTip && _tipError == null
          ? Money.fromCents(
              Money.toCents(_tipController.text.trim().replaceAll(',', '.')),
            )
          : _selectedTip);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({
    int? selectedAddressId,
    bool refreshPrices = false,
  }) async {
    _feeVersion++;
    setState(() {
      _loading = true;
      _error = null;
      _deliveryFee = null;
      _feeReady = false;
    });

    try {
      final token = await AuthStorage().readToken();
      if (!mounted) return;
      if (token == null || token.isEmpty) {
        setState(() {
          _guest = true;
          _loading = false;
        });
        return;
      }
      final ApiClient api = await _session.client();
      final OrderRepository repository = OrderRepository(api);
      _repository = repository;
      final PendingOrder? pending = await repository.loadPending();
      if (!mounted) {
        return;
      }
      if (pending != null) {
        setState(() {
          _pending = pending;
          _notesController.text = pending.notes ?? '';
          _address = pending.address;
          _deliveryFee = pending.deliveryFee;
          _feeReady = true;
          _loading = false;
        });
        return;
      }
      final List<Address> addresses = await AddressRepository(api).load();

      if (!mounted) {
        return;
      }

      Address? selected;

      for (final Address address in addresses) {
        if (address.id == selectedAddressId) {
          selected = address;
          break;
        }
      }

      for (final Address address in addresses) {
        if (selected == null && address.isDefault) {
          selected = address;
          break;
        }
      }

      selected ??= addresses.isEmpty ? null : addresses.first;

      setState(() {
        _pending = null;
        _addresses = addresses;
        _address = selected;
        _loading = false;
        _feeReady = selected == null;
      });

      if (selected != null) {
        await _resolveFee(selected, refreshPrices: refreshPrices);
      }
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  /// Pide la tarifa de envio PARA ESA DIRECCION.
  ///
  /// Se reusa el detalle del restaurante pasandole las coordenadas de la
  /// DIRECCION en vez de las del cliente. El backend resuelve en que zona cae
  /// y devuelve la tarifa — con la misma cuenta que va a hacer al crear el
  /// pedido, asi que lo que se ve y lo que se cobra salen del mismo codigo.
  ///
  /// Y de paso resuelve la otra pregunta: si la tarifa vuelve null, esa
  /// direccion queda FUERA de toda zona de reparto, y hay que decirlo antes
  /// de dejar confirmar.
  Future<void> _resolveFee(
    Address address, {
    bool refreshPrices = false,
  }) async {
    final version = ++_feeVersion;
    final int? restaurantId = ref.read(cartProvider).restaurantId;

    if (restaurantId == null) {
      return;
    }

    setState(() {
      _deliveryFee = null;
      _feeReady = false;
    });

    try {
      final RestaurantDetail detail =
          await RestaurantDetailRepository(ApiClient()).load(
            restaurantId,
            latitude: address.latitude,
            longitude: address.longitude,
          );

      if (!mounted || version != _feeVersion) {
        return;
      }

      final pricesChanged =
          refreshPrices &&
          await ref
              .read(cartProvider.notifier)
              .refreshPrices(
                restaurantId,
                detail.categories.expand((category) => category.products),
              );
      if (!mounted || version != _feeVersion) return;

      setState(() {
        _deliveryFee = detail.restaurant.deliveryFee;
        _feeReady = true;
        _menu = detail.categories
            .expand((category) => category.products)
            .where((product) => product.isAvailable)
            .toList();
        if (pricesChanged) {
          _error =
              'Cambió el precio de uno o más platos. Revisá el nuevo total antes de confirmar.';
        }
      });
    } on ApiException catch (error) {
      if (!mounted || version != _feeVersion) {
        return;
      }

      setState(() {
        _error = error.message;
        _feeReady = true;
      });
    }
  }

  /// El total a pagar: platos, envío y propina seleccionada.
  String get _total =>
      Money.add(<String>[_cart.subtotal, _deliveryFee ?? '0.00', _tipAmount]);

  /// Abre el selector de direcciones.
  ///
  /// El selector puede devolver TRES cosas: que eligio una, que quiere crear una
  /// nueva, o que quiere administrar las que tiene. Por eso devuelve un
  /// [_PickerResult] y no un `Address?`: "no eligio nada" y "quiere crear una"
  /// no son lo mismo.
  Future<void> _openAddressPicker() async {
    if (_pending != null || _sending) {
      return;
    }
    final _PickerResult? result = await showModalBottomSheet<_PickerResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.card),
        ),
      ),
      builder: (context) => Theme(
        data: AppTheme.client(Theme.of(context)),
        child: Material(
          type: MaterialType.transparency,
          child: _AddressPicker(
            addresses: _addresses,
            selectedId: _address?.id,
          ),
        ),
      ),
    );

    if (!mounted || result == null) {
      return;
    }

    if (result.action == _PickerAction.pick) {
      final Address address = result.address!;

      setState(() {
        _address = address;
        _error = null;
      });

      await _resolveFee(address);
      return;
    }

    if (result.action == _PickerAction.create) {
      final Address? created = await Navigator.of(context).push<Address>(
        MaterialPageRoute<Address>(
          builder: (BuildContext context) => const AddressFormScreen(),
        ),
      );

      if (!mounted) {
        return;
      }

      await _reloadAddresses();

      if (!mounted || created == null) {
        return;
      }

      // Si acaba de crear una, se elige sola: es la que quiere usar.
      setState(() {
        _address = created;
        _error = null;
      });

      await _resolveFee(created);
      return;
    }

    // Administrar: la pantalla completa, donde puede editar y borrar.
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => const AddressesScreen(),
      ),
    );

    if (!mounted) {
      return;
    }

    await _reloadAddresses();
  }

  /// Recarga SOLO la lista de direcciones, sin pisar cual esta elegida.
  ///
  /// No se usa _load() porque ese elige la predeterminada, y aca el cliente ya
  /// eligio: pisarle la eleccion seria peor que no recargar.
  Future<void> _reloadAddresses() async {
    final previousId = _address?.id;
    _feeVersion++;
    setState(() {
      _deliveryFee = null;
      _feeReady = false;
    });
    try {
      final api = await _session.client();
      final addresses = await AddressRepository(api).load();
      if (!mounted) return;
      Address? selected;
      for (final address in addresses) {
        if (address.id == previousId) selected = address;
      }
      selected ??= addresses.isEmpty ? null : addresses.first;
      setState(() {
        _addresses = addresses;
        _address = selected;
        _feeReady = selected == null;
      });
      if (selected != null) await _resolveFee(selected);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _feeReady = true;
      });
    }
  }

  Future<void> _confirm() async {
    final Cart cart = _cart;
    final Address? address = _address;
    final OrderRepository? repository = _repository;

    if (_sending ||
        _tipError != null ||
        repository == null ||
        (_pending == null &&
            (address == null || cart.isEmpty || _deliveryFee == null))) {
      return;
    }

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      final PendingOrder? original = _pending;
      final Order? recovered = original != null
          ? await repository.recoverPending()
          : null;
      if (original != null && recovered == null) {
        if (ref.read(cartProvider).isEmpty) {
          await ref.read(cartProvider.notifier).restore(original.cart);
        }
        await repository.complete();
        if (!mounted) {
          return;
        }
        setState(() {
          _selectedTip = original.tipAmount;
          _customTip = false;
          _pending = null;
          _sending = false;
        });
        await _load(selectedAddressId: original.address.id);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Carrito recuperado. Podés modificarlo y después confirmar. No se envió ningún pedido.',
              ),
            ),
          );
        }
        return;
      }

      final Order order =
          recovered ??
          await repository.create(
            cart: cart,
            address: address!,
            deliveryFee: _deliveryFee!,
            tipAmount: _tipAmount,
            notes: _notesController.text.trim().isEmpty
                ? null
                : _notesController.text.trim(),
          );

      // El carrito se vacia DESPUES de que el backend confirme el pedido.
      // Si se vaciara antes y la peticion fallara, el cliente se quedaria sin
      // pedido Y sin carrito — o sea, cargando todo de nuevo.
      final PendingOrder? submitted = await repository.loadPending();
      if (submitted != null && submitted.matchesCart(ref.read(cartProvider))) {
        await ref.read(cartProvider.notifier).clear();
      }
      await repository.complete();

      if (!mounted) {
        return;
      }

      // pushReplacement: el checkout de un pedido ya hecho no tiene por que
      // quedar en el historial de atras.
      Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => OrderSentScreen(
            orderId: order.id,
            restaurantName: order.restaurant.name,
            total: order.total,
            tipAmount: order.tipAmount,
            alreadySent: original != null,
          ),
        ),
      );
    } catch (error) {
      // Incluye respuestas ilegibles: pudieron llegar DESPUES de guardar el pedido.
      PendingOrder? pending = _pending;
      String message = error is ApiException
          ? error.message
          : 'No pudimos confirmar la respuesta. Reintentá para recuperar el mismo pedido.';
      try {
        pending = await repository.loadPending();
      } catch (_) {
        message =
            'No pudimos leer el intento guardado. Volvé a abrir esta pantalla antes de volver a pedir.';
      }
      if (!mounted) {
        return;
      }

      setState(() {
        _sending = false;
        _pending = pending;
        if (pending != null) {
          _address = pending.address;
          _deliveryFee = pending.deliveryFee;
          _feeReady = true;
        }
        _error = message;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) {
          return;
        }
        if (_scroll.hasClients) {
          await _scroll.animateTo(
            _scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      });
      if (pending == null &&
          error is ApiException &&
          error.statusCode == 422 &&
          address != null) {
        if (error.validationFields.contains('expected_address_version')) {
          await _reloadAddresses();
        } else {
          await _resolveFee(
            address,
            refreshPrices: error.validationFields.contains('items'),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final Cart currentCart = ref.watch(cartProvider);
    final Cart cart = _pending?.cart ?? currentCart;
    final theme = AppTheme.client(Theme.of(context));
    const tipPresets = ['0.00', '0.50', '1.00', '2.00'];
    final locked = _pending != null || _sending;
    final cartNotifier = ref.read(cartProvider.notifier);
    final empty = cart.isEmpty && !_sending;

    final bool canConfirm =
        !_loading &&
        !_sending &&
        _tipError == null &&
        _repository != null &&
        (_pending != null ||
            (_address != null && _deliveryFee != null && cart.isNotEmpty));

    final suggestions = locked
        ? const <Product>[]
        : (_menu.where((p) => cart.quantityOf(p.id) == 0).toList()..sort(
                (a, b) =>
                    Money.toCents(a.price).compareTo(Money.toCents(b.price)),
              ))
              .take(6)
              .toList();

    void add(Product product) => cartNotifier.add(
      product,
      restaurantId: cart.restaurantId!,
      restaurantName: cart.restaurantName ?? '',
    );

    return PopScope(
      canPop: !_sending,
      child: Theme(
        data: theme,
        child: Scaffold(
          backgroundColor: const Color(0xFFF6F6F7),
          appBar: AppBar(
            backgroundColor: Colors.white,
            foregroundColor: AppTheme.ink,
            surfaceTintColor: Colors.transparent,
            title: const Text(
              'Tu pedido',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
          ),
          body: _loading
              ? const Center(child: CircularProgressIndicator())
              : empty
              ? const _EmptyCart()
              // Columna y no lista perezosa: al deslizar no se desmontan la
              // nota que se esta escribiendo ni el mapa (que se volveria a
              // descargar).
              : SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.only(bottom: 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (_pending != null)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(20, 14, 20, 4),
                          child: _ErrorBox(
                            message:
                                'Revisá si el pedido llegó al restaurante. Recuperar no envía un pedido nuevo.',
                          ),
                        ),
                      _CheckoutSection(
                        children: <Widget>[
                          _SectionTitle(cart.restaurantName ?? 'Tus platos'),
                          for (final CartItem item in cart.items)
                            _ItemLine(
                              item: item,
                              onDecrease: locked
                                  ? null
                                  : () =>
                                        cartNotifier.decrease(item.product.id),
                              onIncrease: locked
                                  ? null
                                  : () => add(item.product),
                            ),
                          if (!locked)
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              children: [
                                if (widget.canAddMore)
                                  TextButton.icon(
                                    onPressed: () =>
                                        Navigator.of(context).pop(),
                                    icon: const Icon(
                                      Icons.add_rounded,
                                      size: 20,
                                    ),
                                    label: const Text('Agregar más platos'),
                                  ),
                                TextButton(
                                  onPressed: cartNotifier.clear,
                                  style: TextButton.styleFrom(
                                    foregroundColor: AppTheme.coralDeep,
                                  ),
                                  child: const Text('Vaciar carrito'),
                                ),
                              ],
                            ),
                        ],
                      ),
                      if (suggestions.isNotEmpty)
                        _CheckoutSection(
                          children: <Widget>[
                            const _SectionTitle('¿Le agregás algo?'),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              clipBehavior: Clip.none,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 12,
                                children: [
                                  for (final product in suggestions)
                                    _Suggestion(
                                      product: product,
                                      onAdd: () => add(product),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      if (!_guest) ...[
                        _CheckoutSection(
                          children: <Widget>[
                            const _SectionTitle('Entrega'),
                            _AddressCard(
                              address: _address,
                              onTap: _openAddressPicker,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            TextField(
                              key: const ValueKey('checkout-notes'),
                              controller: _notesController,
                              enabled: !locked,
                              maxLength: 255,
                              minLines: 1,
                              maxLines: 3,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: const InputDecoration(
                                labelText: 'Nota para la cocina (opcional)',
                                hintText: 'Ej.: la carne bien cocida',
                                counterText: '',
                              ),
                            ),
                          ],
                        ),
                        _CheckoutSection(
                          children: <Widget>[
                            const _SectionTitle('Propina al motorista'),
                            const Text(
                              'Opcional. El 100 % es para quien te lleva el pedido.',
                              style: TextStyle(
                                color: AppTheme.inkMuted,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                for (final amount in [...tipPresets, null])
                                  ChoiceChip(
                                    showCheckmark: false,
                                    backgroundColor: Colors.white,
                                    selectedColor: AppTheme.ink,
                                    disabledColor: AppTheme.fill,
                                    side: const BorderSide(
                                      color: Color(0xFFDADDE1),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    labelStyle: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: WidgetStateColor.resolveWith(
                                        (states) =>
                                            states.contains(
                                                  WidgetState.selected,
                                                ) &&
                                                !states.contains(
                                                  WidgetState.disabled,
                                                )
                                            ? Colors.white
                                            : AppTheme.ink,
                                      ),
                                    ),
                                    label: Text(switch (amount) {
                                      null => 'Otro monto',
                                      '0.00' => 'Sin propina',
                                      _ => '\$$amount',
                                    }),
                                    selected: amount == null
                                        ? _customTip ||
                                              (_pending != null &&
                                                  !tipPresets.contains(
                                                    _tipAmount,
                                                  ))
                                        : !_customTip && _tipAmount == amount,
                                    onSelected: locked
                                        ? null
                                        : (_) => setState(() {
                                            _customTip = amount == null;
                                            if (amount != null) {
                                              _selectedTip = amount;
                                            }
                                          }),
                                  ),
                              ],
                            ),
                            if (_customTip && _pending == null) ...<Widget>[
                              const SizedBox(height: AppSpacing.sm),
                              TextField(
                                controller: _tipController,
                                enabled: !_sending,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: InputDecoration(
                                  labelText: 'Propina personalizada',
                                  prefixText: '\$ ',
                                  helperText: 'Hasta \$100.00',
                                  errorText: _tipError,
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                            ],
                          ],
                        ),
                        _CheckoutSection(
                          children: <Widget>[
                            const _SectionTitle('Resumen'),
                            _SummaryRow(
                              label: 'Subtotal',
                              value: '\$${cart.subtotal}',
                            ),
                            _SummaryRow(
                              label: 'Envío',
                              value: _feeReady
                                  ? (_deliveryFee == null
                                        ? '—'
                                        : '\$$_deliveryFee')
                                  : '...',
                              hint:
                                  _feeReady &&
                                      _address != null &&
                                      _deliveryFee == null &&
                                      _error == null
                                  ? 'No llegamos a esa dirección'
                                  : null,
                            ),
                            _SummaryRow(
                              label: 'Propina',
                              value: '\$$_tipAmount',
                            ),
                          ],
                        ),
                      ],
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                          child: Column(
                            children: [
                              _ErrorBox(message: _error!),
                              TextButton(
                                onPressed: _sending
                                    ? null
                                    : () => _load(
                                        selectedAddressId: _address?.id,
                                        refreshPrices: true,
                                      ),
                                child: const Text('Actualizar'),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
          bottomNavigationBar: _loading || empty
              ? null
              : Material(
                  color: Colors.white,
                  child: SafeArea(
                    top: false,
                    child: Container(
                      decoration: const BoxDecoration(
                        border: Border(top: BorderSide(color: AppTheme.line)),
                      ),
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _guest ? 'Subtotal' : 'Total',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      _guest
                                          ? 'El envío se calcula con tu dirección'
                                          : 'Pagás en efectivo al recibir',
                                      style: TextStyle(
                                        color: AppTheme.inkMuted,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                _guest
                                    ? '\$${cart.subtotal}'
                                    : _deliveryFee == null
                                    ? '—'
                                    : '\$$_total',
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          CheckoutAction(
                            _guest
                                ? 'Entrar para pedir'
                                : _pending == null
                                ? 'Hacer pedido'
                                : 'Recuperar pedido',
                            onPressed: _guest
                                ? () => Navigator.of(context).pop(true)
                                : canConfirm
                                ? _confirm
                                : null,
                            loading: _sending,
                          ),
                          if (!_guest &&
                              !canConfirm &&
                              !_sending &&
                              _tipError == null) ...<Widget>[
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              _address != null && !_feeReady
                                  ? 'Calculando el envío…'
                                  : _error != null
                                  ? 'Revisá el aviso de arriba y tocá Actualizar.'
                                  : _feeReady &&
                                        _address != null &&
                                        _deliveryFee == null
                                  ? 'Todavía no llegamos a esa dirección. Probá con otra.'
                                  : 'Elegí una dirección para continuar.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppTheme.coralDeep,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart();

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        children: [
          const Icon(
            Icons.shopping_bag_outlined,
            size: 48,
            color: AppTheme.inkMuted,
          ),
          const SizedBox(height: AppSpacing.md),
          const Text(
            'Tu carrito está vacío.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('Volver al menú'),
          ),
        ],
      ),
    ),
  );
}

/// Un bloque blanco a todo el ancho; el fondo gris los separa.
class _CheckoutSection extends StatelessWidget {
  const _CheckoutSection({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
    color: Colors.white,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

/// El titulo de una seccion.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Text(
      title,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
    ),
  );
}

/// La direccion elegida sobre un mapa quieto, con el boton para cambiarla.
class _AddressCard extends StatelessWidget {
  const _AddressCard({required this.address, required this.onTap});

  final Address? address;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final address = this.address;
    const muted = TextStyle(color: AppTheme.inkMuted, fontSize: 13);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: Color(0xFFDADDE1)),
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          children: [
            if (address != null)
              // Es solo una vista: ni gestos ni foco (el mapa lo pide solo).
              ExcludeFocus(
                child: IgnorePointer(
                  child: TorogoMap(
                    // El mapa solo mira el centro al crearse.
                    key: ValueKey((address.latitude, address.longitude)),
                    height: 110,
                    points: [
                      MapPoint(
                        latitude: address.latitude,
                        longitude: address.longitude,
                        icon: Icons.home_rounded,
                        color: AppTheme.ink,
                      ),
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: address == null
                        ? const Text(
                            'Elegí una dirección',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                address.label,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(address.address, style: muted),
                              if (address.reference?.isNotEmpty ?? false)
                                Text(address.reference!, style: muted)
                              else
                                const Text(
                                  'Sin punto de referencia. Agregalo para que el motorista llegue fácil.',
                                  style: TextStyle(
                                    color: AppTheme.warning,
                                    fontSize: 13,
                                  ),
                                ),
                            ],
                          ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Cambiar',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Un plato del pedido con sus botones de cantidad. Quitar la ultima unidad
/// saca el plato.
class _ItemLine extends StatelessWidget {
  const _ItemLine({required this.item, this.onDecrease, this.onIncrease});

  final CartItem item;
  final VoidCallback? onDecrease;
  final VoidCallback? onIncrease;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 12),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: AppTheme.line)),
    ),
    child: Row(
      children: [
        CheckoutThumbnail(item.product.imageUrl),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.product.name,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (item.quantity > 1)
                Text(
                  '\$${item.product.price} c/u',
                  style: const TextStyle(
                    color: AppTheme.inkMuted,
                    fontSize: 13,
                  ),
                ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(
                      '\$${item.subtotal}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppTheme.fill,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _step(
                            'Quitar una unidad de ${item.product.name}',
                            Icons.remove_rounded,
                            onDecrease,
                          ),
                          Text(
                            '${item.quantity}',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          _step(
                            'Agregar una unidad de ${item.product.name}',
                            Icons.add_rounded,
                            onIncrease,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _step(String tooltip, IconData icon, VoidCallback? onPressed) =>
      IconButton(
        tooltip: tooltip,
        style: IconButton.styleFrom(minimumSize: const Size.square(48)),
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
      );
}

/// Otro plato del mismo restaurante, para sumarlo con un toque.
class _Suggestion extends StatelessWidget {
  const _Suggestion({required this.product, required this.onAdd});

  final Product product;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 124,
    child: Tooltip(
      message: 'Agregar ${product.name}',
      child: InkWell(
        onTap: onAdd,
        borderRadius: BorderRadius.circular(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                CheckoutThumbnail(product.imageUrl, size: 124),
                const Positioned(
                  right: 6,
                  bottom: 6,
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: Colors.white,
                    child: Icon(Icons.add, size: 20, color: AppTheme.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              product.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            Text(
              '\$${product.price}',
              style: const TextStyle(color: AppTheme.inkMuted, fontSize: 13),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Una fila del resumen: "Subtotal $3.00".
class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value, this.hint});

  final String label;
  final String value;
  final String? hint;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                style: const TextStyle(color: AppTheme.inkMuted),
              ),
            ),
            Text(value),
          ],
        ),
        if (hint != null)
          Text(
            hint!,
            style: const TextStyle(color: AppTheme.coralDeep, fontSize: 13),
          ),
      ],
    ),
  );
}

/// Que puede responder el selector de direcciones.
enum _PickerAction { pick, create, manage }

/// La respuesta del selector: que quiso hacer el cliente, y cual eligio si
/// eligio alguna.
class _PickerResult {
  const _PickerResult(this.action, [this.address]);

  final _PickerAction action;
  final Address? address;
}

/// La lista de direcciones para elegir.
class _AddressPicker extends StatelessWidget {
  const _AddressPicker({required this.addresses, required this.selectedId});

  final List<Address> addresses;
  final int? selectedId;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: CheckoutHeading('¿Dónde te lo llevamos?')),
              IconButton(
                tooltip: 'Cerrar direcciones',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (addresses.isEmpty)
            const Text('Todavía no tenés direcciones guardadas.'),
          for (final address in addresses) ...[
            Semantics(
              selected: address.id == selectedId,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  address.id == selectedId
                      ? Icons.check_circle_outline_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: address.id == selectedId
                      ? AppTheme.success
                      : AppTheme.inkMuted,
                ),
                title: Text(
                  address.label,
                  style: TextStyle(
                    color: address.id == selectedId
                        ? AppTheme.success
                        : AppTheme.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(address.address),
                    if (address.isDefault) const Text('Predeterminada'),
                  ],
                ),
                onTap: () => Navigator.of(
                  context,
                ).pop(_PickerResult(_PickerAction.pick, address)),
              ),
            ),
            const Divider(height: 1),
          ],
          const SizedBox(height: AppSpacing.md),
          CheckoutAction(
            'Nueva dirección',
            icon: Icons.add_rounded,
            onPressed: () => Navigator.of(
              context,
            ).pop(const _PickerResult(_PickerAction.create)),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => Navigator.of(
                context,
              ).pop(const _PickerResult(_PickerAction.manage)),
              child: const Text('Administrar mis direcciones'),
            ),
          ),
        ],
      ),
    ),
  );
}

/// El aviso de error que devolvio el backend.
class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: const Color(0xFFFDF1EE),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.error_outline_rounded, color: AppTheme.coralDeep),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: text.bodyMedium?.copyWith(color: AppTheme.ink),
            ),
          ),
        ],
      ),
    );
  }
}
