import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api_client.dart';
import '../../../core/app_icons.dart';
import '../../../core/auth_storage.dart';
import '../../../core/location.dart';
import '../../../core/money.dart';
import '../../../core/session.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/torogo_map.dart';
import '../../../core/widgets/web_layout.dart';
import '../../../models/address.dart';
import '../../../models/order.dart';
import '../../../models/product.dart';
import '../../../models/restaurant.dart';
import '../../../models/user.dart';
import '../../shared/client_personal_info_sheet.dart';
import '../carrito/cart.dart';
import '../carrito/cart_item_line.dart';
import '../carrito/cart_provider.dart';
import '../checkout_appearance.dart';
import '../direcciones/address_form_screen.dart';
import '../direcciones/address_repository.dart';
import '../direcciones/addresses_screen.dart';
import '../home/home_screen.dart';
import '../restaurante/restaurant_detail_repository.dart';
import '../restaurante/restaurant_detail_screen.dart';
import 'home_orders.dart';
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

  /// El restaurante cerro: el carrito se guarda, pero no se puede pedir.
  bool _closed = false;
  int _feeVersion = 0;

  /// Llega con la tarifa: es la foto y el tiempo de arriba, y la carta a la
  /// que vuelve «Agregar más platos».
  Restaurant? _restaurant;

  /// Con cuánto va a pagar. null = exacto.
  String? _cash;
  bool _customCash = false;
  final TextEditingController _cashController = TextEditingController();

  /// Dónde está la persona, para avisarle si la dirección le queda lejos. Se
  /// busca al abrir, para no hacerla esperar al pedir.
  final Future<Place> _here = LocationService().current(ask: false);

  /// La dirección lejana que ya confirmó: no se le pregunta otra vez.
  Address? _farConfirmed;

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
  final TextEditingController _referenceController = TextEditingController();

  /// El menu del restaurante, que ya llega con la tarifa: de ahi salen las
  /// sugerencias.
  List<Product> _menu = const <Product>[];

  @override
  void dispose() {
    _tipController.dispose();
    _cashController.dispose();
    _notesController.dispose();
    _referenceController.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _referenceChanged =>
      _address != null &&
      _referenceController.text.trim() != (_address!.reference ?? '').trim();

  /// Si se recarga la misma dirección, lo que la persona ya escribió se queda,
  /// salvo que la referencia guardada sea otra: esa es más nueva.
  void _useAddress(Address? address) {
    final typed =
        address?.id == _address?.id &&
        address?.reference == _address?.reference &&
        _referenceChanged;
    _address = address;
    if (!typed) _referenceController.text = address?.reference ?? '';
  }

  /// Guarda la referencia escrita aquí en la dirección, para este pedido y los
  /// que siguen.
  Future<Address> _saveReference(Address address) async {
    if (!_referenceChanged) return address;
    final reference = _referenceController.text.trim();
    final saved = await AddressRepository(await _session.client()).update(
      id: address.id,
      label: address.label,
      address: address.address,
      reference: reference.isEmpty ? null : reference,
      latitude: address.latitude,
      longitude: address.longitude,
      expectedVersion: address.deliveryVersion,
    );
    if (mounted) {
      setState(() {
        _addresses = [for (final a in _addresses) a.id == saved.id ? saved : a];
        // Es el mismo lugar: si ya dijo que ahí, no se le pregunta otra vez.
        if (_farConfirmed == address) _farConfirmed = saved;
        _useAddress(saved);
      });
    }
    return saved;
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

  String? get _cashWith {
    if (_pending case final pending?) return pending.cashWith;
    if (!_customCash) return _cash;
    final value = _cashController.text.trim().replaceAll(',', '.');
    return RegExp(r'^\d{1,6}(?:\.\d{1,2})?$').hasMatch(value)
        ? Money.fromCents(Money.toCents(value))
        : null;
  }

  /// Si al agregar platos el billete elegido ya no alcanza, se dice: cambiarlo
  /// solo haría que el motorista llegue sin vuelto.
  String? get _cashError {
    if (_pending != null || _deliveryFee == null) return null;
    final cash = _cashWith;
    if (cash == null) {
      return _customCash
          ? 'Escribí el monto en números, como 20 o 20.50.'
          : null;
    }
    final change = Money.toCents(cash) - Money.toCents(_total);
    if (change < 0) return 'Con \$$cash no alcanza para \$$_total.';
    return change > Money.maxChange
        ? 'El motorista lleva hasta \$${Money.fromCents(Money.maxChange)} de vuelto.'
        : null;
  }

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
        await _resolveFee(null);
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
          _useAddress(pending.address);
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
        _useAddress(selected);
        _loading = false;
        _feeReady = selected == null;
      });

      await _resolveFee(selected, refreshPrices: refreshPrices);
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
  ///
  /// Sin dirección (o sin cuenta) no hay tarifa, pero sí la foto y la carta.
  Future<void> _resolveFee(
    Address? address, {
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
            latitude: address?.latitude,
            longitude: address?.longitude,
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
        _restaurant = detail.restaurant;
        _deliveryFee = address == null ? null : detail.restaurant.deliveryFee;
        _closed = !detail.restaurant.isOpen;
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
      builder: (context) => Material(
        type: MaterialType.transparency,
        child: _AddressPicker(addresses: _addresses, selectedId: _address?.id),
      ),
    );

    if (!mounted || result == null) {
      return;
    }

    if (result.action == _PickerAction.pick) {
      final Address address = result.address!;

      setState(() {
        _useAddress(address);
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
        _useAddress(created);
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
        _useAddress(selected);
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

  /// El servidor no acepta pedidos sin teléfono: lo pide aquí mismo y, al
  /// guardarlo, manda el pedido.
  Future<void> _askPhone() async {
    // El botón sigue apagado hasta abrir la hoja: otro toque abriría dos.
    setState(() => _sending = true);
    try {
      final api = await _session.client();
      final user = User.fromJson(await api.get('/me'));
      if (!mounted) return;
      setState(() => _sending = false);
      final saved = await ClientPersonalInfoSheet.show(
        context,
        user,
        forOrder: true,
      );
      if (mounted && saved != null) await _confirm();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = error.message;
      });
    }
  }

  /// Quien pide desde el trabajo puede tener elegida su casa sin fijarse.
  Future<void> _order() async {
    final address = _address;
    if (_pending == null && address != null && address != _farConfirmed) {
      setState(() => _sending = true);
      var here = await _here.timeout(
        const Duration(seconds: 2),
        onTimeout: () => LocationService.fallback,
      );
      if (!mounted) return;
      setState(() => _sending = false);
      if (!here.isReal) here = ref.read(homeVisitProvider).gps ?? here;
      final meters = here.metersTo(address.latitude, address.longitude);
      if (here.isReal && meters > 300) {
        final there = await _askFar(address, meters);
        if (!mounted || there == null) return;
        if (!there) return _openAddressPicker();
        _farConfirmed = address;
      }
    }
    await _confirm();
  }

  /// true = que lo lleven ahí; false = quiere otra dirección.
  Future<bool?> _askFar(Address address, double meters) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('¿Te lo llevamos ahí?'),
      content: Text(
        'Estás a ${meters < 1000 ? '${meters.round()} m' : '${(meters / 1000).toStringAsFixed(1)} km'} '
        'de «${address.label}»: ${address.address}.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cambiar dirección'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Sí, ahí'),
        ),
      ],
    ),
  );

  Future<void> _confirm() async {
    final Cart cart = _cart;
    final Address? address = _address;
    final OrderRepository? repository = _repository;

    if (_sending ||
        _tipError != null ||
        _cashError != null ||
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
          _cash = original.cashWith;
          _customCash = false;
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
            address: await _saveReference(address!),
            deliveryFee: _deliveryFee!,
            tipAmount: _tipAmount,
            cashWith: _cashWith,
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

      ref.invalidate(activeOrdersProvider);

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
          _useAddress(pending.address);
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
        if (error.validationFields.contains('phone')) {
          await _askPhone();
        } else if (error.validationFields.contains(
          'expected_address_version',
        )) {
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
    const tipPresets = ['0.00', '0.50', '1.00', '2.00'];
    final locked = _pending != null || _sending;
    final cartNotifier = ref.read(cartProvider.notifier);
    final empty = cart.isEmpty && !_sending;

    final bool canConfirm =
        !_loading &&
        !_sending &&
        _tipError == null &&
        _cashError == null &&
        _repository != null &&
        (_pending != null ||
            (!_closed &&
                _address != null &&
                _deliveryFee != null &&
                cart.isNotEmpty));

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

    final pendingNotice = <Widget>[
      if (_pending != null)
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 14, 20, 4),
          child: _ErrorBox(
            message:
                'Revisá si el pedido llegó al restaurante. Recuperar no envía un pedido nuevo.',
          ),
        ),
    ];
    final items = _CheckoutSection(
      children: <Widget>[
        Row(
          children: [
            CheckoutThumbnail(_restaurant?.logoUrl, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cart.restaurantName ?? 'Tus platos',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (_restaurant case final restaurant?)
                    Text(
                      _closed
                          ? 'Cerrado en este momento'
                          : restaurant.arrivalLabel == null
                          ? 'Preparación ${restaurant.preparationTimeLabel}'
                          : 'Llega en ${restaurant.arrivalLabel}',
                      style: const TextStyle(
                        color: AppTheme.inkMuted,
                        fontSize: 13,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        for (final CartItem item in cart.items)
          CartItemLine(
            item: item,
            onDecrease: locked
                ? null
                : () => cartNotifier.decrease(item.product.id),
            onIncrease: locked ? null : () => add(item.product),
          ),
        if (!locked)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              if (widget.canAddMore || _restaurant != null)
                TextButton.icon(
                  onPressed: () {
                    if (widget.canAddMore) return Navigator.of(context).pop();
                    // Sin dirección, el mismo lugar que usa el Inicio: así la
                    // carta muestra el envío.
                    final visit = ref.read(homeVisitProvider);
                    final place =
                        visit.picked ?? visit.gps ?? LocationService.fallback;
                    Navigator.of(context).pop(
                      RestaurantDetailScreen(
                        restaurant: _restaurant!,
                        latitude: _address?.latitude ?? place.latitude,
                        longitude: _address?.longitude ?? place.longitude,
                      ),
                    );
                  },
                  icon: const Icon(AppIcons.add, size: 20),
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
    );
    final extras = <Widget>[
      if (suggestions.isNotEmpty)
        _CheckoutSection(
          children: <Widget>[
            const _SectionTitle('¿Le agregás algo?'),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              // En el celular pasa hasta el borde; en ancho saldría del cuadro.
              clipBehavior: isWide(context) ? Clip.hardEdge : Clip.none,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  for (final product in suggestions)
                    _Suggestion(product: product, onAdd: () => add(product)),
                ],
              ),
            ),
          ],
        ),
    ];
    final cash = _cashWith;
    final change = Money.change(cash, _total);
    // El billete elegido se queda a la vista aunque cambie el total.
    final bills = {
      ...const ['5.00', '10.00', '20.00', '50.00', '100.00']
          .where((bill) {
            final change = Money.toCents(bill) - Money.toCents(_total);
            return change > 0 && change <= Money.maxChange;
          })
          .take(2),
      if (!_customCash) ?cash,
    }.toList()..sort((a, b) => Money.toCents(a).compareTo(Money.toCents(b)));
    final payment = _CheckoutSection(
      children: [
        const Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _SectionTitle('Pago'),
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                Icon(AppIcons.cash, size: 20, color: AppTheme.success),
                Flexible(
                  child: Text(
                    'Efectivo al recibir',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ],
        ),
        const Text(
          '¿Con cuánto vas a pagar?',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            _AmountChip(
              label: 'Exacto',
              selected: !_customCash && cash == null,
              onTap: locked
                  ? null
                  : () => setState(() {
                      _cash = null;
                      _customCash = false;
                    }),
            ),
            for (final bill in bills)
              _AmountChip(
                label: '\$${bill.replaceFirst('.00', '')}',
                selected: !_customCash && cash == bill,
                onTap: locked
                    ? null
                    : () => setState(() {
                        _cash = bill;
                        _customCash = false;
                      }),
              ),
            _AmountChip(
              label: 'Otro',
              selected: _customCash,
              onTap: locked ? null : () => setState(() => _customCash = true),
            ),
          ],
        ),
        if (_customCash && _pending == null) ...[
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: const ValueKey('checkout-cash'),
            controller: _cashController,
            enabled: !_sending,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Con cuánto vas a pagar',
              prefixText: '\$ ',
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
        const SizedBox(height: 10),
        Semantics(
          liveRegion: true,
          child: Text(
            _cashError ??
                (change == null
                    ? 'Tené listos \$$_total.'
                    : 'El motorista llevará \$$change de vuelto.'),
            style: TextStyle(
              color: _cashError == null
                  ? AppTheme.inkMuted
                  : AppTheme.coralDeep,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
    final delivery = <Widget>[
      if (!_guest) ...[
        _CheckoutSection(
          children: <Widget>[
            const _SectionTitle('Entrega'),
            _AddressCard(address: _address, onTap: _openAddressPicker),
            if (_address != null)
              _NoteField(
                key: const ValueKey('checkout-reference'),
                label: 'Punto de referencia para el motorista',
                hint: 'Ej.: portón verde, frente a la iglesia',
                helper: 'Se guarda en esta dirección al hacer el pedido.',
                controller: _referenceController,
                enabled: !locked,
              ),
            _NoteField(
              key: const ValueKey('checkout-notes'),
              label: 'Nota para la cocina (opcional)',
              hint: 'Ej.: la carne bien cocida',
              controller: _notesController,
              enabled: !locked,
            ),
          ],
        ),
        if (_deliveryFee != null) payment,
        _CheckoutSection(
          children: <Widget>[
            const _SectionTitle('Propina al motorista'),
            const Text(
              'Opcional. El 100 % es para quien te lleva el pedido.',
              style: TextStyle(color: AppTheme.inkMuted, fontSize: 13),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final amount in [...tipPresets, null])
                  _AmountChip(
                    label: switch (amount) {
                      null => 'Otro monto',
                      '0.00' => 'Sin propina',
                      _ => '\$$amount',
                    },
                    selected: amount == null
                        ? _customTip ||
                              (_pending != null &&
                                  !tipPresets.contains(_tipAmount))
                        : !_customTip && _tipAmount == amount,
                    onTap: locked
                        ? null
                        : () => setState(() {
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
                keyboardType: const TextInputType.numberWithOptions(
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
      ],
    ];
    final summary = <Widget>[
      if (!_guest)
        _CheckoutSection(
          children: <Widget>[
            const _SectionTitle('Resumen'),
            _SummaryRow(label: 'Subtotal', value: '\$${cart.subtotal}'),
            _SummaryRow(
              label: 'Envío',
              value: _feeReady
                  ? (_deliveryFee == null ? '—' : '\$$_deliveryFee')
                  : '...',
              hint:
                  _feeReady &&
                      _address != null &&
                      _deliveryFee == null &&
                      _error == null
                  ? 'No llegamos a esa dirección'
                  : null,
            ),
            _SummaryRow(label: 'Propina', value: '\$$_tipAmount'),
          ],
        ),
    ];
    final problem = <Widget>[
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
    ];
    final confirm = Material(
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
                          style: TextStyle(fontWeight: FontWeight.w800),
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
                    ? _order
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
                      : _cashError != null
                      ? _cashError!
                      : _closed
                      ? '${cart.restaurantName ?? 'El restaurante'} está cerrado en este momento. Tu carrito queda guardado para cuando abra.'
                      : _error != null
                      ? 'Revisá el aviso de arriba y tocá Actualizar.'
                      : _feeReady && _address != null && _deliveryFee == null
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
    );
    final wide = isWide(context);

    return PopScope(
      canPop: !_sending,
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F6F7),
        appBar: AppBar(
          title: const Text(
            'Tu pedido',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : empty
            ? const _EmptyCart()
            : wide
            ? SingleChildScrollView(
                controller: _scroll,
                padding: pageSides(
                  context,
                  max: 1136,
                ).copyWith(top: 24, bottom: 48),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 32,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ...pendingNotice,
                          if (_guest) items,
                          ...delivery,
                          ...extras,
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 380,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!_guest) items,
                          ...summary,
                          ...problem,
                          const SizedBox(height: 10),
                          confirm,
                        ],
                      ),
                    ),
                  ],
                ),
              )
            // Columna y no lista perezosa: al deslizar no se desmontan la
            // nota que se esta escribiendo ni el mapa (que se volveria a
            // descargar).
            : SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.only(bottom: 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    ...pendingNotice,
                    items,
                    ...extras,
                    ...delivery,
                    ...summary,
                    ...problem,
                  ],
                ),
              ),
        bottomNavigationBar: _loading || empty || wide ? null : confirm,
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
          const Icon(AppIcons.bag, size: 48, color: AppTheme.inkMuted),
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
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(isWide(context) ? 20 : 0),
    ),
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
                        icon: AppIcons.home,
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

/// Un texto corto con el título arriba: así se lee completo con letra grande.
class _NoteField extends StatelessWidget {
  const _NoteField({
    super.key,
    required this.label,
    required this.hint,
    required this.controller,
    required this.enabled,
    this.helper,
  });

  final String label;
  final String hint;
  final String? helper;
  final TextEditingController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        ExcludeSemantics(
          child: Text(
            label,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ),
        Semantics(
          label: label,
          child: TextField(
            controller: controller,
            enabled: enabled,
            maxLength: 255,
            minLines: 1,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: hint,
              hintMaxLines: 2,
              helperText: helper,
              helperMaxLines: 2,
              counterText: '',
            ),
          ),
        ),
      ],
    ),
  );
}

/// Un monto para elegir: la propina o el billete.
class _AmountChip extends StatelessWidget {
  const _AmountChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    showCheckmark: false,
    backgroundColor: Colors.white,
    selectedColor: AppTheme.ink,
    disabledColor: AppTheme.fill,
    side: const BorderSide(color: Color(0xFFDADDE1)),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    labelStyle: TextStyle(
      fontWeight: FontWeight.w700,
      color: WidgetStateColor.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) &&
                !states.contains(WidgetState.disabled)
            ? Colors.white
            : AppTheme.ink,
      ),
    ),
    label: Text(label),
    selected: selected,
    onSelected: onTap == null ? null : (_) => onTap!(),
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
                    child: Icon(AppIcons.add, size: 20, color: AppTheme.ink),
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
                icon: const Icon(AppIcons.close),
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
                      ? AppIcons.done
                      : AppIcons.unselected,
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
            icon: AppIcons.add,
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
          const Icon(AppIcons.error, color: AppTheme.coralDeep),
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
