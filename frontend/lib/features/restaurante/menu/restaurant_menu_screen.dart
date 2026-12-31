import 'package:flutter/material.dart';

import '../../../core/api_client.dart';
import '../../../core/app_icons.dart';
import '../../../core/auth_storage.dart';
import '../../../core/session.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/web_layout.dart';
import '../../../models/menu_category.dart';
import '../../../models/product.dart';
import '../../shared/brand_widgets.dart';
import '../local_web.dart';
import 'categories_screen.dart';
import 'menu_repository.dart';
import 'product_form_screen.dart';

/// El menu del restaurante: la pantalla de "Gestion de Menu" del AGENDS.
///
/// Muestra las categorias con sus platos, y cada plato trae un interruptor
/// para marcarlo agotado SIN borrarlo del menu.
///
/// "Se me acabo la sopa de pata" no es lo mismo que "ya no vendo sopa de
/// pata": lo primero se prende de nuevo manana, lo segundo se borra.
class RestaurantMenuScreen extends StatefulWidget {
  const RestaurantMenuScreen({super.key});

  @override
  State<RestaurantMenuScreen> createState() => _RestaurantMenuScreenState();
}

class _RestaurantMenuScreenState extends State<RestaurantMenuScreen> {
  final Session _session = Session(AuthStorage());

  List<MenuCategory> _categories = <MenuCategory>[];

  /// Platos que no estan en ninguna categoria.
  ///
  /// Existen de verdad: se pueden crear sin categoria, y al borrar una
  /// categoria sus platos quedan sueltos (no se borran). Se muestran igual,
  /// en su propia seccion, para que no desaparezcan de la vista.
  List<Product> _uncategorized = <Product>[];

  final TextEditingController _search = TextEditingController();
  int _category = -1;
  int _availability = -1;
  int _page = 0;

  /// En computadora, 12: llena las filas de 2, de 3 y de 4 tarjetas.
  int get _pageSize => isWide(context) ? 12 : 8;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _resetFilters() {
    _search.clear();
    setState(() {
      _category = -1;
      _availability = -1;
      _page = 0;
    });
  }

  static String _normalize(String value) {
    var result = value.toLowerCase().trim();
    const accents = {
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ü': 'u',
    };
    accents.forEach((accent, letter) {
      result = result.replaceAll(accent, letter);
    });
    return result;
  }

  String? _error;
  bool _loading = true;

  /// Ids de los platos con una peticion en vuelo.
  ///
  /// Mientras un plato esta aqui, su interruptor se reemplaza por un circulo
  /// de carga. Sin esto, tocar dos veces seguidas manda dos peticiones y la
  /// segunda puede llegar antes que la primera: el plato quedaria al reves
  /// de lo que el restaurante acaba de ver.
  final Set<int> _saving = <int>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final ApiClient api = await _session.client();
      final MenuData data = await MenuRepository(api).load();

      if (!mounted) {
        return;
      }

      setState(() {
        _categories = data.categories;
        _uncategorized = data.uncategorized;
        if (!_categories.any((category) => category.id == _category) &&
            _category > 0) {
          _category = -1;
        }
        _loading = false;
      });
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

  /// Prende o apaga un plato.
  ///
  /// El estado de la pantalla NO se toca antes de que conteste el backend.
  /// Si la peticion falla, el interruptor se queda solo donde estaba: no hay
  /// nada que deshacer, porque nunca se movio.
  Future<void> _toggle(Product product, bool isAvailable) async {
    setState(() => _saving.add(product.id));

    try {
      final ApiClient api = await _session.client();
      final Product updated = await MenuRepository(
        api,
      ).setAvailable(product.id, isAvailable: isAvailable);

      if (!mounted) {
        return;
      }

      // Se reemplaza SOLO ese plato, con lo que devolvio el backend. Asi lo
      // que se ve es exactamente lo que quedo guardado, y no lo que creiamos.
      setState(() {
        _categories = _categories
            .map(
              (MenuCategory category) => category.copyWith(
                products: category.products
                    .map(
                      (Product item) => item.id == updated.id ? updated : item,
                    )
                    .toList(),
              ),
            )
            .toList();

        _uncategorized = _uncategorized
            .map((Product item) => item.id == updated.id ? updated : item)
            .toList();
      });
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) {
        setState(() => _saving.remove(product.id));
      }
    }
  }

  /// Abre el formulario para agregar un plato o para editar uno existente.
  ///
  /// Al volver, si guardo algo, se recarga el menu ENTERO en vez de parchear
  /// la lista a mano. Crear, editar o borrar cambian los conteos, el orden y
  /// hasta la categoria en la que cae el plato: pedirlo de nuevo es mas
  /// simple y siempre queda bien.
  Future<void> _openForm({Product? product, int? categoryId}) async {
    final bool? saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => ProductFormScreen(
          categories: _categories,
          product: product,
          categoryId: categoryId,
        ),
      ),
    );

    if (!mounted || saved != true) {
      return;
    }

    await _load();
  }

  /// Abre la pantalla de categorias.
  ///
  /// Se recarga SIEMPRE al volver, aunque no se sepa si cambio algo: una
  /// peticion de mas es mas barata que una pantalla mostrando datos viejos.
  Future<void> _openCategories() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            CategoriesScreen(categories: _categories),
      ),
    );

    if (!mounted) {
      return;
    }

    await _load();
  }

  void _addDish() => _openForm(categoryId: _category > 0 ? _category : null);

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isWide(context))
            LocalHeader(
              title: 'Mi menú',
              actions: [
                LocalButton(
                  icon: AppIcons.grid,
                  label: 'Categorías',
                  onPressed: _loading || _error != null
                      ? null
                      : _openCategories,
                ),
                LocalButton(
                  icon: AppIcons.add,
                  label: 'Agregar plato',
                  main: true,
                  onPressed: _loading || _error != null ? null : _addDish,
                ),
              ],
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 4, 10),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Mi menú',
                      style: TextStyle(
                        fontSize: 28,
                        letterSpacing: -.7,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _loading || _error != null
                        ? null
                        : _openCategories,
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(AppIcons.chevronRight, size: 22),
                    label: const Text(
                      'Categorías',
                      style: TextStyle(fontSize: 15),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(child: _body()),
        ],
      ),
    ),
    floatingActionButton: isWide(context) || _loading || _error != null
        ? null
        : FloatingActionButton.extended(
            onPressed: _addDish,
            backgroundColor: AppTheme.coral,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
            icon: const Icon(AppIcons.add),
            label: const Text(
              'Agregar plato',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
  );

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return SingleChildScrollView(
        child: EmptyNotice(
          icon: AppIcons.cloudOff,
          title: 'No pudimos cargar tu menú',
          message: _error!,
          action: FilledButton(
            onPressed: _load,
            child: const Text('Reintentar'),
          ),
        ),
      );
    }

    if (_categories.isEmpty && _uncategorized.isEmpty) {
      return SingleChildScrollView(
        child: EmptyNotice(
          icon: AppIcons.food,
          title: 'Tu menú está vacío',
          message: 'Creá una categoría para empezar a cargar tus platos.',
          action: FilledButton(
            onPressed: _openCategories,
            child: const Text('Crear categoría'),
          ),
        ),
      );
    }

    final entries = <({Product product, int categoryId, String categoryName})>[
      for (final category in _categories)
        for (final product in category.products)
          (
            product: product,
            categoryId: category.id,
            categoryName: category.name,
          ),
      for (final product in _uncategorized)
        (product: product, categoryId: 0, categoryName: 'Sin categoría'),
    ];
    // Los números de los filtros salen de aquí: dicen lo que se va a ver.
    final matching = entries
        .where(
          (entry) =>
              (_category == -1 || entry.categoryId == _category) &&
              _normalize(entry.product.name).contains(_normalize(_search.text)),
        )
        .toList();
    final filtered = matching
        .where(
          (entry) =>
              _availability == -1 ||
              entry.product.isAvailable == (_availability == 1),
        )
        .toList();
    final pages = (filtered.length / _pageSize).ceil().clamp(
      1,
      entries.length + 1,
    );
    final page = _page.clamp(0, pages - 1);
    final visible = filtered.skip(page * _pageSize).take(_pageSize).toList();
    final wide = isWide(context);
    Widget tile(
      ({Product product, int categoryId, String categoryName}) entry,
    ) => _ProductTile(
      key: ValueKey(entry.product.id),
      card: wide,
      product: entry.product,
      categoryName: entry.categoryName,
      saving: _saving.contains(entry.product.id),
      onChanged: (value) => _toggle(entry.product, value),
      onTap: () => _openForm(
        product: entry.product,
        categoryId: entry.categoryId == 0 ? null : entry.categoryId,
      ),
    );
    final search = TextField(
      controller: _search,
      onChanged: (_) => setState(() => _page = 0),
      decoration: const InputDecoration(
        hintText: 'Buscar un plato',
        prefixIcon: Icon(AppIcons.search),
      ),
    );
    final pills = [
      for (final (index, label, value) in const [
        (0, 'Todos', -1),
        (1, 'Disponibles', 1),
        (2, 'Agotados', 0),
      ])
        FilterPill(
          key: ValueKey('menu-availability-$index'),
          label: label,
          count: matching
              .where(
                (entry) =>
                    value == -1 || entry.product.isAvailable == (value == 1),
              )
              .length,
          selected: _availability == value,
          onTap: () => setState(() {
            _availability = value;
            _page = 0;
          }),
        ),
    ];
    final category = TextButton.icon(
      key: const ValueKey('menu-category-filter'),
      onPressed: _pickCategory,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 10),
      ),
      iconAlignment: IconAlignment.end,
      icon: const Icon(AppIcons.chevronDown, size: 20),
      label: Text(
        _category == -1
            ? 'Todas las categorías'
            : _category == 0
            ? 'Sin categoría'
            : _categories
                  .firstWhere((category) => category.id == _category)
                  .name,
      ),
    );
    final count = Text(
      '${filtered.length} de ${entries.length} platos',
      style: const TextStyle(fontSize: 14, color: AppTheme.inkMuted),
    );
    return RefreshIndicator(
      onRefresh: _load,
      child: SingleChildScrollView(
        key: const ValueKey('menu-scroll'),
        physics: const AlwaysScrollableScrollPhysics(),
        // Abajo queda lugar para que el botón no tape la última fila.
        padding: wide
            ? const EdgeInsets.fromLTRB(32, 0, 32, 32)
            : const EdgeInsets.fromLTRB(16, 0, 16, 96),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide)
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(width: 340, child: search),
                  ...pills,
                  category,
                  count,
                ],
              )
            else ...[
              search,
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(spacing: 8, children: pills),
              ),
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: category,
                    ),
                  ),
                  const SizedBox(width: 12),
                  count,
                ],
              ),
            ],
            if (_category != -1 ||
                _availability != -1 ||
                _search.text.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _resetFilters,
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.coralDeep,
                    padding: EdgeInsets.zero,
                  ),
                  child: const Text('Limpiar filtros'),
                ),
              ),
            if (filtered.isEmpty)
              const EmptyNotice(
                icon: AppIcons.searchOff,
                title: 'No hay platos con estos filtros',
                message: 'Probá otra búsqueda o limpiá los filtros.',
              ),
            if (wide && visible.isNotEmpty) ...[
              const SizedBox(height: 18),
              _grid([for (final entry in visible) tile(entry)]),
            ] else
              for (final entry in visible) tile(entry),
            if (pages > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Página anterior',
                    onPressed: page == 0
                        ? null
                        : () => setState(() => _page = page - 1),
                    icon: const Icon(AppIcons.chevronLeft),
                  ),
                  Flexible(child: Text('Página ${page + 1} de $pages')),
                  IconButton(
                    tooltip: 'Página siguiente',
                    onPressed: page + 1 >= pages
                        ? null
                        : () => setState(() => _page = page + 1),
                    icon: const Icon(AppIcons.chevronRight),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  /// Tarjetas del mismo ancho, y del mismo alto en cada fila.
  Widget _grid(List<Widget> tiles) => LayoutBuilder(
    builder: (context, box) {
      final columns = (box.maxWidth / 316).floor().clamp(1, 4);
      return Column(
        spacing: 16,
        children: [
          for (var start = 0; start < tiles.length; start += columns)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: [
                  for (var i = start; i < start + columns; i++)
                    Expanded(
                      child: i < tiles.length
                          ? tiles[i]
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
        ],
      );
    },
  );

  Future<void> _pickCategory() async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (context) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: const Text(
                  'Filtrar por categoría',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final entry in <({int id, String name, int count})>[
                      (
                        id: -1,
                        name: 'Todas las categorías',
                        count:
                            _categories.fold<int>(
                              0,
                              (sum, category) => sum + category.products.length,
                            ) +
                            _uncategorized.length,
                      ),
                      for (final category in _categories)
                        (
                          id: category.id,
                          name: category.name,
                          count: category.products.length,
                        ),
                      if (_uncategorized.isNotEmpty || _category == 0)
                        (
                          id: 0,
                          name: 'Sin categoría',
                          count: _uncategorized.length,
                        ),
                    ])
                      ListTile(
                        key: ValueKey('menu-category-${entry.id}'),
                        selected: _category == entry.id,
                        selectedColor: AppTheme.ink,
                        selectedTileColor: AppTheme.fill,
                        leading: Icon(
                          _category == entry.id ? AppIcons.done : AppIcons.food,
                        ),
                        title: Text(entry.name),
                        trailing: Text('${entry.count}'),
                        onTap: () => Navigator.of(context).pop(entry.id),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || selected == null) {
      return;
    }
    setState(() {
      _category = selected;
      _page = 0;
    });
  }
}

/// Una fila del menu: el plato a la izquierda, su interruptor a la derecha.
/// En computadora es una tarjeta, con el interruptor abajo.
///
/// Tocar la fila abre el formulario para editarlo. El interruptor es SOLO
/// para agotar: son dos acciones distintas y por eso estan separadas.
class _ProductTile extends StatelessWidget {
  const _ProductTile({
    super.key,
    required this.categoryName,
    required this.product,
    required this.saving,
    required this.onChanged,
    required this.onTap,
    required this.card,
  });

  final bool card;
  final String categoryName;
  final Product product;
  final bool saving;
  final ValueChanged<bool> onChanged;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final available = product.isAvailable;
    final ink = available ? AppTheme.ink : AppTheme.inkMuted;
    const muted = TextStyle(fontSize: 14, color: AppTheme.inkMuted);
    final placeholder = ColoredBox(
      color: AppTheme.categoryTints[0],
      child: const Icon(AppIcons.food, color: AppTheme.inkMuted),
    );
    final info = InkWell(
      onTap: saving ? null : onTap,
      child: Padding(
        padding: card
            ? const EdgeInsets.all(14)
            : const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Opacity(
              opacity: available ? 1 : .5,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox.square(
                  dimension: 72,
                  child: product.imageUrl == null
                      ? placeholder
                      : Image.network(
                          product.imageUrl!,
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                          errorBuilder: (_, error, stackTrace) => placeholder,
                        ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Flexible(child: Text(categoryName, style: muted)),
                      if (!card) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          AppIcons.edit,
                          size: 16,
                          color: AppTheme.inkMuted,
                          semanticLabel: 'Editar plato',
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '\$${product.price}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: ink,
                        ),
                      ),
                      if (product.hasDiscount) ...[
                        Text(
                          '\$${product.regularPrice}',
                          style: muted.copyWith(
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                        const Text(
                          'Oferta',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.coralDeep,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    final toggle = SizedBox(
      height: 48,
      child: Center(
        child: saving
            ? const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Semantics(
                label: '${product.name} disponible',
                child: BrandSwitch(value: available, onChanged: onChanged),
              ),
      ),
    );
    final label = Text(
      available ? 'Disponible' : 'Agotado',
      style: TextStyle(
        fontSize: card ? 14 : 12,
        fontWeight: FontWeight.w600,
        color: available ? AppTheme.success : AppTheme.inkMuted,
      ),
    );
    if (card) {
      // Material y no Container: recorta la sombra del mouse en las esquinas.
      return Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: Color(0xFFE3E5E8), width: 1.5),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: info),
            const Divider(height: 1, indent: 14, endIndent: 14),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
              child: Row(
                children: [
                  toggle,
                  const SizedBox(width: 6),
                  Expanded(child: label),
                  TextButton.icon(
                    onPressed: saving ? null : onTap,
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.ink,
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(AppIcons.edit, size: 18),
                    label: Text(
                      'Editar',
                      semanticsLabel: 'Editar ${product.name}',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTheme.line)),
      ),
      child: Row(
        children: [
          Expanded(child: info),
          const SizedBox(width: 8),
          Column(children: [toggle, label]),
        ],
      ),
    );
  }
}
