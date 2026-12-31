#version 460 core
#include <flutter/runtime_effect.glsl>
// La Terre en fond d'écran (thème sombre) : surtout la face nuit, un mince
// croissant éclairé, et un fondu vers le contenu. Une seule sphère calculée
// par pixel, sans maillage.
precision highp float;

uniform vec2 uSize;
uniform float uPx;    // un pixel, en unités du carré (-1 à 1)
uniform vec3 uAxisX;  // axes de la Terre, vus par la caméra
uniform vec3 uAxisY;
uniform vec3 uAxisZ;
uniform vec3 uSun;    // direction du soleil, vue par la caméra
uniform sampler2D uDay;
uniform sampler2D uNight; // moitié haute : les villes

out vec4 fragColor;

const float PI = 3.14159265;
const float R = 0.8;
const vec2 FADE_AT = vec2(0.3, -0.3);

void main() {
  vec2 pos = FlutterFragCoord().xy;
  vec2 p = pos / uSize * 2.0 - 1.0;
  p.y = -p.y;
  float r = length(p);

  float a = 0.0;
  vec3 col = vec3(0.0);
  if (r < R + uPx) {
    vec3 n = normalize(vec3(p, sqrt(max(R * R - r * r, 0.0))));
    vec3 e = vec3(dot(uAxisX, n), dot(uAxisY, n), dot(uAxisZ, n));
    vec2 uv = vec2(fract(0.5 + atan(e.x, e.z) / (2.0 * PI)),
                   0.5 - asin(clamp(e.y, -1.0, 1.0)) / PI);
    vec3 tex = texture(uDay, uv).rgb;
    float city = texture(uNight, vec2(uv.x, clamp(uv.y, 0.002, 0.996) * 0.5)).r;

    float ndl = dot(n, uSun);
    float lit = smoothstep(-0.10, 0.28, ndl);
    float grey = dot(tex, vec3(0.299, 0.587, 0.114));
    vec3 day = mix(vec3(grey), tex, 0.8) * (0.24 + 0.9 * max(ndl, 0.0));
    vec3 night = tex * 0.06 + vec3(0.006, 0.009, 0.02)
        + vec3(1.0, 0.70, 0.36) * pow(city, 1.25) * 1.35;
    col = mix(night, day, lit);
    float dusk = ndl / 0.09;
    col += vec3(0.85, 0.45, 0.22) * exp(-dusk * dusk) * 0.035;
    col += vec3(0.34, 0.56, 1.0) * pow(1.0 - n.z, 2.6)
        * (0.14 + 0.8 * smoothstep(-0.35, 0.65, ndl));
    a = 1.0 - smoothstep(R - uPx, R + uPx, r);
  }

  // Halo, plus fort côté soleil.
  float outside = max(r - R, 0.0);
  float side = 0.25 + 0.75 * smoothstep(-0.5, 0.85,
      dot(p / max(r, 1e-4), normalize(uSun.xy + 1e-4)));
  float halo = exp(-outside * 14.0) * side * 0.55 * step(R - uPx, r);
  vec3 rgb = col * a + vec3(0.3, 0.5, 1.0) * halo * (1.0 - a);
  float alpha = max(a, halo);
  // Jamais assez vif pour gêner un texte posé dessus.
  rgb *= min(1.0, 0.38 / max(max(rgb.r, max(rgb.g, rgb.b)), 1e-4));

  // Pleinement visible vers le coin, effacé vers le contenu.
  float melt = 1.0 - smoothstep(0.7, 1.5, distance(p, FADE_AT));
  // Rien ne doit s'arrêter net au bord du carré.
  melt *= 1.0 - smoothstep(0.94, 1.0, max(abs(p.x), abs(p.y)));
  rgb *= melt;
  alpha *= melt;

  // Tramage : pas de bandes dans les dégradés sombres.
  float dither = fract(52.9829189 * fract(dot(pos, vec2(0.06711056, 0.00583715)))) - 0.5;
  rgb = max(rgb + dither * 1.5 / 255.0 * step(0.004, alpha), 0.0);
  fragColor = vec4(min(rgb, 1.0), clamp(max(alpha, max(rgb.r, max(rgb.g, rgb.b))), 0.0, 1.0));
}
