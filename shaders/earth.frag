#version 460 core
#include <flutter/runtime_effect.glsl>
// La Terre vue de l'espace : jour et nuit réels, villes allumées, nuages,
// reflet du soleil sur l'océan et halo de l'atmosphère.
precision highp float;

uniform vec2 uSize;
uniform vec2 uCenter;
uniform float uRadius;
uniform vec2 uLook;   // longitude et latitude au centre, en radians
uniform vec3 uSun;    // direction du soleil, vue par la caméra
uniform float uDrift; // avancée des nuages, en tours
uniform float uDark;  // 1 : thème sombre
uniform sampler2D uDay;
uniform sampler2D uNight; // en haut les villes, en bas les nuages

out vec4 fragColor;

const float PI = 3.14159265;

void main() {
  vec2 pos = FlutterFragCoord().xy;
  vec2 q = (pos - uCenter) / uRadius;
  q.y = -q.y;
  float r2 = dot(q, q);
  float r = sqrt(r2);
  float px = 1.0 / uRadius;

  // Tout s'efface en douceur vers les bords du cadre.
  float edge = smoothstep(0.0, 26.0, min(min(pos.y, uSize.y - pos.y), min(pos.x, uSize.x - pos.x) + 18.0));

  // Halo : plus vif du côté du soleil.
  float side = 0.5 + 0.5 * dot(r > 0.0 ? q / r : q, uSun.xy);
  float halo = exp(-max(r - 1.0, 0.0) * 13.0) * (0.30 + 0.55 * side) * mix(0.75, 1.0, uDark);
  halo *= 1.0 - smoothstep(1.16, 1.27, r);
  vec4 air = vec4(vec3(0.36, 0.62, 1.0) * halo, halo * mix(0.9, 0.55, uDark));

  vec4 ball = vec4(0.0);
  float cover = 1.0 - smoothstep(1.0 - 1.5 * px, 1.0 + 0.5 * px, r);
  if (cover > 0.0) {
    vec3 n = vec3(q, sqrt(max(1.0 - r2, 0.0)));
    float cl = cos(uLook.y), sl = sin(uLook.y);
    float wy = n.y * cl + n.z * sl;
    float wz = n.z * cl - n.y * sl;
    vec2 uv = vec2(fract((atan(n.x, wz) + uLook.x) / (2.0 * PI) + 0.5),
                   0.5 - asin(clamp(wy, -1.0, 1.0)) / PI);

    float light = dot(n, uSun);
    float day = smoothstep(-0.16, 0.22, light);
    vec3 tex = texture(uDay, uv).rgb;
    float sea = smoothstep(0.03, 0.12, tex.b - tex.r);

    vec2 cuv = vec2(fract(uv.x + uDrift), clamp(uv.y, 0.002, 0.998) * 0.5 + 0.5);
    float cloud = texture(uNight, cuv).r;
    float shade = texture(uNight, vec2(fract(cuv.x - uSun.x * 0.004), clamp(cuv.y + uSun.y * 0.004, 0.501, 0.999))).r;
    float city = texture(uNight, vec2(uv.x, clamp(uv.y, 0.002, 0.996) * 0.5)).r;

    // Jour
    vec3 ground = pow(tex, vec3(0.74)) * 1.12;
    ground = mix(ground, ground * vec3(0.82, 1.02, 1.16) + vec3(0.0, 0.035, 0.085), sea);
    ground *= 1.0 - 0.38 * shade;
    vec3 half_ = normalize(uSun + vec3(0.0, 0.0, 1.0));
    float glint = pow(max(dot(n, half_), 0.0), 42.0) * sea * (1.0 - cloud);
    vec3 lit = mix(ground, vec3(1.0), cloud * 0.88) * (0.42 + 0.72 * max(light, 0.0));
    lit += vec3(1.0, 0.86, 0.66) * glint * 0.55;

    // Nuit : clair de lune et villes
    float lum = dot(tex, vec3(0.3, 0.55, 0.15));
    vec3 moon = vec3(0.035, 0.055, 0.125) + vec3(0.20, 0.29, 0.50) * pow(lum, 0.8) * 0.85;
    moon = mix(moon, vec3(0.20, 0.25, 0.38), cloud * 0.42);
    vec3 dim = moon + vec3(1.0, 0.72, 0.36) * city * (1.0 - 0.55 * cloud) * 1.15;

    vec3 c = mix(dim, lit, day);
    // Lueur chaude au lever et au coucher du soleil.
    c += vec3(0.95, 0.42, 0.16) * exp(-pow((light - 0.02) * 9.0, 2.0)) * 0.13;
    // L'air s'épaissit vers le bord.
    float rim = pow(1.0 - n.z, 3.0);
    c = mix(c, vec3(0.42, 0.68, 1.0), rim * (0.28 + 0.52 * day));
    ball = vec4(clamp(c, 0.0, 1.0), 1.0) * cover;
  }
  fragColor = (ball + air * (1.0 - ball.a)) * edge;
}
