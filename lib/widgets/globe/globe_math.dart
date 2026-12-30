import 'dart:math' as math;

import 'country_points.dart';

/// Un point de la Terre, en degrés.
typedef EarthPoint = ({double lat, double lon});

/// Position d'un pays (code ISO), ou null s'il est inconnu.
EarthPoint? countryPoint(String? code) {
  final p = countryPoints[code?.toUpperCase()];
  return p == null ? null : (lat: p.$1, lon: p.$2);
}

/// Centre d'un continent (voir utils/regions.dart).
EarthPoint? regionPoint(String? region) => switch (region) {
      'AF' => (lat: 3, lon: 20),
      'AS' => (lat: 32, lon: 92),
      'EU' => (lat: 50, lon: 14),
      'NA' => (lat: 40, lon: -98),
      'SA' => (lat: -16, lon: -60),
      'OC' => (lat: -24, lon: 138),
      _ => null,
    };

const double _rad = math.pi / 180;

/// Le point du globe où le soleil est au zénith à cet instant.
EarthPoint sunPoint(DateTime at) {
  final t = at.toUtc();
  final day = t.difference(DateTime.utc(t.year)).inHours / 24;
  final hours = t.hour + t.minute / 60 + t.second / 3600;
  return (
    lat: -23.44 * math.cos(2 * math.pi / 365 * (day + 10)),
    lon: (12 - hours) * 15,
  );
}

/// Écart de longitude le plus court, entre -180 et 180.
double shortLon(double d) => (d + 540) % 360 - 180;

/// Regard porté sur le globe : le point au centre de l'image.
class GlobeView {
  final double lat, lon;
  const GlobeView(this.lat, this.lon);

  /// Position vue par la caméra, rayon 1 : x à droite, y en haut, z vers
  /// nous (négatif : derrière la Terre). [height] : distance au centre.
  (double, double, double) project(EarthPoint p, [double height = 1]) {
    final la = p.lat * _rad, lo = (p.lon - lon) * _rad, c = lat * _rad;
    final x = math.cos(la) * math.sin(lo);
    final y = math.sin(la), z = math.cos(la) * math.cos(lo);
    return (
      x * height,
      (y * math.cos(c) - z * math.sin(c)) * height,
      (y * math.sin(c) + z * math.cos(c)) * height,
    );
  }
}

/// Points du plus court chemin de [a] à [b], avec leur hauteur : la courbe
/// s'élève d'autant plus que les deux points sont loin.
List<(EarthPoint, double)> flightPath(EarthPoint a, EarthPoint b, {int steps = 26}) {
  List<double> v(EarthPoint p) => [
        math.cos(p.lat * _rad) * math.cos(p.lon * _rad),
        math.cos(p.lat * _rad) * math.sin(p.lon * _rad),
        math.sin(p.lat * _rad),
      ];
  final u = v(a), w = v(b);
  final dot = (u[0] * w[0] + u[1] * w[1] + u[2] * w[2]).clamp(-1.0, 1.0);
  final angle = math.acos(dot);
  // Même endroit, ou points opposés : aucun chemin unique à dessiner.
  if (angle < 0.01 || angle > 3.12) return const [];
  final lift = 0.05 + 0.13 * angle;
  return [
    for (var i = 0; i <= steps; i++)
      () {
        final t = i / steps;
        final p = math.sin((1 - t) * angle) / math.sin(angle);
        final q = math.sin(t * angle) / math.sin(angle);
        final x = p * u[0] + q * w[0], y = p * u[1] + q * w[1];
        final z = p * u[2] + q * w[2];
        return (
          (
            lat: math.asin(z.clamp(-1.0, 1.0)) / _rad,
            lon: math.atan2(y, x) / _rad
          ),
          1 + lift * math.sin(math.pi * t)
        );
      }(),
  ];
}
