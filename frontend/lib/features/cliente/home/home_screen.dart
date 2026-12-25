import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/api_client.dart';
import '../../../core/location.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/torogo_wordmark.dart';
import '../../../core/widgets/food_category_icon.dart';
import '../../../models/delivery_zone.dart';
import '../../../models/restaurant.dart';
import '../../../models/food_category.dart';
import '../pedido/my_orders_screen.dart';
import '../../shared/account_profile.dart';
import '../../shared/client_profile_widgets.dart';
import '../restaurante/restaurant_detail_screen.dart';
import 'home_repository.dart';
import 'widgets/restaurant_card.dart';

/// El Home del cliente: los restaurantes que SI entregan donde esta.
///
/// No es "los mas cercanos": es la interseccion entre su ubicacion y las
/// zonas de reparto que dibujamos en Google My Maps.
class HomeScreen extends StatefulWidget {
  const HomeScreen({this.onLogout, super.key});

  /// Cerrar sesion. Si viene null, NO se muestra el boton: pasa cuando el
  /// usuario entro con "Explorar sin cuenta" y no tiene sesion que cerrar.
  final Future<void> Function()? onLogout;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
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
  }

  /// Pide la ubicacion y DESPUES carga los restaurantes.
  ///
  /// El orden importa: el Home no pregunta "que restaurantes hay", pregunta
  /// "que puedo entregar DONDE ESTAS". Sin la ubicacion no hay que preguntar.
  Future<HomeData> _start() async {
    final Place place = await LocationService().current();

    if (mounted) {
      setState(() => _place = place);
    }

    return _load();
  }

  Future<HomeData> _load() {
    return _repository.load(
      latitude: _place.latitude,
      longitude: _place.longitude,
    );
  }

  Future<void> _reload() async {
    // Al deslizar se vuelve a preguntar la ubicacion: el cliente pudo haberse
    // movido, y para eso esta el gesto.
    final Future<HomeData> next = _start();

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

  /// Abre la carta del restaurante.
  ///
  /// Se le pasa la MISMA ubicacion con la que se cargo el Home: con eso el
  /// backend resuelve la distancia y la tarifa de envio del detalle, y los
  /// numeros que se ven en la carta coinciden con los de la tarjeta.
  void _openRestaurant(Restaurant restaurant) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => RestaurantDetailScreen(
          restaurant: restaurant,
          latitude: _place.latitude,
          longitude: _place.longitude,
        ),
      ),
    );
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
          builder: (_) => Theme(
            data: AppTheme.client(Theme.of(context)),
            child: const ClientLogoutSheet(),
          ),
        ) ??
        false;
    if (confirmed && mounted) await widget.onLogout?.call();
  }

  void _comingSoon(String feature) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => Theme(
        data: AppTheme.client(Theme.of(context)),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(feature, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: AppSpacing.sm),
                const Text(
                  'Próximamente. Esta función todavía no está disponible.',
                ),
                const SizedBox(height: AppSpacing.md),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Entendido'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _profile() {
    if (widget.onLogout != null) {
      return AccountProfile(
        onLogout: _confirmLogout,
        onOrders: () => setState(() => _tab = 1),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: <Widget>[
        Text(
          widget.onLogout == null
              ? 'Explorando sin cuenta'
              : 'Tu cuenta en Toro Go',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        const Text('Perfil del cliente · Próximamente'),
        const SizedBox(height: AppSpacing.lg),
        Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          child: Column(
            children: const <Widget>[
              ListTile(
                leading: Icon(Icons.person_outline_rounded),
                title: Text('Información personal'),
                subtitle: Text('Próximamente'),
              ),
              ListTile(
                leading: Icon(Icons.favorite_border_rounded),
                title: Text('Favoritos'),
                subtitle: Text('Próximamente'),
              ),
              ListTile(
                leading: Icon(Icons.notifications_none_rounded),
                title: Text('Notificaciones'),
                subtitle: Text('Próximamente'),
              ),
            ],
          ),
        ),
        if (widget.onLogout != null) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          OutlinedButton.icon(
            onPressed: _confirmLogout,
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Cerrar sesión'),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          setState(() => _tab = 0);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: (_tab == 1 || _tab == 2) && widget.onLogout != null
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
                          onPressed: () => _comingSoon('Notificaciones'),
                          tooltip: 'Notificaciones · Próximamente',
                          icon: const Icon(Icons.notifications_none_rounded),
                        ),
                        IconButton(
                          onPressed: _reload,
                          tooltip: 'Actualizar',
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                      ]
                    : null,
              ),
        bottomNavigationBar: NavigationBarTheme(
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
              if (index == 1 && widget.onLogout == null) {
                showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Tus pedidos'),
                    content: const Text(
                      'Iniciá sesión para consultar tus pedidos.',
                    ),
                    actions: <Widget>[
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Entendido'),
                      ),
                    ],
                  ),
                );
                return;
              }
              setState(() => _tab = index);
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
        body: _tab == 1
            ? const MyOrdersScreen()
            : _tab == 2
            ? _profile()
            : _home(),
      ),
    );
  }

  Widget _home() {
    return Theme(
      data: AppTheme.client(Theme.of(context)),
      // El Scaffold queda fuera de este tema: sin esto los titulos heredan
      // el azul del tema anterior.
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: AppTheme.ink),
        child: FutureBuilder<HomeData>(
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
              return const _MessageState(
                icon: Icons.location_off_rounded,
                title: 'Todavia no llegamos ahi',
                message:
                    'Estamos empezando en esta zona. '
                    'Pronto vamos a cubrir mas lugares.',
              );
            }

            final selectedCategory =
                data.categories.any((c) => c.id == _categoryId)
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
            const side = EdgeInsets.symmetric(horizontal: 20);

            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                key: const PageStorageKey<String>('client-home'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(
                  top: AppSpacing.sm,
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
                    ),
                  ),
                  // Si el GPS no dio una ubicacion de verdad (o la dio con error
                  // de cuadras), se dice: explica por que la lista puede no ser
                  // la que el cliente esperaba.
                  if (!_place.isReal || _place.isApproximate)
                    Padding(
                      padding: side.copyWith(top: AppSpacing.md),
                      child: _LocationNotice(place: _place),
                    ),
                  if (fastest.length >= 2) ...[
                    const SizedBox(height: 28),
                    const Padding(
                      padding: side,
                      child: _Heading('Listos más rápido'),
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
                    const SizedBox(height: 32),
                    const _EndOfList(),
                  ],
                ],
              ),
            );
          },
        ),
      ),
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
  const _LocationNotice({required this.place});

  final Place place;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;

    final String message = place.isApproximate
        ? 'Tu ubicación es aproximada (${place.accuracyText} de error). Si no '
              'ves tu restaurante, salí a un lugar abierto y deslizá para '
              'actualizar.'
        : 'Estamos usando el Mall del Sol como referencia. Activá el GPS '
              'para ver lo que hay cerca tuyo.';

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
  });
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
            IconButton(
              tooltip: 'Tarifas de entrega',
              icon: const Icon(
                Icons.info_outline_rounded,
                color: AppTheme.inkMuted,
              ),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => Theme(
                  data: AppTheme.client(Theme.of(context)),
                  child: AlertDialog(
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
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: search,
          onChanged: (_) => onSearch(),
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => FocusScope.of(context).unfocus(),
          decoration: InputDecoration(
            hintText: 'Buscar restaurantes',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Borrar búsqueda',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      search.clear();
                      onSearch();
                    },
                  ),
          ),
        ),
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 24),
          const _Heading('Categorías'),
          const SizedBox(height: 12),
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

/// Cierre de la lista: el cliente sabe que ya vio todo.
class _EndOfList extends StatelessWidget {
  const _EndOfList();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      Icon(Icons.storefront_outlined, color: Color(0xFFC9CDD2), size: 26),
      SizedBox(height: 6),
      Text(
        'Viste todos los restaurantes de tu zona',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppTheme.inkMuted, fontSize: 13),
      ),
    ],
  );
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

/// Pantalla completa de error o de aviso, con boton para reintentar.
class _MessageState extends StatelessWidget {
  const _MessageState({
    required this.icon,
    required this.title,
    required this.message,
    this.onRetry,
  });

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
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Reintentar'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
