import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:strack_rec/l10n/app_localizations.dart';
import 'package:strack_rec/models/fita_alarm_point.dart';
import 'package:strack_rec/notifiers/location_notifier.dart';
import 'package:strack_rec/notifiers/map_bearing_provider.dart';
import 'package:strack_rec/notifiers/offline_maps_notifier.dart';
import 'package:strack_rec/services/offline_maps_service.dart';
import 'package:strack_rec/services/permissions_service.dart';
import 'package:strack_rec/theme/app_colors.dart';
import 'package:strack_rec/widgets/compass_widget.dart';

class FitaWaypointSelectionScreen extends ConsumerStatefulWidget {
  final bool isOfflineMode;
  final LatLng? selectedPoint;
  final double initialMeters;
  final List<FitaAlarmPoint> initialPoints;

  const FitaWaypointSelectionScreen({
    super.key,
    this.isOfflineMode = false,
    required this.selectedPoint,
    required this.initialMeters,
    this.initialPoints = const [],
  });

  @override
  ConsumerState<FitaWaypointSelectionScreen> createState() =>
      _FitaWaypointSelectionScreenState();
}

class _FitaWaypointSelectionScreenState
    extends ConsumerState<FitaWaypointSelectionScreen> {
  static const _earthRadiusMeters = 6371008.8;
  static const _circleSegments = 64;
  static const _zoomKey = 'fita_map_zoom';
  static Future<void>? _pendingZoomSave;

  MapLibreMapController? mapController;
  List<FitaAlarmPoint> _points = [];
  String? _selectedPointId;
  int _nextPointId = 0;
  SharedPreferences? _preferences;
  String? _styleString;
  String? _pendingOfflineStyle;
  LatLng _initialTarget = const LatLng(41.9794, 2.8214);
  bool _locationEnabled = false;
  bool _centeredOnLocation = false;
  bool _styleReady = false;
  double _initialZoom = 13;
  late double _meters;

  @override
  void initState() {
    super.initState();
    _meters = widget.initialMeters.clamp(10, 500);
    _points = _initialPoints();
    _selectedPointId = _points.isEmpty ? null : _points.last.id;
    if (_selectedPointId != null) {
      _meters = _points.last.meters.clamp(10, 500);
    }
    _init();
  }

  List<FitaAlarmPoint> _initialPoints() {
    if (widget.initialPoints.isNotEmpty) {
      return List<FitaAlarmPoint>.of(widget.initialPoints);
    }
    final point = widget.selectedPoint;
    if (point == null) return [];
    return [
      FitaAlarmPoint(
        id: 'legacy',
        latitude: point.latitude,
        longitude: point.longitude,
        meters: widget.initialMeters,
      ),
    ];
  }

  @override
  void didUpdateWidget(covariant FitaWaypointSelectionScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialPoints.isEmpty &&
        oldWidget.selectedPoint != widget.selectedPoint) {
      setState(() {
        _points = _initialPoints();
        _selectedPointId = _points.isEmpty ? null : _points.last.id;
      });
      _updateFitaMapFeatures();
    }
  }

  Future<void> _init() async {
    final location = ref.read(locationProvider);
    _initialTarget =
        location?.position ??
        widget.selectedPoint ??
        (widget.initialPoints.isEmpty
            ? _initialTarget
            : widget.initialPoints.last.toLatLng());

    try {
      final pendingSave = _pendingZoomSave;
      if (pendingSave != null) await pendingSave;
      final preferences = await SharedPreferences.getInstance();
      _preferences = preferences;
      _initialZoom = preferences.getDouble(_zoomKey) ?? _initialZoom;
    } on Exception catch (error) {
      debugPrint('Error loading fita map zoom: $error');
    }
    if (!mounted) return;

    String? locationError;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (!mounted) return;
        locationError = AppLocalizations.of(context)!.gpsDisabled;
      } else {
        if (!mounted) return;
        if (await PermissionsService.ensureBasicLocation(context)) {
          _locationEnabled = true;
        } else {
          if (!mounted) return;
          locationError = AppLocalizations.of(
            context,
          )!.locationPermissionRequired;
        }
      }
    } on Exception catch (error) {
      debugPrint('Error initializing map location: $error');
      if (!mounted) return;
      locationError = AppLocalizations.of(context)!.locationPermissionRequired;
    }

    // Igual que el mapa principal: en offline es crea amb l'estil online i
    // s'hi aplica l'offline un cop carregat, per evitar crashes del renderer.
    final String style;
    if (widget.isOfflineMode) {
      _pendingOfflineStyle = await OfflineMapsService.instance
          .buildOfflineStyle(ref.read(offlineMapsProvider).downloadedRegionIds);
      style = 'assets/osm_style.json';
    } else {
      style = await OfflineMapsService.instance.buildOnlineStyle();
    }
    if (!mounted) return;
    setState(() => _styleString = style);
    if (locationError != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(locationError)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          t.selectFitaMapTitle,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            onPressed: _points.isEmpty ? null : _clearAllPoints,
            tooltip: t.alarmsFitaClearAll,
            icon: const Icon(Icons.delete_sweep),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_styleString == null)
            const Center(child: CircularProgressIndicator())
          else
            MapLibreMap(
              styleString: _styleString!,
              onMapCreated: (controller) {
                mapController = controller;
                controller.onFeatureTapped.add(_onFeatureTapped);
                setState(() {});
              },
              onStyleLoadedCallback: _onStyleLoadedCallback,
              onCameraIdle: _onCameraIdle,
              onMapClick: (_, coordinates) => _addPoint(coordinates),
              initialCameraPosition: CameraPosition(
                target: _initialTarget,
                zoom: _initialZoom,
              ),
              trackCameraPosition: true,
              compassEnabled: false,
              onCameraMove: (cameraPosition) {
                ref
                    .read(mapBearingProvider.notifier)
                    .update(cameraPosition.bearing);
              },
              tiltGesturesEnabled: false,
              myLocationEnabled: _locationEnabled,
              onUserLocationUpdated: _onUserLocationUpdated,
            ),
          Positioned(
            top: 12,
            left: 16,
            right: 72,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(30),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Text(
                    t.alarmsFitaAddPointHint(_points.length),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Colors.black87,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 12,
            right: 16,
            child: CompassScalePanel(
              showScale: false,
              onTapCompass: () =>
                  mapController?.animateCamera(CameraUpdate.bearingTo(0)),
            ),
          ),
          if (_selectedPointId != null)
            Positioned(
              top: 68,
              right: 20,
              child: FloatingActionButton.small(
                heroTag: 'remove-selected-fita',
                onPressed: _removeSelectedPoint,
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white,
                tooltip: t.alarmsFitaRemoveSelected,
                child: const Icon(Icons.delete),
              ),
            ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(30),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(t.alarmsFitaLabel)),
                        Text(
                          '${_meters.toInt()} m',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        IconButton(
                          onPressed: _meters > 10
                              ? () => _setMeters((_meters - 10).clamp(10, 500))
                              : null,
                          icon: const Icon(Icons.remove),
                          color: AppColors.primary,
                        ),
                        Expanded(
                          child: Slider(
                            value: _meters,
                            min: 10,
                            max: 500,
                            divisions: 49,
                            activeColor: AppColors.primary,
                            onChanged: _setMeters,
                          ),
                        ),
                        IconButton(
                          onPressed: _meters < 500
                              ? () => _setMeters((_meters + 10).clamp(10, 500))
                              : null,
                          icon: const Icon(Icons.add),
                          color: AppColors.primary,
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.close),
                            label: Text(t.selectFitaMapCancel),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.grey.shade600,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: mapController == null
                                ? null
                                : _savePoints,
                            icon: const Icon(Icons.check),
                            label: Text(
                              MaterialLocalizations.of(context).saveButtonLabel,
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _onStyleLoadedCallback() async {
    final controller = mapController;
    if (controller == null) return;
    _styleReady = false;
    final pending = _pendingOfflineStyle;
    if (pending != null) {
      _pendingOfflineStyle = null;
      await controller.setStyle(pending);
      return;
    }
    try {
      final image = await rootBundle.load('assets/icon/waypoint.png');
      if (!mounted) return;
      await controller.addImage(
        'fita_alarm_icon',
        image.buffer.asUint8List(image.offsetInBytes, image.lengthInBytes),
      );
      if (!mounted) return;
      await controller.addSource(
        'fita_alarm',
        const GeojsonSourceProperties(
          data: {'type': 'FeatureCollection', 'features': []},
        ),
      );
      if (!mounted) return;
      await controller.addSource(
        'fita_alarm_radius',
        const GeojsonSourceProperties(
          data: {'type': 'FeatureCollection', 'features': []},
        ),
      );
      if (!mounted) return;
      await controller.addFillLayer(
        'fita_alarm_radius',
        'fita_alarm_radius_fill',
        const FillLayerProperties(
          fillColor: [
            'case',
            ['get', 'selected'],
            '#EF6C00',
            ['get', 'reached'],
            '#2E7D32',
            '#1565C0',
          ],
          fillOpacity: [
            'case',
            ['get', 'selected'],
            0.3,
            ['get', 'reached'],
            0.2,
            0.16,
          ],
        ),
      );
      if (!mounted) return;
      await controller.addLineLayer(
        'fita_alarm_radius',
        'fita_alarm_radius_outline',
        const LineLayerProperties(
          lineColor: [
            'case',
            ['get', 'selected'],
            '#EF6C00',
            ['get', 'reached'],
            '#2E7D32',
            '#1565C0',
          ],
          lineWidth: [
            'case',
            ['get', 'selected'],
            3,
            2,
          ],
        ),
      );
      if (!mounted) return;
      await controller.addLayer(
        'fita_alarm',
        'fita_alarm_marker',
        const SymbolLayerProperties(
          iconImage: 'fita_alarm_icon',
          iconSize: [
            'case',
            ['get', 'selected'],
            0.4,
            0.3,
          ],
          iconAnchor: 'bottom',
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
          textField: [
            'concat',
            [
              'to-string',
              ['get', 'meters'],
            ],
            ' m',
          ],
          textSize: 13,
          textOffset: [0, -2.6],
          textColor: [
            'case',
            ['get', 'selected'],
            '#EF6C00',
            '#1565C0',
          ],
          textHaloColor: '#FFFFFF',
          textHaloWidth: 1.5,
        ),
      );
      if (!mounted) return;
      _styleReady = true;
      await _updateFitaMapFeatures();
    } on PlatformException catch (error) {
      debugPrint('Error creating fita alarm marker: $error');
    }
  }

  Future<void> _updateFitaMapFeatures() async {
    final controller = mapController;
    if (controller == null || !_styleReady) return;
    try {
      await controller.setGeoJsonSource(
        'fita_alarm',
        _buildPointFeatureCollection(),
      );
      await controller.setGeoJsonSource(
        'fita_alarm_radius',
        _buildRadiusFeatureCollection(),
      );
    } on PlatformException catch (error) {
      debugPrint('Error updating fita alarm map features: $error');
    }
  }

  void _setMeters(double meters) {
    setState(() {
      _meters = meters;
      final selectedIndex = _points.indexWhere(
        (point) => point.id == _selectedPointId,
      );
      if (selectedIndex >= 0) {
        _points[selectedIndex] = _points[selectedIndex].copyWith(
          meters: meters,
        );
      }
    });
    _updateFitaMapFeatures();
  }

  Map<String, dynamic> _buildPointFeatureCollection() {
    return {
      'type': 'FeatureCollection',
      'features': [
        for (final point in _points)
          {
            'type': 'Feature',
            'properties': {
              'point_id': point.id,
              'meters': point.meters.round(),
              'selected': point.id == _selectedPointId,
              'reached': point.reached,
            },
            'geometry': {
              'type': 'Point',
              'coordinates': [point.longitude, point.latitude],
            },
          },
      ],
    };
  }

  Map<String, dynamic> _buildRadiusFeatureCollection() {
    return {
      'type': 'FeatureCollection',
      'features': [
        for (final point in _points)
          {
            'type': 'Feature',
            'properties': {
              'point_id': point.id,
              'selected': point.id == _selectedPointId,
              'reached': point.reached,
            },
            'geometry': {
              'type': 'Polygon',
              'coordinates': [
                _buildRadiusCoordinates(point.toLatLng(), point.meters),
              ],
            },
          },
      ],
    };
  }

  List<List<double>> _buildRadiusCoordinates(
    LatLng point,
    double radiusMeters,
  ) {
    final latitude = point.latitude * math.pi / 180;
    final longitude = point.longitude * math.pi / 180;
    final angularDistance = radiusMeters / _earthRadiusMeters;
    final coordinates = <List<double>>[];

    for (var i = 0; i <= _circleSegments; i++) {
      final bearing = 2 * math.pi * i / _circleSegments;
      final destinationLatitude = math.asin(
        math.sin(latitude) * math.cos(angularDistance) +
            math.cos(latitude) * math.sin(angularDistance) * math.cos(bearing),
      );
      final destinationLongitude =
          longitude +
          math.atan2(
            math.sin(bearing) * math.sin(angularDistance) * math.cos(latitude),
            math.cos(angularDistance) -
                math.sin(latitude) * math.sin(destinationLatitude),
          );
      coordinates.add([
        destinationLongitude * 180 / math.pi,
        destinationLatitude * 180 / math.pi,
      ]);
    }

    return coordinates;
  }

  Future<void> _onFeatureTapped(
    math.Point<double> point,
    LatLng coordinates,
    String featureId,
    String layerId,
    Annotation? annotation,
  ) async {
    if (layerId != 'fita_alarm_marker' || !_styleReady) return;
    try {
      final features = await mapController?.queryRenderedFeatures(point, const [
        'fita_alarm_marker',
      ], null);
      if (features == null || features.isEmpty) return;
      final feature = features.first;
      if (feature is! Map) return;
      final properties = feature['properties'];
      if (properties is! Map) return;
      final id = properties['point_id']?.toString();
      if (id != null) _selectPoint(id);
    } on PlatformException catch (error) {
      debugPrint('Error selecting fita alarm point: $error');
    }
  }

  void _selectPoint(String id) {
    final index = _points.indexWhere((point) => point.id == id);
    if (index < 0) return;
    final point = _points[index];
    setState(() {
      _selectedPointId = point.id;
      _meters = point.meters.clamp(10, 500);
    });
    _updateFitaMapFeatures();
  }

  void _addPoint(LatLng coordinates) {
    final id = '${DateTime.now().microsecondsSinceEpoch}-${_nextPointId++}';
    setState(() {
      _points = [
        ..._points,
        FitaAlarmPoint(
          id: id,
          latitude: coordinates.latitude,
          longitude: coordinates.longitude,
          meters: _meters,
        ),
      ];
      _selectedPointId = id;
    });
    _updateFitaMapFeatures();
  }

  void _removeSelectedPoint() {
    final id = _selectedPointId;
    if (id == null) return;
    setState(() {
      _points = _points.where((point) => point.id != id).toList();
      _selectedPointId = null;
    });
    _updateFitaMapFeatures();
  }

  void _clearAllPoints() {
    setState(() {
      _points = [];
      _selectedPointId = null;
    });
    _updateFitaMapFeatures();
  }

  Future<void> _onUserLocationUpdated(UserLocation location) async {
    final controller = mapController;
    if (_centeredOnLocation || controller == null) {
      return;
    }
    _centeredOnLocation = true;
    try {
      await controller.animateCamera(CameraUpdate.newLatLng(location.position));
    } on PlatformException catch (error) {
      _centeredOnLocation = false;
      debugPrint('Error centering map on current location: $error');
    }
  }

  void _onCameraIdle() {
    final position = mapController?.cameraPosition;
    if (position != null && mounted) {
      _saveZoom(position.zoom);
    }
  }

  void _saveZoom(double zoom) {
    final preferences = _preferences;
    if (preferences == null) return;
    final previousSave = _pendingZoomSave ?? Future<void>.value();
    final save = previousSave.then((_) async {
      try {
        if (!await preferences.setDouble(_zoomKey, zoom)) {
          throw Exception('SharedPreferences rejected the fita map zoom');
        }
      } on Exception catch (error) {
        debugPrint('Error saving fita map zoom: $error');
      }
    });
    _pendingZoomSave = save;
    save.whenComplete(() {
      if (identical(_pendingZoomSave, save)) _pendingZoomSave = null;
    });
  }

  void _savePoints() {
    Navigator.of(
      context,
    ).pop<List<FitaAlarmPoint>>(List<FitaAlarmPoint>.unmodifiable(_points));
  }
}
