import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

/// Controller for the map screen state management.
///
/// Manages:
/// - Visible map region (center + zoom)
/// - Selected project for filtering layers
/// - Layer visibility toggles
/// - Map interaction state
class MapStateController extends ChangeNotifier {
  MapStateController({
    LatLng? initialCenter,
    double initialZoom = 13.0,
  })  : _center =
            initialCenter ?? const LatLng(28.1825, 30.7500), // Minya, Egypt
        _zoom = initialZoom.clamp(_minZoom, _maxZoom);

  static const double _minZoom = 2.0;
  static const double _maxZoom = 19.0;

  LatLng _center;
  double _zoom;
  String? _selectedProjectId;
  final Set<String> _visibleLayers = {'roads', 'basins', 'stations'};
  bool _isLoading = false;
  String? _errorMessage;

  /// Current map center coordinate.
  LatLng get center => _center;

  /// Current zoom level (clamped to [_minZoom, _maxZoom]).
  double get zoom => _zoom;

  /// Minimum allowed zoom level.
  double get minZoom => _minZoom;

  /// Maximum allowed zoom level.
  double get maxZoom => _maxZoom;

  /// Currently selected project ID for filtering geometries.
  String? get selectedProjectId => _selectedProjectId;

  /// Set of visible layer IDs.
  Set<String> get visibleLayers => Set.unmodifiable(_visibleLayers);

  /// Whether a map operation is in progress.
  bool get isLoading => _isLoading;

  /// Error message if last operation failed.
  String? get errorMessage => _errorMessage;

  /// Updates the map center and notifies listeners.
  void setCenter(LatLng center) {
    if (_center != center) {
      _center = center;
      notifyListeners();
    }
  }

  /// Updates the zoom level (clamped) and notifies listeners.
  void setZoom(double zoom) {
    final clamped = zoom.clamp(_minZoom, _maxZoom);
    if (_zoom != clamped) {
      _zoom = clamped;
      notifyListeners();
    }
  }

  /// Updates both center and zoom atomically.
  void setView({LatLng? center, double? zoom}) {
    var changed = false;
    if (center != null && _center != center) {
      _center = center;
      changed = true;
    }
    if (zoom != null) {
      final clamped = zoom.clamp(_minZoom, _maxZoom);
      if (_zoom != clamped) {
        _zoom = clamped;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  /// Sets the selected project for layer filtering.
  void setSelectedProject(String? projectId) {
    if (_selectedProjectId != projectId) {
      _selectedProjectId = projectId;
      notifyListeners();
    }
  }

  /// Toggles visibility of a layer.
  void toggleLayer(String layerId) {
    if (_visibleLayers.contains(layerId)) {
      _visibleLayers.remove(layerId);
    } else {
      _visibleLayers.add(layerId);
    }
    notifyListeners();
  }

  /// Sets visibility of a layer explicitly.
  void setLayerVisible(String layerId, bool visible) {
    final changed =
        visible ? _visibleLayers.add(layerId) : _visibleLayers.remove(layerId);
    if (changed) notifyListeners();
  }

  /// Sets loading state.
  void setLoading(bool loading) {
    if (_isLoading != loading) {
      _isLoading = loading;
      notifyListeners();
    }
  }

  /// Sets error message.
  void setError(String? message) {
    if (_errorMessage != message) {
      _errorMessage = message;
      notifyListeners();
    }
  }

  /// Clears error message.
  void clearError() => setError(null);

  /// Fits the map to show the given bounds.
  ///
  /// Uses [LatLngBounds] from latlong2 if available, otherwise uses
  /// a simple center/zoom approach.
  void fitBounds(dynamic bounds, {double padding = 50.0}) {
    // flutter_map will handle the actual fitting via MapController
    // This is a placeholder for the logic; actual fitting is done via
    // the flutter_map MapController.fitCamera() method.
    notifyListeners();
  }
}
