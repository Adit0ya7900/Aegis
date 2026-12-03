import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';

class LocationResult {
  final double latitude;
  final double longitude;
  final bool isManual;
  const LocationResult(this.latitude, this.longitude, {this.isManual = false});
}

class LocationService {
  LocationResult? _manualOverride;

  bool get hasManualOverride => _manualOverride != null;

  void setManualLocation(double latitude, double longitude) {
    _manualOverride = LocationResult(latitude, longitude, isManual: true);
  }

  void clearManualLocation() {
    _manualOverride = null;
  }

  Future<LocationResult> getCurrentGpsLocation({bool forceDeviceGps = false}) async {
    if (!forceDeviceGps && _manualOverride != null) {
      return _manualOverride!;
    }

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('GPS / Location services are disabled on your device.');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('Location permission is needed to find help within 5 km.');
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw Exception(
        'Location permission is permanently denied. Enable it in device Settings.',
      );
    }

    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      _manualOverride = null;
      return LocationResult(pos.latitude, pos.longitude);
    } catch (err) {
      if (!kIsWeb) {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) {
          return LocationResult(last.latitude, last.longitude);
        }
      }
      rethrow;
    }
  }
}
