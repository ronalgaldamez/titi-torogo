import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/api_client.dart';
import '../../../core/location.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/torogo_map.dart';
import '../../../core/widgets/torogo_wordmark.dart';
import '../../../core/widgets/web_layout.dart';
import '../../../core/widgets/food_category_icon.dart';
import '../../../models/delivery_zone.dart';
import '../../../models/restaurant.dart';
import '../../../models/food_category.dart';
import '../../../models/order.dart';
import '../pedido/home_orders.dart';
import '../pedido/my_orders_screen.dart';
import '../pedido/order_tracking_screen.dart';
import '../../shared/account_profile.dart';
import '../../shared/client_profile_widgets.dart';
import '../carrito/cart_bar.dart';
import '../carrito/cart_provider.dart';
import '../restaurante/restaurant_detail_screen.dart';
import 'place_picker_screen.dart';
import 'categories_screen.dart';
import 'home_repository.dart';
import 'widgets/home_sections.dart';
import 'widgets/iphone_hint.dart';
import 'widgets/restaurant_card.dart';

/// Lo que el Inicio recuerda aunque se arme de nuevo (pasa al entrar a la
/// cuenta).
class HomeVisit {
  /// El punto que marco en el mapa: manda sobre el GPS.
  Place? picked;

  /// Lo último que dijo el GPS: el carrito lo usa si el GPS tarda.
  Place? gps;

  /// Lo que se toco en la portada de la web. Se usa una sola vez.
  Map<String, String> link = Uri.base.queryParameters;
}

final homeVisitProvider = Provider((ref) => HomeVisit());

/// El Home del cliente: los restaurantes que SI entregan donde esta.
///
/// No es "los mas cercanos": es la interseccion entre su ubicacion y las
/// zonas de reparto que dibujamos en Google My Maps.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({this.onLogout, this.onLogin, super.key});

  /// Cerrar sesion. Si viene null, NO se muestra el boton: pasa cuando el
  /// usuario entro con "Explorar sin cuenta" y no tiene sesion que cerrar.
  final Future<void> Function()? onLogout;

  /// Lleva a «Entrar» a quien esta mirando sin cuenta.
  final VoidCallback? onLogin;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  /// Donde creemos que esta el cliente.
  ///
  /// Arranca en la ubicacion de respaldo y se reemplaza por la del telefono en
  /// cuanto llega. La marca `isReal` es la que decide si mostramos el aviso de
  /// "ubicacion aproximada".
  Place _place = LocationService.fallback;

  late final HomeRepository _repository;
  late Future<HomeData> _future;
  int _tab = 0;
  int? _categoryId;

  late final _visit = ref.read(homeVisitProvider);
  bool _onlyOpen = false;
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _repository = HomeRepository(ApiClient());
    _future = _start();
    // Lo que se toco en la portada de la web: categoria, restaurante o mapa.
    final link = _visit.link;
    _visit.link = const {};
    _categoryId = int.tryParse(link['categoria'] ?? '');
    _search.text = link['buscar'] ?? '';
    if (link.containsKey('mapa')) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _pickPlace());
    }
  }

  /// Pide la ubicacion y DESPUES carga los restaurantes.
  ///
  /// El orden importa: el Home no pregunta "que restaurantes hay", pregunta
  /// "que puedo entregar DONDE ESTAS". Sin la ubicacion no hay que preguntar.
  ///
  /// Pero no se espera mas de 4 segundos: una computadora puede no saber nunca
  /// donde esta. Se muestra la zona, y si la ubicacion llega despues, se usa.
  Future<HomeData> _start() async {
    Place? found = _visit.picked;
    if (found == null) {
      final search = LocationService().current();
      found = await search.timeout(
        const Duration(seconds: 4),
        onTimeout: () {
          search.then(_foundLate);
          return _visit.gps ?? LocationService.fallback;
        },
      );
    }
    if (found.isReal && !identical(found, _visit.picked)) _visit.gps = found;
    // Se vuelve a mirar: pudo marcar el punto mientras el GPS buscaba.
    final Place place = _visit.picked ?? found;

    if (mounted) {
      setState(() => _place = place);
    }

    return _load();
  }

  Future<void> _foundLate(Place place) async {
    if (!place.isReal) return;
    _visit.gps = place;
    if (!mounted || _visit.picked != null) return;
    // Si ya se estaba usando ese lugar, no hace falta cargar todo de nuevo.
    final same =
        _place.isReal &&
        place.metersTo(_place.latitude, _place.longitude) < 100;
    if (same) return setState(() => _place = place);
    try {
      // La lista de antes sigue a la vista hasta tener la nueva.
      final data = await _repository.load(
        latitude: place.latitude,
        longitude: place.longitude,
      );
      if (!mounted || _visit.picked != null) return;
      setState(() {
        _place = place;
        _future = SynchronousFuture(data);
      });
    } catch (_) {
      // Sin internet se queda con la lista que ya tenia.
    }
  }

  Future<HomeData> _load() {
    return _repository.load(
      latitude: _place.latitude,
      longitude: _place.longitude,
    );
  }

  Future<void> _pickPlace({bool outside = false}) async {
    final Place? place = await PlacePickerScreen.open(
      context,
      // Desde afuera habria que arrastrar el mapa lejos: abre en la zona. Pero
      // el punto que ya marco se respeta: quizas solo quiere moverlo un poco.
      outside && _visit.picked == null ? LocationService.fallback : _place,
    );
    if (place == null || !mounted) return;
    _visit.picked = place;
    await _reload();
  }

  Future<void> _reload() async {
    // Al deslizar se vuelve a preguntar la ubicacion: el cliente pudo haberse
    // movido, y para eso esta el gesto.
    final Future<HomeData> next = _start();
    _refreshOrders();
    ref.invalidate(deliveredOrdersProvider);

    setState(() {
      _future = next;
    });

    try {
      // Se espera el resultado para que el indicador de "desliza para
      // actualizar" desaparezca cuando la peticion realmente termino.
      await next;
    } catch (_) {
      // El error ya lo muestra el FutureBuilder. Aqui solo evitamos que
      // la excepcion quede sin manejar.
    }
  }

  void _refreshOrders() => ref.invalidate(activeOrdersProvider);

  Future<void> _openActive(List<Order> orders) async {
    if (orders.length > 1) return _openTab(1);
    await Navigator.of(
      context,
    ).push(OrderTrackingScreen.route(orders.first.id));
    if (mounted) _refreshOrders();
  }

  Future<void> _openCategories(HomeData data) async {
    final id = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => CategoriesScreen(
          categories: data.categories,
          restaurants: data.restaurants,
        ),
      ),
    );
    if (id != null && mounted) setState(() => _categoryId = id);
  }

  /// Abre la carta del restaurante.
  ///
  /// Se le pasa la MISMA ubicacion con la que se cargo el Home: con eso el
  /// backend resuelve la distancia y la tarifa de envio del detalle, y los
  /// numeros que se ven en la carta coinciden con los de la tarjeta.
  ///
  /// La carta devuelve true si, sin cuenta, tocaron «Entrar para pedir».
  Future<void> _openRestaurant(Restaurant restaurant) async {
    final login = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => RestaurantDetailScreen(
          restaurant: restaurant,
          latitude: _place.latitude,
          longitude: _place.longitude,
        ),
      ),
    );
    if (login == true) widget.onLogin?.call();
  }

  /// Pide confirmacion antes de cerrar sesion.
  ///
  /// Cerrar sesion es una accion que se toca sin querer, y deshacerla
  /// significa volver a escribir la contrasena. Un dialogo de por medio
  /// evita ese enojo.
  Future<void> _confirmLogout() async {
    final confirmed =
        await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.white,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          builder: (_) => const ClientLogoutSheet(),
        ) ??
        false;
    if (confirmed && mounted) await widget.onLogout?.call();
  }

  Widget _profile() {
    if (widget.onLogout != null) {
      return AccountProfile(
        onLogout: _confirmLogout,
        onDeleted: widget.onLogout,
        onOrders: () => setState(() => _tab = 1),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'Entrá para hacer tu pedido',
          style: TextStyle(
            color: AppTheme.ink,
            fontSize: 26,
            height: 1.15,
            letterSpacing: -.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Con tu cuenta pedís, seguís tu comida en el mapa y guardás tus direcciones.',
          style: TextStyle(color: AppTheme.inkMuted, fontSize: 15, height: 1.4),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: widget.onLogin,
          child: const Text('Entrar o crear cuenta'),
        ),
      ],
    );
  }

  /// Sin cuenta no hay pedidos: Perfil explica como entrar.
  void _openTab(int index) {
    if (index == 0) _refreshOrders();
    setState(() => _tab = index == 1 && widget.onLogout == null ? 2 : index);
  }

  PreferredSizeWidget _webBar() => WebBar(
    onHome: () => _openTab(0),
    middle: _tab == 0
        ? _SearchField(controller: _search, onChanged: () => setState(() {}))
        : null,
    actions: [
      TextButton(
        onPressed: () => _openTab(1),
        child: const Text('Mis pedidos'),
      ),
      _CartButton(onLogin: widget.onLogin),
      if (widget.onLogout == null)
        FilledButton(onPressed: widget.onLogin, child: const Text('Entrar'))
      else
        IconButton.filledTonal(
          tooltip: 'Perfil',
          onPressed: () => _openTab(2),
          icon: const Icon(Icons.person_outline_rounded),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    if (widget.onLogout != null) {
      // Si un pedido terminó, ya se puede pedir de nuevo.
      ref.listen(activeOrdersProvider, (before, now) {
        if ((before?.value?.length ?? 0) > (now.value?.length ?? 0)) {
          ref.invalidate(deliveredOrdersProvider);
        }
      });
    }
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _openTab(0);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: wide
            ? _webBar()
            : (_tab == 1 || _tab == 2) && widget.onLogout != null
            ? null
            : AppBar(
                elevation: 0,
                scrolledUnderElevation: 0,
                backgroundColor: Colors.white,
                foregroundColor: AppTheme.ink,
                systemOverlayStyle: SystemUiOverlayStyle.dark,
                title: _tab == 0
                    ? const ToroGoWordmark()
                    : const Text('Perfil'),
                actions: _tab == 0
                    ? <Widget>[
                        IconButton(
                          onPressed: _reload,
                          tooltip: 'Actualizar',
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                      ]
                    : null,
              ),
        bottomNavigationBar: wide
            ? null
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_tab == 0) CartBar(onLogin: widget.onLogin),
                  NavigationBarTheme(
                    data: NavigationBarThemeData(
                      iconTheme: WidgetStateProperty.resolveWith(
                        (states) => IconThemeData(
                          color: states.contains(WidgetState.selected)
                              ? AppTheme.ink
                              : AppTheme.inkMuted,
                        ),
                      ),
                      labelTextStyle: const WidgetStatePropertyAll(
                        TextStyle(color: AppTheme.ink, fontSize: 12),
                      ),
                    ),
                    child: NavigationBar(
                      backgroundColor: Colors.white,
                      indicatorColor: AppTheme.fill,
                      selectedIndex: _tab,
                      onDestinationSelected: (index) {
                        _openTab(index);
                      },
                      destinations: const <NavigationDestination>[
                        NavigationDestination(
                          icon: Icon(Icons.home_outlined),
                          selectedIcon: Icon(Icons.home_rounded),
                          label: 'Inicio',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.receipt_long_outlined),
                          selectedIcon: Icon(Icons.receipt_long_rounded),
                          label: 'Pedidos',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.person_outline_rounded),
                          selectedIcon: Icon(Icons.person_rounded),
                          label: 'Perfil',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
        body: _tab == 0
            ? _home()
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: _tab == 1 ? const MyOrdersScreen() : _profile(),
                ),
              ),
      ),
    );
  }

  Widget _home() {
    // Si fallan, el Inicio sigue igual, solo que sin la tira o sin «Pedir de
    // nuevo».
    final signedIn = widget.onLogout != null;
    final active = signedIn
        ? ref.watch(activeOrdersProvider).value ?? const <Order>[]
        : const <Order>[];
    final delivered = signedIn
        ? ref.watch(deliveredOrdersProvider).value ?? const <Order>[]
        : const <Order>[];
    return FutureBuilder<HomeData>(
      future: _future,
      builder: (BuildContext context, AsyncSnapshot<HomeData> snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _LoadingList();
        }

        if (snapshot.hasError) {
          return _MessageState(
            icon: Icons.wifi_off_rounded,
            title: 'No pudimos cargar los restaurantes',
            message: '${snapshot.error}',
            onRetry: _reload,
          );
        }

        final HomeData data = snapshot.data!;

        if (data.isOutsideCoverage) {
          if (isWide(context)) {
            return _OutsideZone(
              place: _place,
              picked: _visit.picked != null,
              onPick: () => _pickPlace(outside: true),
            );
          }
          return _MessageState(
            icon: Icons.location_off_rounded,
            title: 'Todavía no llegamos ahí',
            message:
                'Estamos empezando en esta zona. '
                'Pronto vamos a cubrir más lugares.',
            action: 'Marcar en el mapa',
            onRetry: () => _pickPlace(outside: true),
          );
        }

        final selectedCategory = data.categories.any((c) => c.id == _categoryId)
            ? _categoryId
            : null;
        final String query = _search.text.trim().toLowerCase();
        final List<Restaurant> restaurants = data.restaurants
            .where(
              (restaurant) =>
                  restaurant.name.toLowerCase().contains(query) &&
                  (!_onlyOpen || restaurant.isOpen) &&
                  (selectedCategory == null ||
                      restaurant.foodCategories.any(
                        (c) => c.id == selectedCategory,
                      )),
            )
            .toList();
        final int total = restaurants.length;
        final browsing =
            query.isEmpty && selectedCategory == null && !_onlyOpen;
        final open = restaurants.where((r) => r.isOpen).toList();
        final closed = restaurants.where((r) => !r.isOpen).toList();
        final fastest = browsing
            ? ([...open]..sort(
                    (a, b) => a.estimatedDeliveryMinutes.compareTo(
                      b.estimatedDeliveryMinutes,
                    ),
                  ))
                  .take(5)
                  .toList()
            : const <Restaurant>[];
        final again = browsing
            ? ordersToRepeat(delivered, open)
            : const <(Order, Restaurant)>[];
        final wide = isWide(context);
        final side = wide
            ? pageSides(context)
            : const EdgeInsets.symmetric(horizontal: 20);

        return RefreshIndicator(
          onRefresh: _reload,
          child: ListView(
            key: const PageStorageKey<String>('client-home'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.only(
              top: wide ? 28 : AppSpacing.sm,
              bottom: AppSpacing.xl,
            ),
            children: [
              Padding(
                padding: side,
                child: _Header(
                  zone: data.zone!,
                  categories: data.categories,
                  selectedCategory: selectedCategory,
                  onCategory: (id) => setState(() => _categoryId = id),
                  search: _search,
                  onSearch: () => setState(() {}),
                  onPlace: _pickPlace,
                  showSearch: !wide,
                  onAllCategories: () => _openCategories(data),
                  strip: active.isEmpty
                      ? null
                      : ActiveOrderStrip(
                          orders: active,
                          onTap: () => _openActive(active),
                        ),
                ),
              ),
              if (!wide) Padding(padding: side, child: const IphoneHint()),
              // Si el GPS no dio una ubicacion de verdad (o la dio con error
              // de cuadras), se dice: explica por que la lista puede no ser
              // la que el cliente esperaba.
              if (!_place.isReal || _place.isApproximate)
                Padding(
                  padding: side.copyWith(top: AppSpacing.md),
                  child: _LocationNotice(place: _place, onPick: _pickPlace),
                ),
              if (again.isNotEmpty) ...[
                const SizedBox(height: 28),
                Padding(padding: side, child: const _Heading('Pedir de nuevo')),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: side,
                  child: Row(
                    spacing: 12,
                    children: [
                      for (final (order, restaurant) in again)
                        ReorderCard(
                          key: ValueKey('again-${order.id}'),
                          order: order,
                          restaurant: restaurant,
                          latitude: _place.latitude,
                          longitude: _place.longitude,
                          onLogin: widget.onLogin,
                        ),
                    ],
                  ),
                ),
              ],
              if (fastest.length >= 2) ...[
                const SizedBox(height: 28),
                Padding(
                  padding: side,
                  child: const _Heading('Listos más rápido'),
                ),
                const SizedBox(height: 12),
                // Fila sin altura fija: crece con el texto grande de
                // accesibilidad. Son 5 tarjetas como mucho.
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: side,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      for (final restaurant in fastest)
                        RestaurantFeatureCard(
                          restaurant: restaurant,
                          onTap: () => _openRestaurant(restaurant),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 28),
              Padding(
                padding: side,
                child: _SectionTitle(
                  count: total,
                  onlyOpen: _onlyOpen,
                  onToggle: () => setState(() => _onlyOpen = !_onlyOpen),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (total == 0)
                _MessageState(
                  icon: query.isEmpty
                      ? Icons.storefront_outlined
                      : Icons.search_off_rounded,
                  title: query.isEmpty
                      ? selectedCategory == null
                            ? 'No hay restaurantes disponibles'
                            : 'No hay restaurantes en esta categoría'
                      : 'No encontramos ese restaurante',
                  message: query.isEmpty
                      ? selectedCategory == null
                            ? 'Probá actualizar en unos minutos.'
                            : 'Probá otra categoría o elegí Todas.'
                      : 'Probá otro nombre o borrá la búsqueda.',
                  onRetry: browsing
                      ? _reload
                      : () async {
                          _search.clear();
                          setState(() {
                            _categoryId = null;
                            _onlyOpen = false;
                          });
                        },
                )
              else ...[
                if (wide)
                  Padding(
                    padding: side,
                    child: _RestaurantGrid(
                      restaurants: open,
                      onOpen: _openRestaurant,
                    ),
                  )
                else
                  for (final restaurant in open)
                    Padding(
                      padding: side,
                      child: RestaurantCard(
                        restaurant: restaurant,
                        onTap: () => _openRestaurant(restaurant),
                      ),
                    ),
                if (closed.isNotEmpty)
                  Container(
                    margin: side.copyWith(top: AppSpacing.md),
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF7F7F8),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Cerrados ahora',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              closed.length == 1
                                  ? '1 local'
                                  : '${closed.length} locales',
                              style: const TextStyle(
                                color: AppTheme.inkMuted,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                        for (final restaurant in closed)
                          RestaurantCard(
                            restaurant: restaurant,
                            onTap: () => _openRestaurant(restaurant),
                          ),
                      ],
                    ),
                  ),
              ],
              if (browsing)
                Padding(
                  padding: side.copyWith(top: 32),
                  child: const HomeFooter(),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// El aviso de que la ubicacion NO es la del telefono.
///
/// Es una franja chiquita y no un cartel rojo: la app funciona igual, solo que
/// con el punto del Mall del Sol. Asustar al cliente por eso seria peor que el
/// problema que avisa.
///
/// Son DOS avisos distintos, y la diferencia importa:
///
///   - no hay ubicacion: la lista es la de la zona, no la de cerca tuyo.
///   - ubicacion aproximada: la lista si es la de cerca tuyo, solo que el punto
///     puede estar corrido unas cuadras.
///
/// El segundo es mucho mejor que el primero, asi que no se dice igual.
class _LocationNotice extends StatelessWidget {
  const _LocationNotice({required this.place, required this.onPick});

  final Place place;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;

    final String message = place.isApproximate
        ? 'Tu ubicación es aproximada (${place.accuracyText} de error).'
        : 'No sabemos dónde estás. Marcá el lugar para pedir.';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4D6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            place.isApproximate
                ? Icons.gps_not_fixed_rounded
                : Icons.location_searching_rounded,
            size: 16,
            color: AppTheme.ink,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              message,
              style: text.bodySmall?.copyWith(
                color: const Color(0xFF5A3E00),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(onPressed: onPick, child: const Text('Marcar en el mapa')),
        ],
      ),
    );
  }
}

/// Zona de entrega, búsqueda y categorías en cuadros.
class _Header extends StatelessWidget {
  const _Header({
    required this.zone,
    required this.search,
    required this.onSearch,
    required this.categories,
    required this.selectedCategory,
    required this.onCategory,
    required this.onPlace,
    required this.showSearch,
    required this.onAllCategories,
    this.strip,
  });
  final VoidCallback onAllCategories;

  /// El pedido en curso, si hay.
  final Widget? strip;
  final VoidCallback onPlace;
  final bool showSearch;
  final DeliveryZone zone;
  final List<FoodCategory> categories;
  final int? selectedCategory;
  final ValueChanged<int?> onCategory;
  final TextEditingController search;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'Entregamos en',
                    style: TextStyle(
                      color: AppTheme.inkMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    zone.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(onPressed: onPlace, child: const Text('Cambiar lugar')),
            IconButton(
              tooltip: 'Tarifas de entrega',
              icon: const Icon(
                Icons.info_outline_rounded,
                color: AppTheme.inkMuted,
              ),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Tarifas de entrega'),
                  content: Text(
                    'Envío en la zona: \$${zone.deliveryFee}.\nMotorista: \$${zone.courierFee} + servicio de Toro Go: \$${zone.platformFee}.\nLa tarifa de cada restaurante puede variar; revisá su tarjeta y el total antes de confirmar.',
                  ),
                  actions: <Widget>[
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Entendido'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (showSearch) ...[
          const SizedBox(height: 14),
          _SearchField(controller: search, onChanged: onSearch),
        ],
        if (strip != null) ...[const SizedBox(height: 16), strip!],
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              const Expanded(child: _Heading('Categorías')),
              TextButton(
                onPressed: onAllCategories,
                child: const Text('Ver todas'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CategoryTile(
                  key: const ValueKey('home-category-all'),
                  category: const FoodCategory(
                    id: 0,
                    name: 'Todas',
                    iconKey: 'all',
                  ),
                  tint: AppTheme.fill,
                  selected: selectedCategory == null,
                  onTap: () => onCategory(null),
                ),
                for (final (index, category) in categories.indexed)
                  _CategoryTile(
                    key: ValueKey('home-category-${category.id}'),
                    category: category,
                    tint: AppTheme
                        .categoryTints[index % AppTheme.categoryTints.length],
                    selected: selectedCategory == category.id,
                    onTap: () => onCategory(category.id),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: (_) => onChanged(),
    textInputAction: TextInputAction.search,
    onSubmitted: (_) => FocusScope.of(context).unfocus(),
    decoration: InputDecoration(
      hintText: 'Buscar restaurantes',
      prefixIcon: const Icon(Icons.search_rounded),
      suffixIcon: controller.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Borrar búsqueda',
              icon: const Icon(Icons.close_rounded),
              onPressed: () {
                controller.clear();
                onChanged();
              },
            ),
    ),
  );
}

/// El carrito en la barra de la computadora.
class _CartButton extends ConsumerWidget {
  const _CartButton({required this.onLogin});

  final VoidCallback? onLogin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    if (cart.isEmpty) return const SizedBox.shrink();
    return FilledButton.icon(
      style: FilledButton.styleFrom(backgroundColor: AppTheme.ink),
      onPressed: () =>
          openCheckout(context, canAddMore: false, onLogin: onLogin),
      icon: const Icon(Icons.shopping_cart_outlined, size: 20),
      label: Text('${cart.totalUnits} · \$${cart.subtotal}'),
    );
  }
}

/// Los restaurantes en tarjetas, tres por fila (computadora).
class _RestaurantGrid extends StatelessWidget {
  const _RestaurantGrid({required this.restaurants, required this.onOpen});

  final List<Restaurant> restaurants;
  final ValueChanged<Restaurant> onOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Wrap(
      spacing: 24,
      runSpacing: 28,
      children: [
        for (final restaurant in restaurants)
          RestaurantFeatureCard(
            restaurant: restaurant,
            width: (box.maxWidth - 48) / 3,
            onTap: () => onOpen(restaurant),
          ),
      ],
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 19,
      fontWeight: FontWeight.w800,
      letterSpacing: -.3,
    ),
  );
}

/// Cuadro de categoria: icono sobre un tono suave y el nombre debajo. La
/// elegida se pinta en negro para que se note el filtro activo.
class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.tint,
    required this.selected,
    required this.onTap,
    super.key,
  });
  final FoodCategory category;
  final Color tint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: category.name,
    excludeSemantics: true,
    child: Tooltip(
      message: category.name,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          width: 80,
          child: Column(
            children: [
              Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? AppTheme.ink : tint,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: FoodCategoryIcon(
                  category: category,
                  size: category.iconUrl == null ? 28 : 40,
                  color: selected ? Colors.white : AppTheme.ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                category.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppTheme.ink,
                  fontSize: 11,
                  letterSpacing: 0,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// "Todos los restaurantes" con el conteo y el filtro de abiertos.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.count,
    required this.onlyOpen,
    required this.onToggle,
  });

  final int count;
  final bool onlyOpen;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Heading('Todos los restaurantes'),
              const SizedBox(height: 2),
              Text(
                count == 1 ? '1 restaurante' : '$count restaurantes',
                style: const TextStyle(color: AppTheme.inkMuted, fontSize: 13),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        FilterChip(
          label: const Text('Abiertos'),
          selected: onlyOpen,
          onSelected: (_) => onToggle(),
          showCheckmark: false,
          selectedColor: AppTheme.ink,
          backgroundColor: Colors.white,
          side: BorderSide(
            color: onlyOpen ? AppTheme.ink : const Color(0xFFDADDE1),
          ),
          shape: const StadiumBorder(),
          labelStyle: TextStyle(
            color: onlyOpen ? Colors.white : AppTheme.ink,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// Mientras carga: bloques grises con la FORMA del contenido que va a venir.
///
/// Es mejor que un circulo girando: la pantalla no "salta" cuando llegan
/// los datos, porque el esqueleto ya ocupaba el mismo lugar.
class _LoadingList extends StatelessWidget {
  const _LoadingList();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.xl,
      ),
      children: const <Widget>[
        _SkeletonBlock(width: 250, height: 30),
        SizedBox(height: AppSpacing.md),
        _SkeletonBlock(width: double.infinity, height: 120),
        SizedBox(height: AppSpacing.md),
        _SkeletonCard(),
        SizedBox(height: AppSpacing.md),
        _SkeletonCard(),
      ],
    );
  }
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.image),
      ),
      child: const Row(
        children: <Widget>[
          _SkeletonBlock(width: 88, height: 104),
          SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _SkeletonBlock(width: 140, height: 18),
                SizedBox(height: AppSpacing.sm),
                _SkeletonBlock(width: double.infinity, height: 12),
                SizedBox(height: AppSpacing.md),
                _SkeletonBlock(width: 110, height: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
    );
  }
}

/// En computadora, fuera de la zona: el mapa muestra por dónde se entrega.
///
/// Sin el contorno: hasta dónde llega la zona es privado.
class _OutsideZone extends StatelessWidget {
  const _OutsideZone({
    required this.place,
    required this.picked,
    required this.onPick,
  });

  final Place place;
  final bool picked;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final here = LatLng(place.latitude, place.longitude);
    // shortcut: una sola zona, la del Mall del Sol; con otra, que el servidor
    // mande un punto de cada una.
    final zone = MapPoint(
      latitude: LocationService.fallback.latitude,
      longitude: LocationService.fallback.longitude,
      icon: Icons.two_wheeler_rounded,
      color: AppTheme.coralDeep,
      label: 'Aquí sí entregamos',
    );
    // Desde muy lejos, juntar los dos en el mapa no le dice nada a nadie.
    final near =
        const Distance().as(LengthUnit.Kilometer, here, zone.latLng) < 250;
    return Padding(
      padding: pageSides(context) + const EdgeInsets.symmetric(vertical: 24),
      child: Row(
        children: [
          SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Todavía no llegamos ahí',
                    style: TextStyle(
                      color: AppTheme.ink,
                      fontSize: 36,
                      height: 1.15,
                      letterSpacing: -.9,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Por ahora entregamos cerca de donde dice «Aquí sí entregamos». '
                    'Si tu pedido va para allá, marcá el lugar.',
                    style: TextStyle(
                      color: AppTheme.inkMuted,
                      fontSize: 16,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: onPick,
                      icon: const Icon(Icons.map_outlined),
                      label: const Text('Marcar en el mapa'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 48),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => TorogoMap(
                height: box.maxHeight,
                radius: 26,
                fitPoints: near,
                center: zone,
                zoom: 12,
                points: [
                  if (near)
                    MapPoint(
                      latitude: here.latitude,
                      longitude: here.longitude,
                      icon: Icons.person_rounded,
                      color: AppTheme.navy,
                      label: picked ? 'Tu punto' : 'Estás aquí',
                    ),
                  zone,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pantalla completa de error o de aviso, con boton para reintentar.
class _MessageState extends StatelessWidget {
  const _MessageState({
    required this.icon,
    required this.title,
    required this.message,
    this.onRetry,
    this.action = 'Reintentar',
  });

  final String action;
  final IconData icon;
  final String title;
  final String message;
  final Future<void> Function()? onRetry;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextTheme text = Theme.of(context).textTheme;

    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: const BoxDecoration(
                  color: AppTheme.fill,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 32, color: AppTheme.ink),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                title,
                textAlign: TextAlign.center,
                style: text.titleMedium?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                message,
                textAlign: TextAlign.center,
                style: text.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (onRetry != null) ...<Widget>[
                const SizedBox(height: AppSpacing.lg),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: Icon(
                    action == 'Reintentar'
                        ? Icons.refresh_rounded
                        : Icons.map_outlined,
                  ),
                  label: Text(action),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
