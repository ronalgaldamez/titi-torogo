import 'package:flutter/material.dart';

import '../../../core/api_client.dart';
import '../../../core/app_icons.dart';
import '../../../core/auth_storage.dart';
import '../../../core/session.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/web_layout.dart';
import '../../shared/brand_widgets.dart';
import '../../shared/client_profile_widgets.dart';
import '../../../models/menu_category.dart';
import 'menu_repository.dart';

/// Las categorias del menu: crear, renombrar y borrar.
///
/// Es la parte de "Categorias del menu" del AGENDS. Las categorias son lo que
/// le da orden a la carta: sin ellas el cliente ve una lista larga de platos
/// sueltos y no encuentra nada.
///
/// Esta pantalla NO devuelve nada al cerrarse: la pantalla del menu se
/// recarga siempre al volver. Una peticion de mas cuesta menos que mostrar
/// datos viejos.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({required this.categories, super.key});

  /// Las que ya tenia el menu, para no abrir con un circulo de carga.
  final List<MenuCategory> categories;

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  final Session _session = Session(AuthStorage());

  late List<MenuCategory> _categories = widget.categories;

  /// Mientras hay una peticion en vuelo no se deja tocar nada: dos toques
  /// seguidos sobre "borrar" mandarian dos borrados y el segundo daria 404.
  bool _busy = false;

  Future<void> _reload() async {
    try {
      final ApiClient api = await _session.client();
      final MenuData data = await MenuRepository(api).load();

      if (!mounted) {
        return;
      }

      setState(() {
        _categories = data.categories;
        _busy = false;
      });
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() => _busy = false);
      _showError(error.message);
    }
  }

  /// Hace una accion contra la API y despues recarga la lista.
  ///
  /// Las tres acciones comparten esto: bloquear, avisar si falla y volver a
  /// pedir las categorias. Escribirlo tres veces es pedir que una quede
  /// distinta de las otras.
  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);

    try {
      await action();
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() => _busy = false);
      _showError(error.message);
      return;
    }

    if (!mounted) {
      return;
    }

    await _reload();
  }

  Future<void> _create() async {
    final String? name = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (BuildContext context) =>
          const _NameDialog(title: 'Nueva categoría'),
    );

    if (name == null || !mounted) {
      return;
    }

    await _run(() async {
      final ApiClient api = await _session.client();
      await MenuRepository(api).createCategory(name);
    });
  }

  Future<void> _rename(MenuCategory category) async {
    final String? name = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (BuildContext context) =>
          _NameDialog(title: 'Renombrar categoría', initial: category.name),
    );

    // Si no cambio nada, no se molesta al servidor.
    if (name == null || name == category.name || !mounted) {
      return;
    }

    await _run(() async {
      final ApiClient api = await _session.client();
      await MenuRepository(api).updateCategory(id: category.id, name: name);
    });
  }

  Future<void> _delete(MenuCategory category) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text('¿Borrar "${category.name}"?'),
        // El aviso cambia segun tenga platos o no. Es la diferencia entre
        // "no pasa nada" y "tus platos se van a desacomodar".
        content: Text(
          category.productCount == 0
              ? 'La categoría está vacía: no se pierde ningún plato.'
              : 'Sus ${category.productCount} platos NO se borran: quedan sin '
                    'categoría y los podés volver a acomodar.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );

    if (!(confirmed ?? false) || !mounted) {
      return;
    }

    await _run(() async {
      final ApiClient api = await _session.client();
      await MenuRepository(api).deleteCategory(category.id);
    });
  }

  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: formBar(context),
    body: SafeArea(
      top: false,
      child: Column(
        children: [
          if (_busy) const LinearProgressIndicator(minHeight: 3),
          Expanded(
            child: ListView(
              padding:
                  formSides(context) +
                  EdgeInsets.only(top: isWide(context) ? 24 : 0, bottom: 16),
              children: [
                const Text(
                  'Categorías',
                  style: TextStyle(
                    fontSize: 28,
                    letterSpacing: -.7,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Ordenan tu menú para que el cliente encuentre rápido.',
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.4,
                    color: AppTheme.inkMuted,
                  ),
                ),
                const SizedBox(height: 12),
                if (_categories.isEmpty)
                  const EmptyNotice(
                    icon: AppIcons.grid,
                    title: 'Creá tu primera categoría',
                    message: 'Por ejemplo: entradas, parrilla o bebidas.',
                  ),
                for (final category in _categories)
                  _CategoryRow(
                    category: category,
                    onRename: _busy ? null : () => _rename(category),
                    onDelete: _busy ? null : () => _delete(category),
                  ),
              ],
            ),
          ),
          Padding(
            padding:
                formSides(context) + const EdgeInsets.only(top: 8, bottom: 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _busy ? null : _create,
                icon: const Icon(AppIcons.add),
                label: const Text('Nueva categoría'),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.category,
    required this.onRename,
    required this.onDelete,
  });
  final MenuCategory category;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(vertical: 6),
    shape: const Border(bottom: BorderSide(color: AppTheme.line)),
    onTap: onRename,
    title: Text(
      category.name,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
    ),
    subtitle: Text(
      category.productCount == 0
          ? 'Sin platos todavía'
          : category.productCount == 1
          ? '1 plato'
          : '${category.productCount} platos',
      style: const TextStyle(fontSize: 14, color: AppTheme.inkMuted),
    ),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(AppIcons.edit, size: 20, color: AppTheme.inkMuted),
        const SizedBox(width: 8),
        IconButton(
          onPressed: onDelete,
          icon: const Icon(AppIcons.delete),
          color: AppTheme.coralDeep,
          tooltip: 'Borrar categoría',
        ),
      ],
    ),
  );
}

/// El cuadro para pedir o editar el nombre de una categoria.
///
/// Es un widget con estado propio y no un par de lineas dentro del dialogo
/// porque el `TextEditingController` tiene que vivir y morir con el. Crearlo
/// afuera y liberarlo al cerrar deja un hueco: Flutter lo sigue usando
/// mientras el cuadro se esta cerrando.
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, this.initial});

  final String title;
  final String? initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial ?? '',
  );

  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final String name = _controller.text.trim();

    if (name.isEmpty) {
      setState(() => _error = 'Poné un nombre.');
      return;
    }

    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) => ProfileSheet(
    title: widget.title,
    onClose: () => Navigator.pop(context),
    children: [
      TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 60,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          hintText: 'Ej. Postres',
          helperText: 'Así la verán tus clientes.',
          errorText: _error,
          errorMaxLines: 3,
        ),
        onSubmitted: (_) => _submit(),
      ),
      const SizedBox(height: 20),
      ProfilePrimaryButton(label: 'Guardar categoría', onPressed: _submit),
    ],
  );
}
