import 'dart:ui' as ui;
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/api_client.dart';
import '../../../core/auth_storage.dart';
import '../../../core/session.dart';
import '../../../core/theme.dart';
import '../../../core/money.dart';
import '../../../models/menu_category.dart';
import '../../../models/product.dart';
import '../../shared/brand_widgets.dart';
import 'menu_repository.dart';

/// El formulario de un plato: sirve para AGREGAR y para EDITAR.
///
/// Es pantalla completa y no un cuadro chico porque son varios campos mas el
/// teclado: en un modal apretado el teclado tapa el boton de guardar, que es
/// justo el que hay que tocar.
///
/// Al cerrarse devuelve `true` si guardo algo, para que la pantalla del menu
/// sepa que tiene que volver a cargar.
class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({
    required this.categories,
    this.product,
    this.categoryId,
    this.selectImage,
    super.key,
  });

  /// Las categorias del restaurante, para elegir donde va el plato.
  final List<MenuCategory> categories;

  /// null = plato nuevo.
  final Product? product;

  /// En que categoria esta HOY el plato que se edita.
  ///
  /// Se recibe aparte en vez de leerlo del plato porque la API todavia no
  /// manda `menu_category_id` dentro del producto. La pantalla del menu sabe
  /// en que categoria lo esta mostrando, asi que se lo pasa ella.
  final int? categoryId;
  final Future<XFile?> Function()? selectImage;

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  /// El precio se valida como TEXTO, con la misma forma que exige el backend:
  /// digitos y hasta dos decimales.
  ///
  /// Nada de `double.parse`: aceptaria "1.005" y despues la base lo redondearia
  /// sin avisarle a nadie, y el restaurante veria un precio que no escribio.
  static final RegExp _pricePattern = RegExp(r'^\d+(\.\d{1,2})?$');

  final Session _session = Session(AuthStorage());
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late final TextEditingController _name;
  late final TextEditingController _description;

  /// El precio viaja y se edita como String, igual que en toda la app.
  late final TextEditingController _price;

  late final TextEditingController _salePrice;
  bool _offerEnabled = false;
  DateTime? _offerStart;
  DateTime? _offerEnd;
  (Uint8List, String)? _photo;
  bool _picking = false;
  int? _categoryId;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.product != null;

  @override
  void initState() {
    super.initState();

    final Product? product = widget.product;

    _name = TextEditingController(text: product?.name ?? '');
    _description = TextEditingController(text: product?.description ?? '');
    _price = TextEditingController(
      text: product?.regularPrice ?? product?.price ?? '',
    );
    _salePrice = TextEditingController(text: product?.salePrice ?? '');
    _offerEnabled = product?.offerEnabled ?? false;
    _offerStart = product?.offerStartsAt == null
        ? null
        : _salvadorTime(product!.offerStartsAt!);
    _offerEnd = product?.offerEndsAt == null
        ? null
        : _salvadorTime(product!.offerEndsAt!);
    _price.addListener(_refreshPreview);
    _salePrice.addListener(_refreshPreview);
    _categoryId = widget.categoryId;
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _price.removeListener(_refreshPreview);
    _salePrice.removeListener(_refreshPreview);
    _price.dispose();
    _salePrice.dispose();
    super.dispose();
  }

  String? _validateName(String? value) {
    final String text = (value ?? '').trim();

    if (text.isEmpty) {
      return 'Poné el nombre del plato.';
    }

    if (text.length > 120) {
      return 'El nombre es demasiado largo.';
    }

    return null;
  }

  String? _validateDescription(String? value) {
    if ((value ?? '').length > 500) {
      return 'La descripción es demasiado larga.';
    }

    return null;
  }

  String? _validatePrice(String? value) {
    final String text = (value ?? '').trim();

    if (text.isEmpty) {
      return 'Poné el precio.';
    }

    if (!_pricePattern.hasMatch(text)) {
      return 'Solo números, con hasta dos decimales (ej. 1.50).';
    }

    return null;
  }

  /// Guarda: crea el plato o lo actualiza, segun de donde se haya entrado.
  Future<void> _save() async {
    if (_saving || _picking) {
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    if (_offerEnabled &&
        (_offerStart == null ||
            _offerEnd == null ||
            !_offerEnd!.isAfter(_offerStart!))) {
      setState(() => _error = 'La oferta debe terminar después de empezar.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final ApiClient api = await _session.client();
      final MenuRepository repository = MenuRepository(api);

      // Vacio = sin descripcion. Se manda null y no "" para que la base
      // guarde NULL, que es lo que significa "no tiene".
      final String description = _description.text.trim();

      if (_isEditing) {
        await repository.updateProduct(
          id: widget.product!.id,
          name: _name.text.trim(),
          price: _price.text.trim(),
          description: description.isEmpty ? null : description,
          categoryId: _categoryId,
          image: _photo,
          offerEnabled: _offerEnabled,
          salePrice: _offerEnabled ? _salePrice.text.trim() : null,
          offerStartsAt: _offerEnabled ? _encodeDate(_offerStart!) : null,
          offerEndsAt: _offerEnabled ? _encodeDate(_offerEnd!) : null,
        );
      } else {
        await repository.createProduct(
          name: _name.text.trim(),
          price: _price.text.trim(),
          description: description.isEmpty ? null : description,
          categoryId: _categoryId,
          image: _photo,
          offerEnabled: _offerEnabled,
          salePrice: _offerEnabled ? _salePrice.text.trim() : null,
          offerStartsAt: _offerEnabled ? _encodeDate(_offerStart!) : null,
          offerEndsAt: _offerEnabled ? _encodeDate(_offerEnd!) : null,
        );
      }

      if (!mounted) {
        return;
      }

      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() => _error = error.message);
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  /// Borra el plato, con confirmacion.
  ///
  /// El texto del cuadro empuja a usar el interruptor cuando lo que pasa es
  /// que hoy no hay: borrar es para cuando el plato sale del menu de verdad.
  Future<void> _delete() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('¿Borrar este plato?'),
        content: const Text(
          'Deja de aparecer en tu menú. Si solo se te acabó hoy, apagalo con '
          'el interruptor en vez de borrarlo.',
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

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final ApiClient api = await _session.client();
      await MenuRepository(api).deleteProduct(widget.product!.id);

      if (!mounted) {
        return;
      }

      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _error = error.message;
        _saving = false;
      });
    }
  }

  void _refreshPreview() => setState(() {});

  // El Salvador no cambia de horario; los selectores editan la hora de pared, no la del teléfono.
  static DateTime _salvadorTime(DateTime instant) {
    final time = instant.toUtc().subtract(const Duration(hours: 6));
    return DateTime(time.year, time.month, time.day, time.hour, time.minute);
  }

  static String _two(int value) => value.toString().padLeft(2, '0');
  static String _encodeDate(DateTime date) =>
      '${date.year}-${_two(date.month)}-${_two(date.day)}T${_two(date.hour)}:${_two(date.minute)}:00-06:00';
  static String _dateLabel(DateTime? date) => date == null
      ? 'Elegir fecha y hora'
      : '${_two(date.day)}/${_two(date.month)}/${date.year} · ${_two(date.hour)}:${_two(date.minute)}';

  Future<void> _pickDate(bool start) async {
    final initial =
        (start ? _offerStart : _offerEnd) ?? _salvadorTime(DateTime.now());
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) {
      return;
    }
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) {
      return;
    }
    setState(() {
      final value = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
      if (start) {
        _offerStart = value;
      } else {
        _offerEnd = value;
      }
      _error = null;
    });
  }

  Future<void> _pickPhoto() async {
    if (_saving || _picking) {
      return;
    }
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final file =
          await (widget.selectImage?.call() ??
              ImagePicker().pickImage(source: ImageSource.gallery));
      if (file == null) {
        return;
      }
      if (await file.length() > 5 * 1024 * 1024 ||
          !RegExp(
            r'\.(png|jpe?g|webp)$',
            caseSensitive: false,
          ).hasMatch(file.name)) {
        throw ApiException('Elegí una imagen JPG, PNG o WebP de hasta 5 MB.');
      }
      final bytes = await file.readAsBytes();
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          if (descriptor.width > 6000 || descriptor.height > 6000) {
            throw ApiException(
              'La foto no puede superar 6000 píxeles por lado.',
            );
          }
        } finally {
          descriptor.dispose();
        }
      } finally {
        buffer.dispose();
      }
      if (mounted) {
        setState(() => _photo = (bytes, file.name));
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is ApiException
              ? error.message
              : 'No pudimos abrir esa foto. Probá otra.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _picking = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final disabled = _saving || _picking;
    final normal = Money.toCents(_price.text);
    final sale = Money.toCents(_salePrice.text);
    final discount = normal > 0 && sale < normal
        ? ((normal - sale) * 100 + normal ~/ 2) ~/ normal
        : 0;
    const muted = TextStyle(
      fontSize: 14,
      height: 1.4,
      color: AppTheme.inkMuted,
    );
    void toggleOffer(bool value) => setState(() {
      _offerEnabled = value;
      _error = null;
    });
    return PopScope(
      canPop: !disabled,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
        ),
        body: SafeArea(
          top: false,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _isEditing ? 'Editar plato' : 'Agregar plato',
                    style: const TextStyle(
                      fontSize: 28,
                      letterSpacing: -.7,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: SizedBox(
                      height: 208,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _photoPreview(),
                          Positioned(
                            right: 12,
                            bottom: 12,
                            child: FilledButton.icon(
                              key: const ValueKey('product-pick-photo'),
                              onPressed: disabled ? null : _pickPhoto,
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppTheme.ink,
                                minimumSize: const Size(0, 48),
                                textStyle: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              icon: const Icon(
                                Icons.camera_alt_outlined,
                                size: 20,
                              ),
                              label: Text(
                                _photo == null &&
                                        widget.product?.imageUrl == null
                                    ? 'Agregar foto'
                                    : 'Cambiar foto',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text('JPG, PNG o WebP, hasta 5 MB.', style: muted),
                  if (_picking || (_saving && _photo != null)) ...[
                    const SizedBox(height: 10),
                    const LinearProgressIndicator(
                      semanticsLabel: 'Procesando foto',
                    ),
                  ],
                  const SizedBox(height: 20),
                  _field(
                    _name,
                    'Nombre del plato',
                    _validateName,
                    disabled: disabled,
                  ),
                  const SizedBox(height: 16),
                  _field(
                    _description,
                    'Descripción (opcional)',
                    _validateDescription,
                    maxLines: 2,
                    disabled: disabled,
                  ),
                  const SizedBox(height: 16),
                  _field(
                    _price,
                    'Precio',
                    _validatePrice,
                    money: true,
                    disabled: disabled,
                  ),
                  const SizedBox(height: 20),
                  const Text('Categoría', style: _label),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final entry in <({int? id, String name})>[
                        for (final category in widget.categories)
                          (id: category.id, name: category.name),
                        (id: null, name: 'Sin categoría'),
                      ])
                        FilterPill(
                          label: entry.name,
                          selected: _categoryId == entry.id,
                          onTap: disabled
                              ? null
                              : () => setState(() => _categoryId = entry.id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(),
                  Semantics(
                    key: const ValueKey('product-offer-toggle'),
                    container: true,
                    child: MergeSemantics(
                      child: InkWell(
                        onTap: disabled
                            ? null
                            : () => toggleOffer(!_offerEnabled),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            children: [
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Poner en oferta',
                                      style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text('Por tiempo limitado', style: muted),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              BrandSwitch(
                                value: _offerEnabled,
                                onChanged: disabled ? null : toggleOffer,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_offerEnabled) ...[
                    const SizedBox(height: 4),
                    _field(
                      _salePrice,
                      'Precio de oferta',
                      (value) {
                        final error = _validatePrice(value);
                        if (error != null) {
                          return error;
                        }
                        return Money.toCents(value!) >=
                                Money.toCents(_price.text)
                            ? 'La oferta debe ser menor que el precio normal.'
                            : null;
                      },
                      money: true,
                      disabled: disabled,
                    ),
                    const SizedBox(height: 16),
                    _dateButton(
                      'Empieza',
                      _offerStart,
                      () => _pickDate(true),
                      disabled,
                    ),
                    const SizedBox(height: 10),
                    _dateButton(
                      'Termina',
                      _offerEnd,
                      () => _pickDate(false),
                      disabled,
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.categoryTints[1],
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Así se verá el precio'),
                          Wrap(
                            spacing: 10,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '\$${Money.fromCents(sale)}',
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '\$${Money.fromCents(normal)}',
                                style: const TextStyle(
                                  fontSize: 16,
                                  decoration: TextDecoration.lineThrough,
                                  color: AppTheme.inkMuted,
                                ),
                              ),
                              if (discount > 0)
                                Text(
                                  '−$discount%',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.coralDeep,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Al terminar vuelve solo al precio normal. Las horas son de El Salvador.',
                            style: muted,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  const Divider(),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.coralDeep,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: disabled ? null : _save,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(58),
                    ),
                    child: Text(
                      _saving
                          ? 'Guardando…'
                          : _isEditing
                          ? 'Guardar cambios'
                          : 'Agregar al menú',
                    ),
                  ),
                  if (_isEditing) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: disabled ? null : _delete,
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.coralDeep,
                        minimumSize: const Size(48, 48),
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 20),
                      label: const Text('Borrar plato'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _photoPreview() {
    final fallback = ColoredBox(
      color: AppTheme.categoryTints[0],
      child: const Icon(
        Icons.add_photo_alternate_outlined,
        color: AppTheme.inkMuted,
        size: 40,
      ),
    );
    if (_photo != null) {
      return Image.memory(
        _photo!.$1,
        fit: BoxFit.cover,
        alignment: const Alignment(0, .34),
        errorBuilder: (_, error, stack) => fallback,
      );
    }
    final url = widget.product?.imageUrl;
    return url == null
        ? fallback
        : Image.network(
            url,
            fit: BoxFit.cover,
            alignment: const Alignment(0, .34),
            errorBuilder: (_, error, stack) => fallback,
          );
  }

  static const _label = TextStyle(fontSize: 15, fontWeight: FontWeight.w700);

  Widget _dateButton(
    String label,
    DateTime? date,
    VoidCallback onTap,
    bool disabled,
  ) => TextButton(
    onPressed: disabled ? null : onTap,
    style: TextButton.styleFrom(
      backgroundColor: AppTheme.fill,
      minimumSize: const Size.fromHeight(54),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    child: Row(
      children: [
        Text(label, style: _label),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            _dateLabel(date),
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    ),
  );

  Widget _field(
    TextEditingController controller,
    String label,
    FormFieldValidator<String> validator, {
    int maxLines = 1,
    bool money = false,
    required bool disabled,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ExcludeSemantics(child: Text(label, style: _label)),
      const SizedBox(height: 8),
      Semantics(
        label: label,
        child: TextFormField(
          controller: controller,
          enabled: !disabled,
          validator: validator,
          maxLines: maxLines,
          textCapitalization: money
              ? TextCapitalization.none
              : TextCapitalization.sentences,
          keyboardType: money
              ? const TextInputType.numberWithOptions(decimal: true)
              : maxLines > 1
              ? TextInputType.multiline
              : TextInputType.text,
          inputFormatters: money
              ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))]
              : null,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          decoration: InputDecoration(
            prefixText: money ? '\$ ' : null,
            errorMaxLines: 3,
          ),
        ),
      ),
    ],
  );
}
