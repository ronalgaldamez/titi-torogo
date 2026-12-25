import 'package:flutter/material.dart';

import '../../../core/api_client.dart';
import '../../../core/auth_storage.dart';
import '../../../core/session.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/food_category_icon.dart';
import '../../../models/food_category.dart';
import 'restaurant_categories_repository.dart';

class RestaurantCategoriesDialog extends StatefulWidget {
  const RestaurantCategoriesDialog({super.key});

  @override
  State<RestaurantCategoriesDialog> createState() =>
      _RestaurantCategoriesDialogState();
}

class _RestaurantCategoriesDialogState
    extends State<RestaurantCategoriesDialog> {
  final _session = Session(AuthStorage());
  List<FoodCategory> _categories = [];
  Set<int> _selected = {};
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _saveError;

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
      final data = await RestaurantCategoriesRepository(
        await _session.client(),
      ).load();
      if (!mounted) {
        return;
      }
      setState(() {
        _categories = data.categories;
        _selected = data.selectedIds.intersection(
          data.categories.map((c) => c.id).toSet(),
        );
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await RestaurantCategoriesRepository(
        await _session.client(),
      ).save(_selected);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _saveError = error.message);
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _toggleCategory(int id) {
    if (_saving) {
      return;
    }
    setState(() {
      if (!_selected.add(id)) {
        _selected.remove(id);
      }
    });
  }

  Widget _categoryOption(FoodCategory category) => CheckboxListTile(
    key: ValueKey('local-category-${category.id}'),
    contentPadding: EdgeInsets.zero,
    activeColor: AppTheme.ink,
    secondary: FoodCategoryIcon(
      category: category,
      size: 26,
      color: AppTheme.ink,
    ),
    title: Text(
      category.name,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    ),
    value: _selected.contains(category.id),
    onChanged: _saving ? null : (_) => _toggleCategory(category.id),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(16),
      title: const Text(
        'Tipos de comida',
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
      ),
      content: SizedBox(
        width: 370,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Marcá todo lo que vendés: así te encuentran los clientes.',
                style: TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: AppTheme.inkMuted,
                ),
              ),
              const SizedBox(height: 8),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null) ...[
                Text(_error!),
                TextButton(onPressed: _load, child: const Text('Reintentar')),
              ] else if (_categories.isEmpty)
                const Text('Todavía no hay categorías disponibles.')
              else
                for (final category in _categories) _categoryOption(category),
            ],
          ),
        ),
      ),
      actions: [
        if (_saveError != null)
          Semantics(
            liveRegion: true,
            child: Text(
              _saveError!,
              style: const TextStyle(fontSize: 15, color: AppTheme.coralDeep),
            ),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Volver'),
        ),
        if (!_loading && _error == null)
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Guardando…' : 'Guardar'),
          ),
      ],
    ),
  );
}
