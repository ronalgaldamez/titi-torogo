import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api_client.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/web_layout.dart';
import '../../../core/money.dart';
import '../../../models/menu_category.dart';
import '../../../models/product.dart';
import '../../../models/restaurant.dart';
import '../carrito/cart.dart';
import '../carrito/cart_provider.dart';
import '../carrito/cart_bar.dart';
import '../carrito/cart_panel.dart';
import 'restaurant_detail_repository.dart';
import 'restaurant_profile_widgets.dart';

/// La carta de un restaurante.
///
/// Es la pantalla a la que se llega desde el Home. Hasta ahora ese toque no
/// llevaba a ningun lado: la tarjeta aceptaba 'onTap' y nadie se lo pasaba.
///
/// El menu que se ve es el del CLIENTE: sin platos agotados y sin categorias
/// vacias. El filtro lo hace el backend.
///
/// Tocar un plato abre su detalle, con el boton de agregar al carrito. Y abajo
/// aparece la barrita con lo que ya llevas.
class RestaurantDetailScreen extends ConsumerStatefulWidget {
  const RestaurantDetailScreen({
    required this.restaurant,
    this.latitude,
    this.longitude,
    super.key,
  });

  /// El restaurante que se toco. Se usa para pintar el encabezado MIENTRAS
  /// carga: asi la pantalla no abre en blanco.
  final Restaurant restaurant;

  /// La ubicacion del cliente, para que el backend resuelva la distancia y la
  /// tarifa de envio.
  final double? latitude;
  final double? longitude;

  @override
  ConsumerState<RestaurantDetailScreen> createState() =>
      _RestaurantDetailScreenState();
}

class _RestaurantDetailScreenState
    extends ConsumerState<RestaurantDetailScreen> {
  late Future<RestaurantDetail> _future;
  int? _categoryId;
  bool _searching = false;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<RestaurantDetail> _load() {
    return RestaurantDetailRepository(ApiClient()).load(
      widget.restaurant.id,
      latitude: widget.latitude,
      longitude: widget.longitude,
    );
  }

  void _reload() {
    setState(() => _future = _load());
  }

  /// El mensaje a mostrar cuando falla la carga.
  ///
  /// Si el error vino de la API, ya trae el texto en espanol listo para
  /// mostrar (ApiException lo arma). Si fue otra cosa, se usa uno generico en
  /// vez del 'toString()' de Dart, que no le dice nada a nadie.
  String _errorMessage(Object? error) {
    return error is ApiException
        ? error.message
        : 'No pudimos cargar la carta.';
  }

  /// Abre el detalle del plato.
  ///
  /// La biblia lo pide como modal o bottom sheet: el cliente mira el plato sin
  /// perder de vista la carta que tenia atras.
  void _openProduct(Product product) {
    final Cart cart = ref.read(cartProvider);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.card),
        ),
      ),
      builder: (BuildContext sheetContext) => _ProductSheet(
        product: product,
        quantityInCart: cart.quantityOf(product.id),
        onAdd: (quantity) {
          Navigator.of(sheetContext).pop();
          _add(product, quantity);
        },
      ),
    );
  }

  /// Agrega la cantidad elegida del plato al carrito.
  Future<void> _add(Product product, int quantity) async {
    final CartNotifier cart = ref.read(cartProvider.notifier);
    final Restaurant restaurant = widget.restaurant;

    final bool added = await cart.add(
      product,
      restaurantId: restaurant.id,
      restaurantName: restaurant.name,
      quantity: quantity,
    );

    // Se agrego bien, o la pantalla ya no esta.
    if (added || !mounted) {
      return;
    }

    // El carrito es de OTRO restaurante. No se vacia solo: se pregunta.
    final bool confirmed = await _confirmReplace(restaurant.name) ?? false;

    if (!confirmed || !mounted) {
      return;
    }

    await cart.clear();
    await cart.add(
      product,
      restaurantId: restaurant.id,
      restaurantName: restaurant.name,
      quantity: quantity,
    );
  }

  /// Pregunta si se empieza de nuevo con el carrito del otro restaurante.
  ///
  /// Se pregunta en vez de vaciarlo sin avisar porque el cliente puede haber
  /// armado un pedido con calma en el otro local.
  Future<bool?> _confirmReplace(String restaurantName) {
    final String? current = ref.read(cartProvider).restaurantName;

    return showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('¿Empezar de nuevo?'),
        content: Text(
          'Tu pedido es de ${current ?? 'otro restaurante'}. Para pedir en '
          '$restaurantName hay que vaciarlo, porque un pedido va a un solo '
          'restaurante.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Vaciar y agregar'),
          ),
        ],
      ),
    );
  }

  void _showInfo(Restaurant restaurant) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(restaurant.name),
        content: SingleChildScrollView(
          child: Text(
            [restaurant.address, 'Pago: efectivo al recibir'].join('\n\n'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: isWide(context)
          ? WebBar(
              middle: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Buscar un plato',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
            )
          : null,
      bottomNavigationBar: isWide(context) || ref.watch(cartProvider).isEmpty
          ? null
          : CartBar(restaurantId: widget.restaurant.id),
      body: FutureBuilder<RestaurantDetail>(
        future: _future,
        builder: (context, snapshot) {
          final restaurant = snapshot.data?.restaurant ?? widget.restaurant;
          final categories = snapshot.data?.categories ?? <MenuCategory>[];
          final products = categories.expand((category) => category.products);
          // Sin portada propia se usa la foto de un plato del local.
          final coverUrl =
              restaurant.coverUrl ??
              products
                  .map((product) => product.imageUrl)
                  .where((url) => url?.isNotEmpty ?? false)
                  .firstOrNull;
          final selected =
              categories.any((category) => category.id == _categoryId)
              ? _categoryId
              : null;
          final query = _search.text.trim().toLowerCase();
          final visible = [
            for (final category in categories)
              if (selected == null || category.id == selected)
                category.copyWith(
                  products: category.products
                      .where((p) => p.name.toLowerCase().contains(query))
                      .toList(),
                ),
          ].where((category) => category.products.isNotEmpty).toList();
          final offers = selected == null && query.isEmpty
              ? products.where((product) => product.hasDiscount).toList()
              : const <Product>[];

          if (isWide(context)) {
            return _wide(
              snapshot,
              restaurant,
              coverUrl,
              categories,
              selected,
              offers,
              visible,
            );
          }

          return CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                expandedHeight: RestaurantProfileCover.height,
                automaticallyImplyLeading: false,
                leadingWidth: 64,
                leading: Navigator.canPop(context)
                    ? _CircleButton(
                        tooltip: 'Volver',
                        icon: Icons.arrow_back_rounded,
                        onPressed: () => Navigator.of(context).maybePop(),
                      )
                    : null,
                actions: [
                  if (categories.isNotEmpty)
                    _CircleButton(
                      tooltip: _searching
                          ? 'Cerrar búsqueda'
                          : 'Buscar en el menú',
                      icon: _searching
                          ? Icons.close_rounded
                          : Icons.search_rounded,
                      onPressed: () => setState(() {
                        _searching = !_searching;
                        _search.clear();
                      }),
                    ),
                  const SizedBox(width: 8),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: RestaurantProfileCover(
                    restaurant: restaurant,
                    imageUrl: coverUrl,
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    RestaurantProfileHeader(
                      restaurant: restaurant,
                      onInfo: () => _showInfo(restaurant),
                    ),
                    if (_searching)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                        child: TextField(
                          controller: _search,
                          autofocus: true,
                          onChanged: (_) => setState(() {}),
                          textInputAction: TextInputAction.search,
                          decoration: const InputDecoration(
                            hintText: 'Buscar un plato',
                            prefixIcon: Icon(Icons.search_rounded),
                          ),
                        ),
                      ),
                    if (categories.isNotEmpty)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        child: Row(
                          spacing: 8,
                          children: [
                            _categoryChip('Todo el menú', null, selected),
                            for (final category in categories)
                              _categoryChip(
                                category.name,
                                category.id,
                                selected,
                              ),
                          ],
                        ),
                      ),
                    const Divider(),
                    const SizedBox(height: 22),
                    if (offers.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 20),
                        child: _MenuHeading('En oferta'),
                      ),
                      const SizedBox(height: 12),
                      RestaurantOffers(products: offers, onOpen: _openProduct),
                      const SizedBox(height: 28),
                    ],
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      child: _menu(snapshot, visible),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Computadora: categorias a la izquierda, carta al centro y el pedido
  /// siempre a la vista a la derecha.
  Widget _wide(
    AsyncSnapshot<RestaurantDetail> snapshot,
    Restaurant restaurant,
    String? coverUrl,
    List<MenuCategory> categories,
    int? selected,
    List<Product> offers,
    List<MenuCategory> visible,
  ) {
    return Padding(
      padding: pageSides(context),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 32,
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 24),
              children: [
                RestaurantWideHeader(
                  restaurant: restaurant,
                  imageUrl: coverUrl,
                  onInfo: () => _showInfo(restaurant),
                ),
                const SizedBox(height: 28),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 28,
                  children: [
                    if (categories.isNotEmpty)
                      SizedBox(
                        width: 160,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 8,
                          children: [
                            _categoryChip('Todo el menú', null, selected),
                            for (final category in categories)
                              _categoryChip(
                                category.name,
                                category.id,
                                selected,
                              ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (offers.isNotEmpty) ...[
                            const _MenuHeading('En oferta'),
                            const SizedBox(height: 12),
                            RestaurantOffers(
                              products: offers,
                              onOpen: _openProduct,
                              padding: EdgeInsets.zero,
                            ),
                            const SizedBox(height: 28),
                          ],
                          _menu(snapshot, visible),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(
            width: 340,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: CartPanel(restaurant: restaurant),
            ),
          ),
        ],
      ),
    );
  }

  Widget _menu(
    AsyncSnapshot<RestaurantDetail> snapshot,
    List<MenuCategory> visible,
  ) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const Center(child: CircularProgressIndicator());
    }
    if (snapshot.hasError) {
      return _MenuMessage(
        icon: Icons.cloud_off_rounded,
        title: _errorMessage(snapshot.error),
        onRetry: _reload,
      );
    }
    if (!(snapshot.data?.hasMenu ?? false)) {
      return const _MenuMessage(
        icon: Icons.restaurant_menu_rounded,
        title: 'Por ahora no hay platos disponibles',
        message: 'El restaurante no tiene nada cargado o se le agotó todo.',
      );
    }
    if (visible.isEmpty) {
      return const _MenuMessage(
        icon: Icons.search_off_rounded,
        title: 'No encontramos ese plato',
        message: 'Probá con otro nombre.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final category in visible) ...[
          _MenuHeading(category.name),
          RestaurantProductList(
            products: category.products,
            onOpen: _openProduct,
          ),
          const SizedBox(height: 26),
        ],
      ],
    );
  }

  Widget _categoryChip(String label, int? id, int? selected) => ChoiceChip(
    label: Text(label),
    selected: id == selected,
    onSelected: (_) => setState(() => _categoryId = id),
    showCheckmark: false,
    selectedColor: AppTheme.ink,
    backgroundColor: AppTheme.fill,
    side: BorderSide.none,
    shape: const StadiumBorder(),
    labelStyle: TextStyle(
      color: id == selected ? Colors.white : AppTheme.ink,
      fontSize: 14,
      fontWeight: FontWeight.w600,
    ),
  );
}

class _MenuHeading extends StatelessWidget {
  const _MenuHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w800,
      letterSpacing: -.3,
    ),
  );
}

/// Botón redondo blanco: se lee igual sobre la portada que sobre la barra.
class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Center(
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 22),
      style: IconButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: AppTheme.ink,
      ),
    ),
  );
}

/// Carta vacía, búsqueda sin resultados o error de carga.
class _MenuMessage extends StatelessWidget {
  const _MenuMessage({
    required this.icon,
    required this.title,
    this.message,
    this.onRetry,
  });

  final IconData icon;
  final String title;
  final String? message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(AppSpacing.lg),
    decoration: BoxDecoration(
      color: AppTheme.fill,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      children: [
        Icon(icon, size: 36, color: AppTheme.inkMuted),
        const SizedBox(height: AppSpacing.sm),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        if (message != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            message!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.inkMuted, fontSize: 13),
          ),
        ],
        if (onRetry != null) ...[
          const SizedBox(height: AppSpacing.md),
          FilledButton(onPressed: onRetry, child: const Text('Reintentar')),
        ],
      ],
    ),
  );
}

/// La hoja con el detalle de un plato, y el boton de agregar.
///
/// La biblia la pide asi: *"Detalle de producto (modal/bottom sheet)"*.
class _ProductSheet extends StatefulWidget {
  const _ProductSheet({
    required this.product,
    required this.quantityInCart,
    required this.onAdd,
  });

  final Product product;

  /// Cuantas unidades hay ya en el carrito. Se avisa para que el cliente no
  /// agregue dos veces creyendo que la primera no entro.
  final int quantityInCart;

  final ValueChanged<int> onAdd;

  @override
  State<_ProductSheet> createState() => _ProductSheetState();
}

class _ProductSheetState extends State<_ProductSheet> {
  int _quantity = 1;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (widget.product.imageUrl?.isNotEmpty ?? false) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.network(
                    widget.product.imageUrl!,
                    webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                    height: 180,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      widget.product.name,
                      style: text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar detalle',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                    color: AppTheme.ink,
                  ),
                ],
              ),
              if (widget.product.description != null &&
                  widget.product.description!.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  widget.product.description!,
                  style: text.bodyMedium?.copyWith(
                    color: AppTheme.inkMuted,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              ProductPrice(product: widget.product, fontSize: 24),
              Text(
                'por unidad',
                style: text.bodySmall?.copyWith(color: AppTheme.inkMuted),
              ),
              if (widget.quantityInCart > 0) ...<Widget>[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  widget.quantityInCart == 1
                      ? 'Ya tenés 1 en el carrito.'
                      : 'Ya tenés ${widget.quantityInCart} en el carrito.',
                  style: text.bodySmall?.copyWith(
                    color: AppTheme.warning,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              const Divider(),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Cantidad',
                      style: text.titleSmall?.copyWith(
                        color: AppTheme.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Disminuir cantidad',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: _quantity > 1
                        ? () => setState(() => _quantity--)
                        : null,
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                    ),
                    child: Semantics(
                      liveRegion: true,
                      label: '$_quantity unidades',
                      child: Text('$_quantity', style: text.titleMedium),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Aumentar cantidad',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: () => setState(() => _quantity++),
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => widget.onAdd(_quantity),
                  icon: const Icon(Icons.add_shopping_cart_rounded, size: 20),
                  label: Text(
                    'Agregar al carrito · \$${Money.multiply(widget.product.price, _quantity)}',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
