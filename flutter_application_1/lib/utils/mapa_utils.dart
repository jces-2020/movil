import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Posición de cámara fija (sin animateCamera) centrada entre dos puntos,
/// con un zoom aproximado según qué tan separados están.
CameraPosition cameraParaRuta(LatLng a, LatLng b) {
  final centro = LatLng(
    (a.latitude + b.latitude) / 2,
    (a.longitude + b.longitude) / 2,
  );
  final deltaLat = (a.latitude - b.latitude).abs();
  final deltaLng = (a.longitude - b.longitude).abs();
  final maxDelta = deltaLat > deltaLng ? deltaLat : deltaLng;

  double zoom;
  if (maxDelta < 0.005) {
    zoom = 15;
  } else if (maxDelta < 0.01) {
    zoom = 14;
  } else if (maxDelta < 0.02) {
    zoom = 13;
  } else if (maxDelta < 0.05) {
    zoom = 12;
  } else if (maxDelta < 0.1) {
    zoom = 11;
  } else {
    zoom = 10;
  }

  return CameraPosition(target: centro, zoom: zoom);
}
