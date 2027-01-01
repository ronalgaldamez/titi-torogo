import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/app_icons.dart';
import '../../../core/location.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/torogo_map.dart';

/// Marcar el punto de entrega moviendo el mapa.
///
/// Una computadora no tiene GPS: su ubicacion puede fallar por kilometros.
class PlacePickerScreen extends StatefulWidget {
  const PlacePickerScreen({required this.start, super.key});

  final Place start;

  static Future<Place?> open(BuildContext context, Place start) =>
      Navigator.of(context).push<Place>(
        MaterialPageRoute<Place>(
          builder: (_) => PlacePickerScreen(start: start),
        ),
      );

  @override
  State<PlacePickerScreen> createState() => _PlacePickerScreenState();
}

class _PlacePickerScreenState extends State<PlacePickerScreen> {
  final _map = MapController();
  bool _locating = false;

  /// El error de la última lectura del GPS. null = el punto lo puso la persona.
  double? _error;

  /// La búsqueda que vale. Mover el mapa la cambia: manda lo que puso la persona.
  int _search = 0;

  /// Donde se puso el mapa solo, sin que la persona lo moviera.
  late LatLng _from;

  /// Sin GPS el mapa abre en el Mall del Sol: hasta que lo muevan, ese punto
  /// no lo eligió nadie y el motorista iría a otro lado.
  late bool _chosen;

  @override
  void initState() {
    super.initState();
    _startAt(widget.start);
    _map.mapEventStream.listen((event) {
      // El zoom también corre el centro, pero acercarse no es elegir.
      final moved =
          event.source == MapEventSource.onDrag ||
          event.source == MapEventSource.keyboard;
      if (moved) {
        _search++;
        if (_locating || _error != null) {
          setState(() {
            _locating = false;
            _error = null;
          });
        }
      }
      if (!_chosen &&
          moved &&
          const Distance()(event.camera.center, _from) > 15) {
        setState(() => _chosen = true);
      }
    });
  }

  void _startAt(Place place) {
    _from = LatLng(place.latitude, place.longitude);
    _chosen = place.isReal && !place.isApproximate;
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  Future<void> _goToMe() async {
    final search = ++_search;
    setState(() {
      _locating = true;
      _error = null;
    });
    final place = await LocationService().current(
      precise: true,
      onReading: (reading) {
        if (search == _search) _show(reading);
      },
    );
    if (!mounted || search != _search) return;
    setState(() => _locating = false);
    if (place.isReal) {
      // Si hubo lecturas, la mejor ya está en el mapa.
      if (_error == null) _show(place);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No pudimos obtener tu ubicación. Mové el mapa.'),
        ),
      );
    }
  }

  /// Lleva el pin a esa lectura.
  void _show(Place place) {
    if (!mounted) return;
    // Solo la primera acerca el mapa: después manda el zoom de la persona.
    final zoom = _error == null ? 18.0 : _map.camera.zoom;
    setState(() {
      _startAt(place);
      _error = place.accuracyMeters;
    });
    _map.move(_from, zoom);
  }

  String get _hint {
    if (_locating) {
      return _error == null || _error! > Place.preciseMeters
          ? 'Buscando tu punto exacto…'
          : 'Buscando tu punto exacto… (±${_error!.round()} m)';
    }
    if ((_error ?? 0) > Place.preciseMeters) {
      return 'Tu ubicación es aproximada. Mové el mapa hasta tu puerta.';
    }
    return (_error ?? 0) > Place.doorMeters
        ? 'El GPS puede fallar unos ${_error!.round()} m. Mové el mapa hasta que el pin quede en tu puerta.'
        : 'Mové el mapa hasta que el pin quede en tu puerta.';
  }

  void _use() {
    final center = _map.camera.center;
    Navigator.of(context).pop(
      Place(
        latitude: center.latitude,
        longitude: center.longitude,
        isReal: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('¿Dónde te lo llevamos?')),
    body: Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              TorogoMap(
                controller: _map,
                points: const [],
                center: MapPoint(
                  latitude: widget.start.latitude,
                  longitude: widget.start.longitude,
                  icon: AppIcons.place,
                  color: AppTheme.coral,
                ),
                zoom: 16,
                height: double.infinity,
                radius: 0,
              ),
              // La punta del pin, y no su centro, es la que marca el lugar.
              const IgnorePointer(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 50),
                    // Relleno: uno de línea se pierde sobre las calles.
                    child: Icon(
                      Icons.location_on_rounded,
                      size: 56,
                      color: AppTheme.coral,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 12,
                top: 12,
                child: IconButton.filled(
                  tooltip: 'Ir a mi ubicación',
                  onPressed: _locating ? null : _goToMe,
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white,
                    disabledBackgroundColor: Colors.white,
                    foregroundColor: AppTheme.ink,
                    fixedSize: const Size.square(48),
                  ),
                  icon: _locating
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(AppIcons.myLocation),
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  _hint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.inkMuted),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: 420,
                  child: FilledButton(
                    onPressed: _chosen ? _use : null,
                    child: Text(
                      _chosen ? 'Usar este punto' : 'Primero mové el mapa',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
