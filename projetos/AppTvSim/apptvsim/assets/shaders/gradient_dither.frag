#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;

out vec4 fragColor;

// Hash pseudo-aleatório de 2D → 1D (Vlachos 2016 / triangle dithering)
float hash(vec2 p) {
  return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void main() {
  vec2 fragCoord = FlutterFragCoord().xy;
  vec2 uv = fragCoord / uSize;

  // Gradiente diagonal: verde escuro (bottom-right) → preto (top-left)
  // Em Flutter uv.y=0 é o TOPO. Para t=0 em (1,1) e t=1 em (0,0):
  // t = 1 - (uv.x + uv.y) / 2
  float t = 1.0 - (uv.x + uv.y) * 0.5;

  // Stop em 0.58: verde cobre os primeiros 58% da diagonal
  float blend = clamp(t / 0.58, 0.0, 1.0);

  // Cor inicial: #073605 = (7, 54, 5) / 255
  vec3 startColor = vec3(7.0 / 255.0, 54.0 / 255.0, 5.0 / 255.0);
  vec3 color      = mix(startColor, vec3(0.0), blend);

  // --- Dithering triangular (triangle-distributed noise) ---
  // Distribui ±0.5/255 de ruído em cada canal, eliminando as bandas de 8-bit.
  // Usa dois hashes com offset para distribuição triangular (melhor que uniforme).
  float r1 = hash(fragCoord);
  float r2 = hash(fragCoord + vec2(0.5));
  // Ruído triangular: soma dois uniformes → distribui em torno de 0
  float dither = (r1 + r2 - 1.0) / 255.0;

  color = clamp(color + dither, 0.0, 1.0);

  fragColor = vec4(color, 1.0);
}
