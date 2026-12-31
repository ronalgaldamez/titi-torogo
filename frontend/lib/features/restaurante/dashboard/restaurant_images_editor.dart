import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../../../core/api_client.dart';
import '../../../core/app_icons.dart';
import '../../../core/auth_storage.dart';
import '../../../core/session.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/web_layout.dart';
import '../../../models/restaurant.dart';

class RestaurantImagesEditor extends StatefulWidget {
  const RestaurantImagesEditor({
    required this.restaurant,
    required this.disabled,
    required this.onSaved,
    required this.onSaving,
    this.selectImage,
    super.key,
  });

  final Restaurant restaurant;
  final bool disabled;
  final ValueChanged<Restaurant> onSaved;
  final ValueChanged<bool> onSaving;
  final Future<XFile?> Function()? selectImage;

  @override
  State<RestaurantImagesEditor> createState() => _RestaurantImagesEditorState();
}

class _RestaurantImagesEditorState extends State<RestaurantImagesEditor> {
  final _session = Session(AuthStorage());
  final _selected = <String, (Uint8List, String)>{};
  bool _picking = false;
  bool _saving = false;

  Future<void> _pick(String slot) async {
    if (widget.disabled || _picking || _saving) {
      return;
    }
    setState(() => _picking = true);
    try {
      final file =
          await (widget.selectImage?.call() ??
              ImagePicker().pickImage(source: ImageSource.gallery));
      if (file == null) {
        return;
      }
      if (await file.length() > 5 * 1024 * 1024) {
        throw ApiException('Cada imagen puede pesar hasta 5 MB.');
      }
      if (!RegExp(
        r'\.(png|jpe?g|webp)$',
        caseSensitive: false,
      ).hasMatch(file.name)) {
        throw ApiException('Elegí una imagen PNG, JPG o WebP.');
      }
      final bytes = await file.readAsBytes();
      if (mounted) {
        setState(() => _selected[slot] = (bytes, file.name));
      }
    } catch (error) {
      if (mounted) {
        _notice(
          error is ApiException
              ? error.message
              : 'No pudimos abrir la imagen. Intentá de nuevo.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _picking = false);
      }
    }
  }

  void _notice(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _save() async {
    if (_selected.isEmpty || widget.disabled || _saving || _picking) {
      return;
    }
    setState(() => _saving = true);
    widget.onSaving(true);
    try {
      final api = await _session.client();
      final response = await api.upload(
        '/restaurant/images',
        files: [
          for (final entry in _selected.entries)
            http.MultipartFile.fromBytes(
              entry.key,
              entry.value.$1,
              filename: entry.value.$2,
            ),
        ],
      );
      final restaurant = Restaurant.fromJson(
        response['restaurant'] as Map<String, dynamic>,
      );
      if (!mounted) {
        return;
      }
      final message = _selected.length == 2
          ? 'Logo y portada actualizados.'
          : _selected.containsKey('logo')
          ? 'Logo actualizado.'
          : 'Portada actualizada.';
      setState(() => _selected.clear());
      widget.onSaved(restaurant);
      _notice(message);
    } catch (error) {
      if (mounted) {
        _notice(
          error is ApiException
              ? error.message
              : 'No pudimos guardar las imágenes. Intentá de nuevo.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        widget.onSaving(false);
      }
    }
  }

  Widget _image(String slot, String? url, BoxFit fit, Widget fallback) {
    final bytes = _selected[slot]?.$1;
    if (bytes != null) {
      return Image.memory(
        bytes,
        fit: fit,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, error, stack) => fallback,
      );
    }
    if (url != null) {
      return Image.network(
        url,
        fit: fit,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, error, stack) => fallback,
      );
    }
    return fallback;
  }

  double get _coverHeight => isWide(context) ? 200 : 160;

  Widget _camera(String slot, bool disabled) {
    final cover = slot == 'cover';
    if (isWide(context)) {
      return OutlinedButton.icon(
        key: ValueKey('pick-$slot'),
        onPressed: disabled ? null : () => _pick(slot),
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AppTheme.ink,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: const StadiumBorder(),
          side: const BorderSide(color: Color(0xFFE3E5E8), width: 1.5),
          textStyle: const TextStyle(
            fontFamily: AppTheme.font,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        icon: const Icon(AppIcons.camera, size: 18),
        label: Text(cover ? 'Cambiar portada' : 'Cambiar logo'),
      );
    }
    return IconButton(
      key: ValueKey('pick-$slot'),
      tooltip: cover ? 'Cambiar portada' : 'Cambiar logo',
      onPressed: disabled ? null : () => _pick(slot),
      icon: Icon(AppIcons.camera, size: cover ? 22 : 16),
      style: IconButton.styleFrom(
        backgroundColor: cover ? Colors.white : AppTheme.ink,
        foregroundColor: cover ? AppTheme.ink : Colors.white,
        disabledBackgroundColor: cover ? AppTheme.fill : AppTheme.inkMuted,
        fixedSize: Size.square(cover ? 48 : 34),
        minimumSize: const Size.square(34),
        tapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.standard,
        padding: EdgeInsets.zero,
      ),
    );
  }

  Widget _visuals(bool disabled) {
    final name = widget.restaurant.name.trim();
    return Stack(
      children: [
        SizedBox(
          key: const ValueKey('local-cover-frame'),
          height: _coverHeight,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(
                color: AppTheme.categoryTints[0],
                child: _image(
                  'cover',
                  widget.restaurant.coverUrl,
                  BoxFit.cover,
                  const Center(
                    child: Text(
                      'Agregá tu foto de portada',
                      style: TextStyle(fontSize: 15, color: AppTheme.inkMuted),
                    ),
                  ),
                ),
              ),
              Positioned(top: 12, right: 12, child: _camera('cover', disabled)),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, _coverHeight - 34, 16, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Más grande que el logo: el botón ocupa 48 aunque se vea de 34.
              SizedBox(
                width: 97,
                height: 93,
                child: Stack(
                  children: [
                    Container(
                      key: const ValueKey('local-logo-frame'),
                      width: 84,
                      height: 84,
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x24000000),
                            blurRadius: 14,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: _image(
                          'logo',
                          widget.restaurant.logoUrl,
                          BoxFit.contain,
                          Center(
                            child: Text(
                              name.isEmpty
                                  ? 'L'
                                  : name.characters.first.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (!isWide(context))
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: _camera('logo', disabled),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 42),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      Text(
                        name,
                        key: const ValueKey('local-business-name'),
                        style: const TextStyle(
                          fontSize: 24,
                          height: 1.2,
                          letterSpacing: -.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (isWide(context)) _camera('logo', disabled),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final disabled = widget.disabled || _saving || _picking;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _visuals(disabled),
        if (_selected.isNotEmpty)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.categoryTints[1],
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _selected.length == 2
                      ? 'Logo y portada sin guardar'
                      : _selected.containsKey('logo')
                      ? 'Logo sin guardar'
                      : 'Portada sin guardar',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton(
                      key: const ValueKey('discard-restaurant-images'),
                      onPressed: disabled
                          ? null
                          : () => setState(() => _selected.clear()),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      child: const Text('Descartar'),
                    ),
                    FilledButton(
                      key: const ValueKey('save-restaurant-images'),
                      onPressed: disabled ? null : _save,
                      child: Text(_saving ? 'Guardando…' : 'Guardar'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        if (_saving || _picking)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: LinearProgressIndicator(),
          ),
      ],
    );
  }
}
