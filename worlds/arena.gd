class_name Arena
extends Node3D
## Construye un mundo completo a partir de un WorldData, con la identidad
## «constelación astral» del juego:
## - cielo cósmico propio (degradado, estrellas, nebulosa y sol) por shader;
## - suelo con sombreado toon, variación a dos escalas y el círculo rúnico de la arena;
## - rocas destructibles talladas (agujas con cristales, peñascos, pilares de templo);
## - montañas en dos anillos con cumbres claras, astros con atmósfera, islas flotantes;
## - motas de energía que flotan alrededor de la cámara.
## Todo está pensado para GPUs integradas: pocas texturas, sin luces extra.

const GROUND_SIZE := 700.0
const PLAY_RADIUS := 115.0
const SAFE_CENTER := 20.0
const RING_RADIUS := 26.0
## La cordillera empieza fuera del área de juego (los luchadores no pasan de 120 m).
const TERRAIN_START := 140.0
const TERRAIN_END := 560.0
## Profundidad del acantilado en los mundos-meseta (cloud_sea).
const CLIFF_DEPTH := 75.0

const SKY_SHADER := """
shader_type sky;
uniform vec3 top_color : source_color;
uniform vec3 horizon_color : source_color;
uniform vec3 ground_color : source_color;
uniform vec3 sun_color : source_color;
uniform vec3 nebula_a : source_color;
uniform vec3 nebula_b : source_color;
uniform float star_amount = 0.5;
uniform float nebula_amount = 0.35;
uniform float cloud_amount = 0.6;
uniform float cloud_drift = 1.0;
uniform float aurora_amount = 0.0;
uniform vec3 aurora_color_a : source_color;
uniform vec3 aurora_color_b : source_color;
// Modo ligero (teléfonos): menos capas de ruido, sin cirros ni estrellas fugaces.
uniform bool lite = false;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	int octaves = lite ? 3 : 4;
	for (int i = 0; i < octaves; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

// Capa de nubes (cúmulos cerca del horizonte y cirros altos), iluminada por el sol.
// Devuelve color y cobertura.
vec4 clouds(vec3 d, vec3 sdir, bool has_sun) {
	float h = d.y;
	if (h < -0.01 || cloud_amount <= 0.0) {
		return vec4(0.0);
	}
	vec2 sd2 = normalize(sdir.xz + vec2(0.0001, 0.0));
	float sunward = has_sun ? pow(max(dot(normalize(d.xz + vec2(0.0001, 0.0)), sd2), 0.0), 3.0) : 0.0;
	vec3 shade = mix(horizon_color, top_color, 0.5) * 0.7;
	vec3 lit = mix(horizon_color, vec3(1.0), 0.55) + sun_color * 0.22;
	vec2 drift = vec2(TIME * 0.004, TIME * 0.0013) * cloud_drift;

	// Cúmulos (solo cerca del horizonte): plano proyectado; la diferencia con una muestra
	// desplazada hacia el sol hace de autosombra. El ruido caro solo se calcula donde
	// puede haber nube (optimización: el resto del cielo se lo salta).
	vec3 col = shade;
	float cover = 0.0;
	if (h < 0.55) {
		vec2 cp = d.xz / (max(h, 0.0) + 0.09) + drift;
		float c = fbm(vec3(cp * 0.85, 0.5));
		float lo = 0.6 - cloud_amount * 0.2;
		cover = smoothstep(lo, lo + 0.14, c);
		cover *= smoothstep(-0.01, 0.035, h) * (1.0 - smoothstep(0.22, 0.55, h));
		if (cover > 0.002) {
			float c2 = lite ? c - 0.02 : fbm(vec3(cp * 0.85 + sd2 * 0.18, 0.5));
			float light = clamp((c - c2) * 5.0 + 0.55, 0.0, 1.0);
			col = mix(shade, lit, light);
			float edge = smoothstep(0.0, 0.35, cover) * (1.0 - smoothstep(0.35, 0.9, cover));
			col += sun_color * edge * sunward * 0.8;  // borde plateado a contraluz
			col = mix(col, horizon_color * 1.05, exp(-max(h, 0.0) * 16.0) * 0.55);  // bruma lejana
		}
		cover *= clamp(cloud_amount * 1.4, 0.0, 1.0);
	}

	// Cirros: vetas finas y estiradas en lo alto, con deriva más rápida.
	float wisp = 0.0;
	if (!lite && h > 0.08 && h < 0.95) {
		vec2 hp = d.xz / (h + 0.3) + drift * 2.3;
		float w = fbm(vec3(hp.x * 0.7, hp.y * 2.6, 7.0));
		wisp = smoothstep(0.55, 0.78, w) * smoothstep(0.08, 0.3, h) * (1.0 - smoothstep(0.65, 0.95, h)) * cloud_amount * 0.4;
		col = mix(col, lit + sun_color * sunward * 0.2, wisp / max(cover + wisp, 0.001));
	}
	return vec4(col, clamp(cover + wisp, 0.0, 1.0));
}
void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 sdir = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, 1.0, 0.0);
	float up = smoothstep(0.0, 0.35, h);
	// Degradado atmosférico: cenit profundo, horizonte claro y una franja de bruma.
	vec3 col = mix(horizon_color, top_color, pow(clamp(h, 0.0, 1.0), 0.5));
	col = mix(col, ground_color, smoothstep(0.0, -0.18, h));
	col = mix(col, horizon_color * 1.1, exp(-abs(h) * 20.0) * 0.5);
	if (LIGHT0_ENABLED) {
		float s = max(dot(d, sdir), 0.0);
		// Dispersión: halo amplio teñido por el sol, más fuerte cerca del horizonte.
		float low = 1.0 - clamp(h * 2.0, 0.0, 1.0);
		col += sun_color * (pow(s, 5.0) * (0.12 + 0.2 * low) + pow(s, 48.0) * 0.5 + pow(s, 900.0) * 3.0);
		// Disco solar.
		col = mix(col, sun_color * 7.0, smoothstep(0.99955, 0.9998, s));
	}
	if (!AT_CUBEMAP_PASS && up > 0.0) {
		// Nebulosa: dos tonos mezclados por ruido, en una franja diagonal del cielo
		// (el ruido solo se calcula dentro de la franja).
		float band = exp(-pow(dot(d, normalize(vec3(0.35, 0.55, 0.75))) * 2.4, 2.0));
		if (band * nebula_amount > 0.02) {
			vec3 q = d * 2.6;
			float n = noise(q) * 0.55 + noise(q * 2.1 + 3.0) * 0.3 + noise(q * 4.3 + 7.0) * 0.15;
			float neb = smoothstep(0.42, 0.85, n) * band * up;
			col += mix(nebula_a, nebula_b, noise(q * 1.7 + 11.0)) * neb * nebula_amount;
		}
		// Estrellas: una por celda, con brillo y tamaño variables.
		vec3 p = d * 260.0;
		vec3 cell = floor(p);
		float r = hash(cell);
		if (r > 0.965) {
			vec3 center = cell + 0.5 + (vec3(hash(cell + 1.7), hash(cell + 4.1), hash(cell + 8.3)) - 0.5) * 0.6;
			float dist = length(p - center);
			float star = smoothstep(0.26, 0.0, dist) * (0.4 + 0.6 * hash(cell + 2.9));
			col += mix(vec3(0.75, 0.85, 1.0), vec3(1.0, 0.9, 0.7), hash(cell + 5.5)) * star * star_amount * 2.2 * up;
		}
		// Estrellas fugaces: una cabeza brillante con estela, cruzando en diagonal.
		if (star_amount > 0.25 && !lite) {
			float az = atan(d.z, d.x);
			float el = asin(clamp(d.y, -1.0, 1.0));
			for (int m = 0; m < 2; m++) {
				float sd = float(m) * 17.37;
				float cyc = TIME * 0.22 + sd;
				float k = floor(cyc);
				float life = fract(cyc);
				float baz = hash(vec3(k, sd, 1.0)) * 6.2831853;
				float decl = 1.25 - life * 1.7;  // la elevación de la cabeza va cayendo
				float daz = abs(az - baz);
				daz = min(daz, 6.2831853 - daz);
				float across = exp(-daz * daz * 90.0);
				float along = el - decl;
				float head = across * exp(-max(along, 0.0) * max(along, 0.0) * 120.0);
				float tail = across * smoothstep(-0.32, 0.0, along) * (1.0 - smoothstep(0.0, 0.03, along));
				float win = smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.6, 1.0, life));
				col += vec3(0.85, 0.92, 1.0) * (head * 1.6 + tail * 0.8) * win * star_amount * up;
			}
		}
		// Aurora: cortinas verticales onduladas, tenues, hacia un lado del cielo.
		if (aurora_amount > 0.0 && h > 0.03 && h < 0.85) {
			vec2 ad = d.xz / (h + 0.25);
			float curtain = noise(vec3(ad.x * 0.5 + TIME * 0.02, 0.0, 3.0));
			float aband = 1.0 - smoothstep(0.0, 0.6, abs(ad.y - (curtain - 0.5) * 2.2));
			if (aband > 0.0) {
				float ripple = noise(vec3(ad.x * 2.2, TIME * 0.18, 5.0));
				float vgrad = smoothstep(0.03, 0.22, h) * (1.0 - smoothstep(0.45, 0.85, h));
				float a = aband * (0.4 + ripple * 0.9) * vgrad;
				col += mix(aurora_color_a, aurora_color_b, ripple) * a * aurora_amount * up;
			}
		}
	}
	// Las nubes van encima de estrellas y nebulosa.
	vec4 c = clouds(d, sdir, LIGHT0_ENABLED);
	col = mix(col, c.rgb, c.a);
	COLOR = col;
}"""

const GROUND_SHADER := """
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
uniform vec3 color_a : source_color;
uniform vec3 color_b : source_color;
uniform vec3 accent : source_color;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 stone_color : source_color;
uniform float ring_radius = 26.0;
uniform float emblem_amount = 0.5;
uniform float ground_radius = 100000.0;
uniform float ground_gloss = 0.12;
// Cicatrices de combate: xy = posición, z = radio, w = intensidad (se borra con el tiempo).
uniform vec4 scars[12];
// Cuántas cicatrices hay en uso (el bucle no recorre las vacías).
uniform int scar_count = 0;
// Calor de cada cicatriz: rgb = color de la energía, a = brasas al rojo (se enfría).
uniform vec4 scar_heat[12];
// Onda de choque que recorre el suelo: xy = centro, z = radio actual, w = fuerza.
uniform vec4 shock = vec4(0.0);
uniform vec3 shock_color : source_color = vec3(1.0);
// Pies de los luchadores (xy, radio en w): las runas se encienden a su paso.
uniform vec4 feet[3];
uniform float rune_boost = 0.0;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash2(vec2 q) {
	return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 p = world_pos.xz;
	float r = length(p);
	if (r > ground_radius) {
		discard;
	}
	float ang = atan(p.y, p.x);
	float macro = texture(noise_tex, p * 0.0035).r;
	float detail = texture(noise_tex, p * 0.045).r;
	float fine = texture(noise_tex, p * 0.31 + 0.37).r;
	vec3 col = mix(color_b, color_a, smoothstep(0.32, 0.68, macro));
	col *= 0.8 + detail * 0.3 + (fine - 0.5) * 0.12;
	// Grietas oscuras donde el ruido fino cruza el medio.
	col *= 1.0 - (1.0 - smoothstep(0.0, 0.025, abs(fine - 0.5))) * 0.25 * smoothstep(0.4, 0.6, detail);
	// Sendas de tierra pisada que salen de la plaza hacia los cuatro puntos cardinales.
	float path_w = 2.2 + detail * 1.5;
	float path = (1.0 - smoothstep(path_w - 0.8, path_w, min(abs(p.x), abs(p.y)))) * smoothstep(ring_radius, ring_radius + 3.0, r) * (1.0 - smoothstep(60.0, 95.0, r));
	col = mix(col, mix(color_b, stone_color, 0.35) * (0.85 + fine * 0.25), path * 0.55);

	// Plaza de losas concéntricas dentro del círculo, gastada e invadida por el suelo en los bordes.
	float ring_w = 2.6;
	float ri = floor(r / ring_w);
	float segs = max(6.0, floor(ri * 6.0 + 6.0));
	float u = (ang / 6.2831853 + 0.5) * segs + ri * 0.37;
	float fr = fract(r / ring_w);
	float arc = min(fract(u), 1.0 - fract(u)) * 6.2831853 * r / segs;
	float grout = max(1.0 - smoothstep(0.02, 0.07, min(fr, 1.0 - fr) * ring_w), 1.0 - smoothstep(0.02, 0.07, arc));
	float th = hash2(vec2(ri, floor(u)));
	vec3 tile = stone_color * (0.78 + th * 0.35) * (0.88 + detail * 0.2 + (fine - 0.5) * 0.15);
	tile = mix(tile, tile * 0.45, grout);
	float plaza = 1.0 - smoothstep(ring_radius - 2.3, ring_radius - 2.0, r);
	plaza *= smoothstep(0.18, 0.32, detail + 0.25 - r / ring_radius * 0.25 + (th - 0.5) * 0.15);
	col = mix(col, tile, plaza);

	// Círculo rúnico de la arena: dos anillos y marcas, que brillan con el color del mundo.
	float ring = 1.0 - smoothstep(0.0, 0.16, abs(r - ring_radius));
	float inner = 1.0 - smoothstep(0.0, 0.07, abs(r - ring_radius + 1.6));
	float ticks = step(0.9, fract(ang * 36.0 / 6.2831853)) * (1.0 - smoothstep(0.0, 0.45, abs(r - ring_radius + 0.8)));
	float glyphs = step(0.5, fract(ang * 8.0 / 6.2831853 + 0.25)) * (1.0 - smoothstep(0.0, 0.05, abs(r - ring_radius - 1.4)));
	float rune = max(max(ring, inner * 0.8), max(ticks * 0.9, glyphs * 0.6));
	// Centro: emblema de estrella de cuatro puntas (relleno tenue y borde).
	vec2 a = abs(p);
	float sv = min(a.x * 0.14 + a.y, a.y * 0.14 + a.x);
	float edge = 1.0 - smoothstep(0.0, 0.08, abs(sv - 0.9));
	float fill = (1.0 - smoothstep(0.8, 0.9, sv)) * 0.15;
	float star = (edge * 0.9 + fill) * (1.0 - smoothstep(3.5, 6.5, r)) * emblem_amount;
	col = mix(col, col * 0.7, (1.0 - smoothstep(ring_radius - 2.0, ring_radius + 0.5, r)) * 0.15);

	// Grava: guijarros sueltos con su sombra de contacto, fuera de la plaza.
	vec2 gp = p * 1.7;
	vec2 gc = floor(gp);
	float gh = hash2(gc);
	vec2 gf = fract(gp) - 0.5 - (vec2(hash2(gc + 3.1), hash2(gc + 7.7)) - 0.5) * 0.5;
	// Solo en algunas zonas (según el ruido) para que no formen una trama regular.
	float has_pebble = step(0.8, gh) * smoothstep(0.5, 0.7, detail) * (1.0 - plaza) * (1.0 - path * 0.5);
	float psize = 0.06 + hash2(gc + 1.3) * 0.08;
	float pebble_shadow = (1.0 - smoothstep(psize, psize + 0.08, length(gf - vec2(0.04, 0.05)))) * has_pebble;
	float pebble = (1.0 - smoothstep(psize, psize + 0.05, length(gf))) * has_pebble;
	col *= 1.0 - pebble_shadow * 0.16;
	col = mix(col, mix(stone_color, color_a, 0.35) * (0.85 + gh * 0.5), pebble * 0.45);

	// Charcos / placas de hielo en las zonas bajas: más oscuros y espejados.
	float wet = smoothstep(0.58, 0.72, 1.0 - macro + (detail - 0.5) * 0.35) * ground_gloss;
	wet = max(wet, grout * plaza * ground_gloss * 0.6);
	col *= 1.0 - wet * 0.3;

	// Cicatrices del combate: cráter chamuscado, borde levantado, grietas radiales y brasas.
	float scorch = 0.0;
	float lip = 0.0;
	vec3 heat = vec3(0.0);
	for (int i = 0; i < scar_count; i++) {
		vec4 s = scars[i];
		if (s.w <= 0.001) {
			continue;
		}
		vec2 dv = p - s.xy;
		float d = length(dv) / s.z;
		if (d > 1.7) {
			continue;
		}
		float ka = fract(atan(dv.y, dv.x) * 1.1140846 + float(i) * 0.37 + (fine - 0.5) * 0.35 + d * 0.08);
		float crack = (1.0 - smoothstep(0.0, 0.05 + 0.03 * (1.0 - d), abs(ka - 0.5))) * smoothstep(0.25, 0.55, d) * (1.0 - smoothstep(0.95, 1.65, d));
		float core = 1.0 - smoothstep(0.3, 1.0, d + (detail - 0.5) * 0.35);
		scorch = max(scorch, max(core, crack * 0.85) * s.w);
		lip = max(lip, exp(-pow((d - 1.0) * 4.5, 2.0)) * s.w);
		vec4 h = scar_heat[i];
		heat += h.rgb * h.a * h.a * s.w * (core * (1.0 - smoothstep(0.0, 0.6, d)) * (0.2 + fine * 0.8) + crack * 0.4);
	}
	col *= 1.0 + lip * 0.3;
	col = mix(col, col * 0.16 + vec3(0.015), scorch * 0.88);

	// Onda de choque que recorre el suelo (transformaciones e impactos fuertes).
	float sd = length(p - shock.xy);
	float sw = exp(-pow((sd - shock.z) / 1.5, 2.0)) * shock.w;

	// Las runas despiertan bajo los pies de los luchadores y laten al cargar energía.
	float near = 0.0;
	for (int i = 0; i < 3 && rune > 0.001; i++) {  // solo cerca del círculo rúnico
		if (feet[i].w > 0.0) {
			near = max(near, 1.0 - smoothstep(1.5, 10.0, length(p - feet[i].xy)));
		}
	}
	float glow = 1.0 + near * 1.4 + rune_boost * (0.6 + 0.4 * sin(TIME * 6.0 - r * 0.45));

	ALBEDO = mix(mix(col, accent, max(rune * 0.6, star * 0.35)), shock_color, sw * 0.35);
	EMISSION = accent * (rune * 1.8 * glow + star * 0.8 * (1.0 + rune_boost)) + heat * 1.5 + shock_color * sw * 2.4;
	// Las losas de piedra pulida y las runas brillan algo más que la tierra mate;
	// así la luz y el bloom cinematográfico leen la superficie como material real.
	float gloss = plaza * (1.0 - grout) * 0.42 + rune * 0.3;
	ROUGHNESS = mix(mix(0.98, 0.6, gloss), 0.06, wet) + scorch * 0.1;
	SPECULAR = mix(mix(0.4, 0.62, gloss), 0.75, wet);
}
"""

const PLANET_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform vec3 base_color : source_color;
uniform vec3 atmosphere : source_color;
uniform vec3 sun_dir;
uniform float bands = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 lpos;

void vertex() {
	lpos = normalize(VERTEX);
}

float tri(vec3 q, vec3 w, float s) {
	return texture(noise_tex, q.yz * s + 0.3).r * w.x + texture(noise_tex, q.xz * s).r * w.y + texture(noise_tex, q.xy * s + 0.6).r * w.z;
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float lit = clamp(dot(n, -sun_dir) * 1.1 + 0.35, 0.0, 1.0);
	lit = smoothstep(0.0, 1.0, lit);
	// Superficie: manchas grandes (mares / continentes) y detalle fino, sin costuras.
	vec3 w = abs(lpos);
	w /= (w.x + w.y + w.z);
	float surf = tri(lpos, w, 0.45) * 0.65 + tri(lpos, w, 1.6) * 0.35;
	float stripes = 0.5 + 0.5 * sin(lpos.y * 22.0 + (surf - 0.5) * 9.0);
	vec3 col = base_color * mix(0.62, 1.18, smoothstep(0.3, 0.7, surf));
	col *= (0.12 + 0.95 * lit) * (1.0 - bands * 0.3 * stripes);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = col + atmosphere * fres * (0.4 + lit);
}
"""

## Piedra estilizada (rocas, montañas, islas): degradado por altura, estratos suaves,
## una capa de polvo / nieve en las caras que miran arriba y sombra falsa a ras de
## suelo. Todo en coordenadas de mundo, así que las piezas encajan sin costuras.
const STONE_SHADER := """
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
uniform vec3 color_low : source_color;
uniform vec3 color_high : source_color;
uniform vec3 top_color : source_color;
uniform float top_amount = 0.35;
uniform float height_scale = 12.0;
uniform float height_offset = 0.0;
uniform float noise_scale = 0.08;
uniform float rim_amount = 0.25;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 w = abs(wnormal);
	w /= (w.x + w.y + w.z);
	float nz = texture(noise_tex, wpos.zy * noise_scale).r * w.x
		+ texture(noise_tex, wpos.xz * noise_scale).r * w.y
		+ texture(noise_tex, wpos.xy * noise_scale).r * w.z;
	float h = clamp((wpos.y - height_offset) / height_scale + (nz - 0.5) * 0.3, 0.0, 1.0);
	vec3 col = mix(color_low, color_high, smoothstep(0.0, 1.0, h));
	float band = sin((wpos.y - height_offset) * 2.4 + nz * 5.0) * 0.5 + 0.5;
	col *= 1.0 - 0.1 * smoothstep(0.6, 0.95, band);
	col *= 0.9 + nz * 0.2;
	float up = smoothstep(0.5, 0.8, wnormal.y + (nz - 0.5) * 0.35);
	col = mix(col, top_color, up * top_amount);
	col *= mix(0.6, 1.0, smoothstep(0.0, 1.4, wpos.y - height_offset));
	ALBEDO = col;
	ROUGHNESS = 1.0;
	RIM = rim_amount;
	RIM_TINT = 0.6;
}
"""

## Matas de hierba: del color de la base al de la punta y mecidas por el viento.
## Interactiva: se aparta de los luchadores (push_points) y se agita más al cargar (wind_boost).
const FLORA_SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;
uniform vec3 base_color : source_color;
uniform vec3 tip_color : source_color;
uniform float wind = 0.22;
uniform float wind_boost = 0.0;
uniform vec4 push_points[3];
varying float tip;
varying float bent;

void vertex() {
	tip = UV.y;
	vec3 world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float gust = 1.0 + wind_boost;
	float sway = sin(TIME * (1.6 + wind_boost) + world.x * 0.3 + world.z * 0.23) + 0.45 * sin(TIME * 2.9 + world.z * 0.7);
	VERTEX.xz += vec2(sway, sway * 0.5) * wind * gust * tip * tip;
	// Reacción a los luchadores: la hierba se dobla apartándose de ellos y se agacha.
	bent = 0.0;
	for (int i = 0; i < 3; i++) {
		float rad = push_points[i].w;
		if (rad <= 0.0) { continue; }
		vec2 away = world.xz - push_points[i].xy;
		float d = length(away);
		if (d < rad) {
			float f = 1.0 - d / rad;
			f *= f;
			VERTEX.xz += normalize(away + vec2(0.0001, 0.0)) * f * 0.9 * tip;
			VERTEX.y -= f * 0.35 * tip;
			bent = max(bent, f);
		}
	}
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec3 col = mix(base_color, tip_color, smoothstep(0.0, 1.0, tip));
	// La hierba pisoteada se ve algo más apagada.
	ALBEDO = mix(col, base_color * 0.8, bent * 0.5);
	ROUGHNESS = 1.0;
}
"""

## Cordillera lejana: suelo en lo llano, roca estratificada en las pendientes, nieve en
## las cumbres poco inclinadas y bruma en los valles. Sombreado suave (no toon) para
## que el relieve se lea con realismo.
const TERRAIN_SHADER := """
shader_type spatial;
render_mode specular_disabled;
uniform vec3 color_a : source_color;
uniform vec3 color_b : source_color;
uniform vec3 rock_low : source_color;
uniform vec3 rock_high : source_color;
uniform vec3 snow_color : source_color;
uniform vec3 haze_color : source_color;
uniform float snow_line = 70.0;
uniform float snow_amount = 0.8;
uniform float max_height = 150.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
varying vec3 wn;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 nrm = normalize(wn);
	float macro = texture(noise_tex, wpos.xz * 0.0035).r;
	float n2 = texture(noise_tex, wpos.xz * 0.03 + wpos.y * 0.01).r;
	float n3 = texture(noise_tex, wpos.xz * 0.11 + 0.5).r;
	float n4 = texture(noise_tex, wpos.xz * 0.38 + 1.3).r;  // detalle fino (grietas, grano)
	float slope = 1.0 - nrm.y;
	float hgt = wpos.y;

	// Base: pie de monte verde -> ladera de tierra -> roca, con variación a dos escalas.
	vec3 ground = mix(color_b, color_a, smoothstep(0.32, 0.68, macro)) * (0.85 + n2 * 0.25);
	float strata = sin(hgt * 0.4 + n2 * 7.0 + macro * 4.0) * 0.5 + 0.5;
	vec3 rock = mix(rock_low, rock_high, smoothstep(-20.0, max_height, hgt + (n2 - 0.5) * 40.0));
	rock = mix(rock, rock * vec3(1.07, 1.0, 0.9), macro * 0.45);  // vetas cálidas y frías
	rock *= (0.8 + 0.2 * strata) * (0.8 + n3 * 0.35);
	float rock_mask = smoothstep(0.14, 0.32, slope + (n2 - 0.5) * 0.2 + smoothstep(6.0, 45.0, hgt) * 0.25);
	vec3 col = mix(ground, rock, rock_mask);
	// Grietas: oscurece las juntas donde el ruido fino cae (da relieve a la roca).
	col *= 1.0 - smoothstep(0.5, 0.0, n4) * 0.22 * rock_mask;

	// Nieve: en lo alto y en lo poco inclinado; vetas por las canaletas; azulada en la sombra.
	float sl = snow_line + (macro - 0.5) * 55.0 + (n3 - 0.5) * 12.0;
	float snow = smoothstep(sl, sl + 12.0, hgt) * smoothstep(0.6, 0.28, slope);
	snow = max(snow, smoothstep(sl + 20.0, sl + 48.0, hgt) * smoothstep(0.85, 0.5, slope) * smoothstep(0.45, 0.6, n3));
	snow = clamp(snow * snow_amount, 0.0, 1.0);
	vec3 snow_col = snow_color * (0.92 + n3 * 0.12);
	snow_col = mix(snow_col * vec3(0.82, 0.88, 1.06), snow_col, clamp(nrm.y, 0.0, 1.0));
	col = mix(col, snow_col, snow);

	// Relieve fino: perturba la normal con el gradiente del ruido, para roca con textura.
	float hx = texture(noise_tex, (wpos.xz + vec2(2.5, 0.0)) * 0.09).r - texture(noise_tex, (wpos.xz - vec2(2.5, 0.0)) * 0.09).r;
	float hz = texture(noise_tex, (wpos.xz + vec2(0.0, 2.5)) * 0.09).r - texture(noise_tex, (wpos.xz - vec2(0.0, 2.5)) * 0.09).r;
	vec3 bumped = normalize(nrm + vec3(-hx, 0.0, -hz) * 2.3 * (1.0 - snow * 0.7));
	NORMAL = normalize((VIEW_MATRIX * vec4(bumped, 0.0)).xyz);

	// Perspectiva aérea: lo lejano y lo bajo se funden con el aire (sensación de profundidad).
	float dist = length(wpos.xz);
	float haze = smoothstep(150.0, 640.0, dist) * (1.0 - smoothstep(-10.0, max_height, hgt) * 0.5);
	haze = max(haze, (1.0 - smoothstep(-60.0, -15.0, hgt)) * 0.8);
	col = mix(col, haze_color, haze * 0.7);

	ALBEDO = col;
	ROUGHNESS = mix(1.0, 0.72, snow);  // la nieve brilla algo más que la roca
	RIM = 0.15;
	RIM_TINT = 0.8;
}
"""

## Mar de nubes bajo la meseta: relieve ondulado que deriva despacio.
const CLOUD_SEA_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 lit_color : source_color;
uniform vec3 shade_color : source_color;
uniform vec3 sun_color : source_color;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying float puff;
varying vec3 wpos;

float sample_puff(vec2 p) {
	vec2 t = vec2(TIME * 0.0012, TIME * 0.0007);
	return texture(noise_tex, p * 0.0022 + t).r * 0.65 + texture(noise_tex, p * 0.008 - t * 1.7).r * 0.35;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	puff = sample_puff(w.xz);
	VERTEX.y += smoothstep(0.3, 0.8, puff) * 22.0;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fine = texture(noise_tex, wpos.xz * 0.03).r;
	float l = smoothstep(0.3, 0.75, puff) * 0.8 + fine * 0.2;
	ALBEDO = mix(shade_color, lit_color, l) + sun_color * smoothstep(0.65, 0.85, puff) * 0.15;
}
"""

## Bandada de aves: siluetas que orbitan la arena en lo alto y aletean. Toda la bandada
## es una sola malla instanciada; cada ave lleva su órbita en INSTANCE_CUSTOM, así que el
## movimiento es gratis en la GPU y no cuesta nada en lógica.
const BIRD_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform vec3 bird_color : source_color;
uniform vec3 sky_tint : source_color;

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float radius = 45.0 + c.x * 130.0;
	float ang = c.y * 6.2831853 + TIME * (0.05 + c.w * 0.06);
	float hgt = 28.0 + c.z * 55.0 + sin(TIME * 0.5 + c.y * 6.2831853) * 4.0;
	vec3 center = vec3(cos(ang) * radius, hgt, sin(ang) * radius);
	vec3 fwd = vec3(-sin(ang), 0.0, cos(ang));   // tangente a la órbita
	vec3 side = vec3(cos(ang), 0.0, sin(ang));   // hacia afuera (envergadura)
	float flap = sin(TIME * (7.0 + c.w * 9.0) + c.y * 25.0);
	vec3 lp = VERTEX;
	lp.y += abs(lp.x) * flap * 0.7;              // las alas suben y bajan
	vec3 wpos = center + side * lp.x + fwd * lp.z + vec3(0.0, lp.y, 0.0);
	VERTEX = wpos;
}

void fragment() {
	// Silueta: oscura por debajo, teñida por el cielo en el borde.
	ALBEDO = mix(bird_color, sky_tint, 0.25);
}
"""

var data: WorldData
var _rng := RandomNumberGenerator.new()
var _noise_texture: NoiseTexture2D
var _motes: CPUParticles3D
var _ground_material: ShaderMaterial
var _flora: MultiMesh
var _flora_mat: ShaderMaterial
var _wind_boost := 0.0
var _islands: Array[Dictionary] = []
var _birds: MultiMesh
var _bird_count := 0
var _ambient: CPUParticles3D
var _flora_accum := 0.0
var _stone_shader: Shader
var _rock_noise: FastNoiseLite
var _rock_mat: ShaderMaterial
var _detail_mat: ShaderMaterial
var _crystal_mat: StandardMaterial3D
# --- Arena viva: cicatrices, ondas de choque, cristales del anillo y clima ---
const MAX_SCARS := 12
var _scars: Array[Vector4] = []
var _scar_heat: Array[Vector4] = []
var _scar_age: PackedFloat32Array = []
var _scar_next := 0
var _scars_dirty := false
var _shock := Vector4.ZERO
var _ring_gem_mat: StandardMaterial3D
var _ring_lights: Array[OmniLight3D] = []
var _weather: Array[CPUParticles3D] = []
var _events: WorldEvents
var _env: Environment
var _sun: DirectionalLight3D
var _flash := 0.0
var _lightning_timer := 6.0
var _gem_flash := 0.0
var _gem_near := 0.0
var _base_ambient := 0.6
var _base_sun := 1.3


func build(world: WorldData) -> void:
	data = world
	_rng.seed = data.random_seed
	add_to_group(&"arena")
	for i in MAX_SCARS:
		_scars.append(Vector4.ZERO)
		_scar_heat.append(Vector4.ZERO)
		_scar_age.append(0.0)
	var timing := "--time-build" in OS.get_cmdline_user_args()
	var t0 := Time.get_ticks_msec()
	var steps: Array[Callable] = [
		_build_environment, _build_sun, _build_ground, _build_arena_ring, _build_rocks,
		_build_flora, _build_terrain,
		func() -> void:
			if data.cloud_sea:
				_build_cloud_sea(),
		func() -> void:
			_build_sky_body(data.planet_color, data.planet_size, data.planet_direction, data.planet_ring, 1.0)
			_build_sky_body(data.moon_color, data.moon_size, data.moon_direction, false, 0.0),
		func() -> void:
			if data.floating_islands:
				_build_floating_islands(),
		_build_sky_life, _build_weather, _build_motes, _build_events, _build_backdrop]
	var names := ["entorno", "sol", "suelo", "anillo", "rocas", "flora", "terreno", "mar de nubes", "astros", "islas", "vida del cielo", "clima", "motas", "sucesos", "fondo"]
	for i in steps.size():
		var s := Time.get_ticks_msec()
		steps[i].call()
		if timing:
			print("BUILD %s: %d ms" % [names[i], Time.get_ticks_msec() - s])
	if timing:
		print("BUILD arena total: %d ms" % (Time.get_ticks_msec() - t0))


func _build_backdrop() -> void:
	if "--no-backdrop" in OS.get_cmdline_user_args():
		return
	var backdrop := Backdrop.new()
	backdrop.name = "Fondo"
	add_child(backdrop)
	backdrop.setup(self, data)


func _build_events() -> void:
	_events = WorldEvents.new()
	_events.name = "Sucesos"
	add_child(_events)
	_events.setup(self, data)


## Deja una cicatriz en el suelo (cráter chamuscado con grietas y brasas del color
## de la energía que lo causó). Las más viejas se reciclan.
func add_scar(pos: Vector3, radius: float, color: Color, heat := 1.0) -> void:
	if _ground_material == null or Vector2(pos.x, pos.z).length() > TERRAIN_START:
		return
	var i := _scar_next
	_scar_next = (_scar_next + 1) % MAX_SCARS
	_scars[i] = Vector4(pos.x, pos.z, radius, 1.0)
	_scar_heat[i] = Vector4(color.r, color.g, color.b, heat)
	_scar_age[i] = 0.0
	_scars_dirty = true


## Onda de energía que recorre el suelo desde `pos` (transformaciones, rayos, impactos).
func shock_wave(pos: Vector3, strength: float, color: Color) -> void:
	if _ground_material == null:
		return
	if _events:
		_events.react(pos, strength)  # el mundo responde a los ataques grandes
	_shock = Vector4(pos.x, pos.z, 0.5, clampf(strength, 0.0, 1.5))
	_ground_material.set_shader_parameter("shock_color", color)
	# Los cristales del anillo responden con un destello.
	_flash_gems(1.0)


func _flash_gems(amount: float) -> void:
	_gem_flash = maxf(_gem_flash, amount)


## Quita las rocas destructibles dentro de un rectángulo del plano XZ (menús).
func clear_zone(zone: Rect2) -> void:
	for child in get_children():
		if child is DestructibleRock and zone.has_point(Vector2(child.position.x, child.position.z)):
			child.queue_free()


## Quita la hierba dentro de un rectángulo del plano XZ (delante de la cámara de los menús).
func clear_flora(zone: Rect2) -> void:
	if _flora == null:
		return
	for i in _flora.instance_count:
		var xf := _flora.get_instance_transform(i)
		if zone.has_point(Vector2(xf.origin.x, xf.origin.z)):
			_flora.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), xf.origin))


## Intensidad del emblema de estrella del centro de la arena (los menús lo apagan).
func set_emblem(amount: float) -> void:
	if _ground_material:
		_ground_material.set_shader_parameter("emblem_amount", amount)


func _process(delta: float) -> void:
	var t := float(Time.get_ticks_msec()) * 0.001
	# Las motas acompañan a la cámara, pero se mueven en el mundo.
	var camera := get_viewport().get_camera_3d()
	if camera:
		if _motes:
			_motes.global_position = camera.global_position
		# Pétalos / brasas: siguen a la cámara en el plano, conservan su altura.
		if _ambient:
			_ambient.global_position.x = camera.global_position.x
			_ambient.global_position.z = camera.global_position.z
		# El clima cae alrededor de la cámara (la tormenta de arena entra por un lado).
		for w in _weather:
			w.global_position.x = camera.global_position.x + (-26.0 if data.weather == 4 else 0.0)
			w.global_position.z = camera.global_position.z

	# Islas flotantes: suben y bajan y giran despacio (vida ambiental).
	for isle in _islands:
		var node: Node3D = isle["node"]
		if is_instance_valid(node):
			node.position.y = isle["base_y"] + sin(t * 0.5 + isle["phase"]) * isle["bob"]
			node.rotation.y += isle["spin"] * delta

	# Hierba reactiva: se aparta de los luchadores y se agita al cargar energía.
	# A ~20 Hz basta (es un efecto suave) y ahorra consultas y envíos a la GPU cada cuadro.
	_flora_accum += delta
	if (_flora_mat or _ground_material) and _flora_accum >= 0.05:
		var fdelta := _flora_accum
		_flora_accum = 0.0
		var points: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
		var charging := false
		var near_ring := 0.0
		var i := 0
		for f in get_tree().get_nodes_in_group(&"fighters"):
			if not (f is Fighter):
				continue
			var fighter := f as Fighter
			var pos := fighter.global_position
			# El radio de influencia se desvanece cuando el luchador se eleva.
			var ground := clampf(1.0 - pos.y / 6.0, 0.0, 1.0)
			if i < 3 and ground > 0.0:
				points[i] = Vector4(pos.x, pos.z, 0.0, 2.6 * ground)
				i += 1
			# ¿Cerca de los pilares del anillo? Sus cristales se avivan.
			var flat := Vector2(pos.x, pos.z).length()
			near_ring = maxf(near_ring, 1.0 - clampf(absf(flat - RING_RADIUS - 3.5) / 10.0, 0.0, 1.0))
			if fighter.state == Fighter.State.CHARGE or fighter.state == Fighter.State.BEAM_CHARGE or fighter.state == Fighter.State.TRANSFORMING:
				charging = true
		var target := 1.6 if charging else 0.0
		_wind_boost = move_toward(_wind_boost, target, fdelta * (2.5 if charging else 1.2))
		_gem_near = move_toward(_gem_near, near_ring, fdelta * 2.0)
		if _flora_mat:
			_flora_mat.set_shader_parameter("push_points", points)
			_flora_mat.set_shader_parameter("wind_boost", _wind_boost)
		if _ground_material:
			_ground_material.set_shader_parameter("feet", points)
			_ground_material.set_shader_parameter("rune_boost", _wind_boost / 1.6)
		_update_scars(fdelta)

	_update_shock(delta, t)
	_update_lightning(delta)


## Las cicatrices se enfrían (las brasas se apagan) y, con el tiempo, el suelo se recupera.
func _update_scars(delta: float) -> void:
	for i in MAX_SCARS:
		if _scars[i].w <= 0.0:
			continue
		_scar_age[i] += delta
		var h := _scar_heat[i]
		if h.w > 0.0:
			h.w = maxf(0.0, h.w - delta * 0.28)
			_scar_heat[i] = h
		if _scar_age[i] > 40.0:
			var s := _scars[i]
			s.w = maxf(0.0, s.w - delta * 0.2)
			_scars[i] = s
		_scars_dirty = true
	if _scars_dirty and _ground_material:
		_scars_dirty = false
		var used := 0
		for k in MAX_SCARS:
			if _scars[k].w > 0.0:
				used = k + 1
		_ground_material.set_shader_parameter("scar_count", used)
		_ground_material.set_shader_parameter("scars", _scars)
		_ground_material.set_shader_parameter("scar_heat", _scar_heat)


func _update_shock(delta: float, t: float) -> void:
	if _shock.w > 0.0 and _ground_material:
		_shock.z += delta * 34.0
		_shock.w = maxf(0.0, _shock.w - delta * 1.1)
		_ground_material.set_shader_parameter("shock", _shock)
	# Cristales del anillo: laten despacio, se avivan con los luchadores cerca y
	# destellan con las ondas de choque. Su luz baña el suelo de la arena.
	_gem_flash = move_toward(_gem_flash, 0.0, delta * 1.6)
	if _ring_gem_mat:
		var pulse := 0.5 + 0.5 * sin(t * 1.7)
		var energy := 2.0 + pulse * 0.8 + _gem_near * 1.6 + _wind_boost + _gem_flash * 4.0
		_ring_gem_mat.emission_energy_multiplier = energy
		for light in _ring_lights:
			if is_instance_valid(light):
				light.light_energy = energy * 0.45


## Tormenta: relámpagos lejanos que iluminan cielo y suelo durante un instante.
func _update_lightning(delta: float) -> void:
	if not data.lightning or _env == null:
		return
	_lightning_timer -= delta
	if _lightning_timer <= 0.0:
		_lightning_timer = _rng.randf_range(5.0, 13.0)
		_flash = 1.0
		get_tree().create_timer(_rng.randf_range(0.6, 1.8)).timeout.connect(func() -> void:
			if is_inside_tree():
				Audio.play(&"boom", -16.0))
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 3.5)
		# Doble parpadeo, como un relámpago real.
		var f := _flash * (0.6 + 0.4 * absf(sin(_flash * 22.0)))
		_env.ambient_light_energy = _base_ambient + f * 1.6
		if _sun:
			_sun.light_energy = _base_sun + f * 1.2


# --- Cielo, luz y atmósfera ---------------------------------------------------------

func _build_environment() -> void:
	var sky_material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = SKY_SHADER
	sky_material.shader = shader
	sky_material.set_shader_parameter("top_color", data.sky_top_color)
	sky_material.set_shader_parameter("horizon_color", data.sky_horizon_color)
	sky_material.set_shader_parameter("ground_color", data.ground_color_b.darkened(0.4))
	sky_material.set_shader_parameter("sun_color", data.sun_color)
	sky_material.set_shader_parameter("nebula_a", data.accent_color)
	sky_material.set_shader_parameter("nebula_b", data.planet_color.lerp(data.sky_horizon_color, 0.3))
	var darkness := 1.0 - data.sky_top_color.get_luminance()
	sky_material.set_shader_parameter("star_amount", clampf(darkness * 1.4 - 0.35, 0.15, 1.0))
	sky_material.set_shader_parameter("nebula_amount", clampf(darkness * 0.7, 0.2, 0.6))
	sky_material.set_shader_parameter("cloud_amount", data.cloud_amount)
	sky_material.set_shader_parameter("cloud_drift", 1.0 if data.animated_clouds else 0.0)
	sky_material.set_shader_parameter("aurora_amount", 0.9 if data.aurora else 0.0)
	sky_material.set_shader_parameter("aurora_color_a", data.accent_color.lerp(Color(0.3, 1.0, 0.6), 0.5))
	sky_material.set_shader_parameter("aurora_color_b", data.planet_color.lerp(Color(0.5, 0.4, 1.0), 0.4))
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky_material.set_shader_parameter("lite", Platform.is_mobile())
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	# El cielo se anima (TIME): sus reflejos se actualizan repartidos en varios cuadros.
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# Luz ambiental de color fijo (horizonte + cenit): estable y barata.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = data.sky_horizon_color.lerp(data.sky_top_color, 0.45)
	env.ambient_light_energy = data.ambient_energy
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# Niebla del mundo (color e intensidad propios de cada escenario).
	env.fog_enabled = true
	env.fog_light_color = data.fog_color
	env.fog_density = data.fog_density
	# Perspectiva aérea: lo lejano toma el color del cielo, como en la realidad.
	env.fog_aerial_perspective = 0.5
	env.fog_sky_affect = 0.2
	# En las mesetas la niebla de altura se queda bajo el mar de nubes.
	env.fog_height = -CLIFF_DEPTH if data.cloud_sea else 1.5
	env.fog_height_density = 0.04
	# Post-proceso cinematográfico (tonemapping, bloom, color grading y AO/reflejos):
	# lo decide el sistema de calidad global, que se adapta a la GPU y al renderizador.
	Graphics.apply_environment(env)

	_env = env
	_base_ambient = env.ambient_light_energy
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


func _build_sun() -> void:
	var sun := DirectionalLight3D.new()
	sun.light_color = data.sun_color
	sun.light_energy = data.sun_energy
	sun.rotation_degrees = Vector3(data.sun_pitch, data.sun_yaw, 0)
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.85
	# Suavidad, distancia y divisiones de sombra las fija el sistema de calidad
	# (sombras solo donde se pelea: lo lejano —montañas, astros— no las necesita).
	Graphics.configure_sun(sun)
	add_child(sun)
	_sun = sun
	_base_sun = sun.light_energy

	# Luz de relleno opuesta, fría y sin sombras: da volumen a la cara oscura (look anime).
	var fill := DirectionalLight3D.new()
	fill.light_color = data.sky_top_color.lerp(Color(0.6, 0.7, 1.0), 0.5)
	fill.light_energy = 0.35
	fill.rotation_degrees = Vector3(-25, data.sun_yaw + 180.0, 0)
	fill.light_specular = 0.0
	add_child(fill)


# --- Suelo ----------------------------------------------------------------------------

func _build_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(GROUND_SIZE, GROUND_SIZE)
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = GROUND_SHADER
	mat.shader = shader
	mat.set_shader_parameter("color_a", data.ground_color_a)
	mat.set_shader_parameter("color_b", data.ground_color_b)
	mat.set_shader_parameter("accent", data.accent_color)
	mat.set_shader_parameter("noise_tex", _shared_noise())
	mat.set_shader_parameter("ring_radius", RING_RADIUS)
	mat.set_shader_parameter("stone_color", data.rock_color.lerp(data.ground_color_a, 0.3))
	mat.set_shader_parameter("ground_gloss", data.ground_gloss)
	if data.cloud_sea:
		mat.set_shader_parameter("ground_radius", TERRAIN_START + 12.0)
	_ground_material = mat
	ground.material_override = mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)

	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = WorldBoundaryShape3D.new()
	body.add_child(collision)
	add_child(body)


## Una sola textura de ruido (sin costura) para el suelo.
func _shared_noise() -> NoiseTexture2D:
	if _noise_texture == null:
		var noise := FastNoiseLite.new()
		noise.seed = data.random_seed
		noise.frequency = 0.012
		noise.fractal_octaves = 4
		_noise_texture = NoiseTexture2D.new()
		_noise_texture.width = 256 if Platform.is_mobile() else 512
		_noise_texture.height = _noise_texture.width
		_noise_texture.seamless = true
		_noise_texture.noise = noise
	return _noise_texture


# --- Rocas destructibles ------------------------------------------------------------

func _rock_materials() -> void:
	if _rock_mat:
		return
	var rock_top := data.ground_color_a.lerp(Color.WHITE, 0.15)
	_rock_mat = _stone_material(data.rock_color.darkened(0.4), data.rock_color.lightened(0.18), rock_top, 0.35, 14.0, 0.25)
	_detail_mat = _stone_material(data.rock_color.darkened(0.55), data.rock_color.lightened(0.05), rock_top, 0.3, 8.0, 0.35)
	_crystal_mat = _crystal_material(data.accent_color)


## Rocas agrupadas en formaciones (una grande y otras menores alrededor), fuera de la
## plaza central, en vez de salpicadas al azar por todo el campo.
func _build_rocks() -> void:
	_rock_materials()
	var placed := 0
	# En el teléfono, menos rocas (cada una son varios objetos y sombras).
	var rock_total := int(data.rock_count * (0.65 if Platform.is_mobile() else 1.0))
	while placed < rock_total:
		var center := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(RING_RADIUS + 10.0, PLAY_RADIUS)
		var group := mini(_rng.randi_range(1, 4), rock_total - placed)
		for k in group:
			placed += 1
			var pos := center
			var size := 1.0
			if k > 0:
				pos += Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(4.5, 10.0)
				size = _rng.randf_range(0.4, 0.72)
			if pos.length() < RING_RADIUS + 6.0:
				continue
			_make_rock(Vector3(pos.x, 0, pos.y), size)


func _make_rock(pos: Vector3, size: float) -> void:
	var rock_material := _rock_mat
	var detail_material := _detail_mat
	var crystal_material := _crystal_mat
	var mesh: Mesh
	var shape: Shape3D
	var radius := 1.0
	var height := 1.0
	var offset := Vector3.ZERO
	var extras: Array = []  # [malla, material, posición, rotación]
	match data.rock_style:
		0:  # Agujas de piedra, a veces con cristales de energía en la base
			radius = _rng.randf_range(1.2, 3.0) * maxf(size, 0.6)
			height = _rng.randf_range(6.0, 22.0) * size
			var spire := CylinderMesh.new()
			spire.bottom_radius = radius
			spire.top_radius = radius * _rng.randf_range(0.12, 0.4)
			spire.height = height
			spire.radial_segments = 7
			spire.rings = maxi(2, int(height / 3.0))
			mesh = _roughen(spire, radius * 0.22, 0.45)
			var cylinder := CylinderShape3D.new()
			cylinder.radius = radius
			cylinder.height = height
			shape = cylinder
			offset = Vector3(0, height * 0.5, 0)
			for j in 2:
				var a := _rng.randf() * TAU
				var shard_h := height * _rng.randf_range(0.18, 0.35)
				extras.append([_spike_mesh(radius * 0.45, shard_h, 5), detail_material,
					Vector3(cos(a) * radius * 1.05, shard_h * 0.4, sin(a) * radius * 1.05),
					Vector3(_rng.randf_range(-0.4, 0.4), a, _rng.randf_range(-0.4, 0.4))])
			if _rng.randf() < 0.45:
				_add_crystals(extras, radius, crystal_material)
		1:  # Peñascos medio enterrados con piedras sueltas alrededor
			radius = _rng.randf_range(1.5, 4.5) * size
			height = radius * 1.4
			var boulder := SphereMesh.new()
			boulder.radius = radius
			boulder.height = height
			boulder.radial_segments = 10
			boulder.rings = 6
			mesh = _roughen(boulder, radius * 0.28, 0.55 / maxf(radius * 0.4, 0.5))
			var cylinder := CylinderShape3D.new()
			cylinder.radius = radius * 0.9
			cylinder.height = height
			shape = cylinder
			offset = Vector3(0, height * 0.35, 0)
			height *= 0.85
			for j in 3:
				var a := _rng.randf() * TAU
				var r := radius * _rng.randf_range(0.18, 0.32)
				var pebble := SphereMesh.new()
				pebble.radius = r
				pebble.height = r * 1.4
				pebble.radial_segments = 6
				pebble.rings = 3
				extras.append([_roughen(pebble, r * 0.3, 1.2), detail_material, Vector3(cos(a) * radius * 1.15, r * 0.3, sin(a) * radius * 1.15), Vector3(0, a, 0)])
			if _rng.randf() < 0.3:
				_add_crystals(extras, radius * 0.9, crystal_material)
		_:  # Pilares de un templo antiguo: basa, fuste y capitel (algunos rotos)
			radius = _rng.randf_range(0.9, 1.6) * maxf(size, 0.7)
			height = _rng.randf_range(5.0, 14.0) * size
			var shaft := CylinderMesh.new()
			shaft.top_radius = radius * 0.82
			shaft.bottom_radius = radius * 0.9
			shaft.height = height
			shaft.radial_segments = 12
			shaft.rings = maxi(2, int(height / 2.5))
			mesh = _roughen(shaft, radius * 0.07, 0.7)  # piedra gastada por el tiempo
			var box := BoxShape3D.new()
			box.size = Vector3(radius * 2.0, height, radius * 2.0)
			shape = box
			offset = Vector3(0, height * 0.5, 0)
			var base := BoxMesh.new()
			base.size = Vector3(radius * 2.4, 0.6, radius * 2.4)
			extras.append([base, detail_material, Vector3(0, 0.3, 0), Vector3.ZERO])
			if _rng.randf() < 0.7:
				var capital := BoxMesh.new()
				capital.size = Vector3(radius * 2.3, 0.55, radius * 2.3)
				extras.append([capital, detail_material, Vector3(0, height + 0.27, 0), Vector3.ZERO])
				var band := CylinderMesh.new()
				band.top_radius = radius * 0.95
				band.bottom_radius = radius * 0.95
				band.height = 0.25
				band.radial_segments = 8
				extras.append([band, crystal_material, Vector3(0, height * 0.78, 0), Vector3.ZERO])
			else:
				var chunk := CylinderMesh.new()
				chunk.top_radius = radius * 0.82
				chunk.bottom_radius = radius * 0.82
				chunk.height = radius * 2.2
				chunk.radial_segments = 8
				extras.append([chunk, rock_material, Vector3(radius * 2.2, radius * 0.8, 0), Vector3(0, 0, PI * 0.5)])

	var rock := DestructibleRock.new()
	rock.setup(mesh, rock_material, shape, offset, radius, height, data.rock_color)
	for extra in extras:
		var part := MeshInstance3D.new()
		part.mesh = extra[0]
		part.material_override = extra[1]
		part.position = extra[2]
		part.rotation = extra[3]
		# Piedritas, esquirlas y cristales: sin sombra (no se nota) y solo se dibujan de cerca.
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = 70.0 if Platform.is_mobile() else 110.0
		rock.add_child(part)
	add_child(rock)
	rock.position = pos
	rock.rotation.y = _rng.randf() * TAU


## Racimo de 3 a 5 cristales de energía alrededor de la base de una roca.
func _add_crystals(extras: Array, radius: float, material: Material) -> void:
	var base_angle := _rng.randf() * TAU
	for k in _rng.randi_range(3, 5):
		var a := base_angle + _rng.randf_range(-0.6, 0.6)
		var h := _rng.randf_range(0.9, 2.6)
		extras.append([_spike_mesh(_rng.randf_range(0.18, 0.32), h, 4), material,
			Vector3(cos(a) * radius * 1.1, h * 0.35, sin(a) * radius * 1.1),
			Vector3(_rng.randf_range(-0.5, 0.5), a, _rng.randf_range(-0.5, 0.5))])


func _spike_mesh(radius: float, height: float, sides: int) -> CylinderMesh:
	var spike := CylinderMesh.new()
	spike.bottom_radius = radius
	spike.top_radius = 0.0
	spike.height = height
	spike.radial_segments = sides
	spike.rings = 1
	spike.cap_top = false
	return spike


# --- Vegetación -----------------------------------------------------------------------

## Matas de hierba en grupos (una sola malla instanciada: un único dibujo para todas).
func _build_flora() -> void:
	if data.flora_amount <= 0:
		return
	# La densidad de flora escala con la calidad gráfica (menos en Bajo, más en Ultra).
	var count := maxi(1, int((data.flora_amount / 2 if Platform.is_mobile() else data.flora_amount) * Graphics.detail_scale()))
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _flora_mesh()
	multimesh.instance_count = count
	var placed := 0
	while placed < count:
		var angle := _rng.randf() * TAU
		var outer := TERRAIN_START - 4.0 if data.cloud_sea else PLAY_RADIUS + 40.0
		var center := Vector2(cos(angle), sin(angle)) * _rng.randf_range(5.0, outer)
		var patch_radius := _rng.randf_range(2.0, 6.5)
		if center.length() < RING_RADIUS - 2.0:
			if _rng.randf() < 0.75:
				continue  # la plaza de losas: solo alguna mata entre las juntas
			patch_radius *= 0.4
		for k in mini(_rng.randi_range(12, 30), count - placed):
			var offset := Vector2.from_angle(_rng.randf() * TAU) * patch_radius * sqrt(_rng.randf())
			var size := _rng.randf_range(0.6, 1.25) * (1.0 - offset.length() / patch_radius * 0.45)
			var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size)
			multimesh.set_instance_transform(placed, Transform3D(basis, Vector3(center.x + offset.x, 0.0, center.y + offset.y)))
			placed += 1
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = FLORA_SHADER
	mat.shader = shader
	mat.set_shader_parameter("base_color", data.flora_base_color)
	mat.set_shader_parameter("tip_color", data.flora_tip_color)
	mat.set_shader_parameter("wind", data.wind_strength)
	mat.set_shader_parameter("push_points", [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
	_flora_mat = mat
	_flora = multimesh
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.material_override = mat
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


## Una mata: cinco hojas triangulares que se abren desde el centro.
func _flora_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	for i in 5:
		var a := TAU * i / 5.0 + rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-dir.z, 0.0, dir.x) * rng.randf_range(0.04, 0.06)
		var root := dir * 0.05
		var tip := root + dir * rng.randf_range(0.08, 0.22) + Vector3(0, rng.randf_range(0.3, 0.6), 0)
		verts.append_array(PackedVector3Array([root - side, root + side, tip]))
		uvs.append_array(PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1)]))
		normals.append_array(PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# --- Montañas, astros e islas ---------------------------------------------------------

## Cordillera continua alrededor de la arena: una malla polar con relieve de crestas
## (ruido «ridged»), colinas al pie y valles que dejan ver el cielo. Sustituye a los
## antiguos conos sueltos. Las normales salen de la propia función de altura, así que
## no hay costuras. En los mundos-meseta el borde cae en un acantilado.
func _build_terrain() -> void:
	var ridges := FastNoiseLite.new()
	ridges.seed = data.random_seed * 31 + 7
	ridges.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridges.fractal_octaves = 5
	ridges.frequency = 0.0045
	var mask := FastNoiseLite.new()
	mask.seed = ridges.seed + 1
	mask.frequency = 0.0022
	mask.fractal_octaves = 2
	var hills := FastNoiseLite.new()
	hills.seed = ridges.seed + 2
	hills.frequency = 0.02
	hills.fractal_octaves = 3
	var peak := 150.0 * data.mountain_height
	var plateau := data.cloud_sea

	var height_at := func(x: float, z: float) -> float:
		var r := sqrt(x * x + z * z)
		var rise := smoothstep(TERRAIN_START, TERRAIN_START + 50.0, r)
		var env := smoothstep(TERRAIN_START + 25.0, TERRAIN_START + 200.0, r)
		var ridge := clampf(ridges.get_noise_2d(x, z) * 0.5 + 0.5, 0.0, 1.0)
		var ridge2 := clampf(ridges.get_noise_2d(x * 2.6 + 50.0, z * 2.6 - 50.0) * 0.5 + 0.5, 0.0, 1.0)
		var m := lerpf(0.3, 1.0, smoothstep(-0.35, 0.45, mask.get_noise_2d(x, z)))
		var h := hills.get_noise_2d(x, z) * 5.0 * rise + rise * 3.0 - 0.8
		h += pow(ridge, 2.4) * peak * env * m + env * 10.0
		h += pow(ridge2, 3.0) * peak * 0.16 * env * m  # crestas secundarias, más escarpadas
		# Al fondo la cresta no baja del todo: tapa el borde de la malla.
		h += smoothstep(TERRAIN_END - 140.0, TERRAIN_END, r) * 0.35 * peak
		if plateau:
			h -= smoothstep(TERRAIN_START + 8.0, TERRAIN_START + 38.0, r) * CLIFF_DEPTH
		return h

	var seg_a := 180 if Platform.is_mobile() else 320
	var seg_r := 30 if Platform.is_mobile() else 54
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var eps := 1.5
	for j in seg_r + 1:
		var r := lerpf(TERRAIN_START, TERRAIN_END, pow(float(j) / seg_r, 1.5))
		for i in seg_a + 1:
			var a := TAU * i / seg_a
			var x := cos(a) * r
			var z := sin(a) * r
			verts.append(Vector3(x, height_at.call(x, z), z))
			var dx: float = height_at.call(x + eps, z) - height_at.call(x - eps, z)
			var dz: float = height_at.call(x, z + eps) - height_at.call(x, z - eps)
			normals.append(Vector3(-dx, 2.0 * eps, -dz).normalized())
	var indices := PackedInt32Array()
	for j in seg_r:
		for i in seg_a:
			var a := j * (seg_a + 1) + i
			var c := a + seg_a + 1
			indices.append_array(PackedInt32Array([a, c, a + 1, a + 1, c, c + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = TERRAIN_SHADER
	mat.shader = shader
	mat.set_shader_parameter("color_a", data.ground_color_a)
	mat.set_shader_parameter("color_b", data.ground_color_b)
	mat.set_shader_parameter("rock_low", data.mountain_color.darkened(0.35))
	mat.set_shader_parameter("rock_high", data.mountain_color.lightened(0.15))
	mat.set_shader_parameter("snow_color", data.snow_color)
	mat.set_shader_parameter("snow_amount", data.snow_amount)
	mat.set_shader_parameter("snow_line", peak * 0.45 - (CLIFF_DEPTH * 0.4 if plateau else 0.0))
	mat.set_shader_parameter("max_height", peak)
	mat.set_shader_parameter("haze_color", data.fog_color.lerp(data.sky_horizon_color, 0.5))
	mat.set_shader_parameter("noise_tex", _shared_noise())
	var terrain := MeshInstance3D.new()
	terrain.mesh = mesh
	terrain.material_override = mat
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(terrain)


func _build_cloud_sea() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(1400, 1400)
	plane.subdivide_width = 50 if Platform.is_mobile() else 100
	plane.subdivide_depth = plane.subdivide_width
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = CLOUD_SEA_SHADER
	mat.shader = shader
	mat.set_shader_parameter("lit_color", data.sky_horizon_color.lerp(Color.WHITE, 0.6))
	mat.set_shader_parameter("shade_color", data.fog_color.lerp(data.sky_top_color, 0.3))
	mat.set_shader_parameter("sun_color", data.sun_color)
	mat.set_shader_parameter("noise_tex", _shared_noise())
	var sea := MeshInstance3D.new()
	sea.mesh = plane
	sea.material_override = mat
	sea.position.y = -CLIFF_DEPTH * 0.5
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)


# --- Diseño de la arena ---------------------------------------------------------------

## Ocho obeliscos alrededor del círculo rúnico, con un cristal flotante encima: marcan
## el ring y le dan identidad. Son destructibles como el resto de las rocas.
func _build_arena_ring() -> void:
	_rock_materials()
	var stone_base := data.rock_color.lerp(data.ground_color_a, 0.3)
	var stone := _stone_material(stone_base.darkened(0.4), stone_base.lightened(0.12), stone_base.lightened(0.25), 0.25, 6.0, 0.3)
	var gem := SphereMesh.new()
	gem.radius = 0.42
	gem.height = 1.3
	gem.radial_segments = 4
	gem.rings = 2
	_ring_gem_mat = _crystal_mat.duplicate()
	# Luces de los cristales: dan vida y color al suelo. Pocas y sin sombras (baratas);
	# en calidad baja no hay.
	# Cada luz se calcula en todo el suelo (es una sola malla): 4 bastan en Medio/Alto,
	# 8 solo en Ultra; en móvil, solo desde Alto.
	var lit_pillars := 0
	if Graphics.level >= Graphics.Quality.ULTRA and not Platform.is_mobile():
		lit_pillars = 8
	elif Graphics.level >= (Graphics.Quality.ALTO if Platform.is_mobile() else Graphics.Quality.MEDIO):
		lit_pillars = 4
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		var width := 0.8
		var tall := 4.4 if k % 2 == 0 else 3.2
		var body := CylinderMesh.new()
		body.top_radius = width * 0.6
		body.bottom_radius = width
		body.height = tall
		body.radial_segments = 4
		body.rings = 3
		var shape := CylinderShape3D.new()
		shape.radius = width
		shape.height = tall
		var rock := DestructibleRock.new()
		rock.setup(_roughen(body, 0.07, 0.9), stone, shape, Vector3(0, tall * 0.5, 0), width, tall, data.rock_color)
		var plinth := BoxMesh.new()
		plinth.size = Vector3(width * 2.4, 0.35, width * 2.4)
		_ring_part(rock, _roughen(plinth, 0.05, 1.0), _detail_mat, Vector3(0, 0.12, 0), true)
		_ring_part(rock, gem, _ring_gem_mat, Vector3(0, tall + 0.95, 0), false)
		if (lit_pillars == 8) or (lit_pillars == 4 and k % 2 == 0):
			var light := OmniLight3D.new()
			light.light_color = data.accent_color
			light.light_energy = 1.0
			light.omni_range = 11.0
			light.omni_attenuation = 1.4
			light.light_specular = 0.4
			light.shadow_enabled = false
			light.position = Vector3(0, tall + 0.95, 0)
			rock.add_child(light)
			_ring_lights.append(light)
		add_child(rock)
		rock.position = Vector3(cos(a), 0.0, sin(a)) * (RING_RADIUS + 3.5)
		rock.rotation.y = -a + PI * 0.25


func _ring_part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, shadows: bool) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.position = pos
	if not shadows:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)


## Deforma una malla primitiva con ruido y la deja facetada (normales planas): las rocas
## dejan de ser cilindros y esferas perfectos. Las costuras no se abren porque el
## desplazamiento depende solo de la posición del vértice.
func _roughen(mesh: PrimitiveMesh, amount: float, frequency: float) -> ArrayMesh:
	if _rock_noise == null:
		_rock_noise = FastNoiseLite.new()
		_rock_noise.seed = data.random_seed + 101
		_rock_noise.fractal_octaves = 2
	_rock_noise.frequency = frequency
	var arrays := mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var off := Vector3(_rng.randf_range(-500, 500), _rng.randf_range(-500, 500), _rng.randf_range(-500, 500))
	var min_y := INF
	for v in verts:
		min_y = minf(min_y, v.y)
	for i in verts.size():
		var p := verts[i] + off
		var d := Vector3(_rock_noise.get_noise_3dv(p), _rock_noise.get_noise_3dv(p + Vector3(31.4, 0, 0)), _rock_noise.get_noise_3dv(p + Vector3(0, 47.1, 0))) * amount * 1.6
		if verts[i].y <= min_y + 0.001:
			d.y = -absf(d.y)  # la base nunca se despega del suelo
		verts[i] += d
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for idx in indices:
		st.add_vertex(verts[idx])
	st.generate_normals()
	return st.commit()

func _build_sky_body(color: Color, size: float, direction: Vector3, ring: bool, bands: float) -> void:
	if size <= 0.0:
		return
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = PLANET_SHADER
	mat.shader = shader
	mat.set_shader_parameter("base_color", color)
	mat.set_shader_parameter("atmosphere", color.lightened(0.4).lerp(data.sky_horizon_color, 0.3))
	var sun_basis := Basis.from_euler(Vector3(deg_to_rad(data.sun_pitch), deg_to_rad(data.sun_yaw), 0))
	mat.set_shader_parameter("sun_dir", -sun_basis.z)
	mat.set_shader_parameter("bands", bands)
	mat.set_shader_parameter("noise_tex", _shared_noise())
	var body := MeshInstance3D.new()
	body.mesh = Effects.sphere_mesh(size, 40)
	body.material_override = mat
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.position = direction.normalized() * 1500.0
	add_child(body)
	if ring:
		var torus := TorusMesh.new()
		torus.inner_radius = size * 1.4
		torus.outer_radius = size * 2.1
		torus.rings = 48
		torus.ring_segments = 6
		var ring_instance := MeshInstance3D.new()
		ring_instance.mesh = torus
		var ring_mat := Effects.glow_material(color.lightened(0.35), 0.9, 0.55)
		ring_mat.disable_fog = true
		ring_instance.material_override = ring_mat
		ring_instance.scale = Vector3(1, 0.02, 1)
		ring_instance.rotation_degrees = Vector3(18, 0, 22)
		ring_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(ring_instance)


func _build_floating_islands() -> void:
	var rock_mat := _stone_material(data.rock_color.darkened(0.6), data.rock_color.lightened(0.1), data.rock_color, 0.0, 45.0, 0.3, 0.1, 10.0)
	var top_mat := _stone_material(data.ground_color_b, data.ground_color_a, data.flora_tip_color.lerp(data.ground_color_a, 0.5), 0.6, 60.0, 0.15, 0.1, 10.0)
	var crystal_mat := _crystal_material(data.accent_color)
	for i in 14:
		var angle := _rng.randf() * TAU
		var dist := _rng.randf_range(45.0, 170.0)
		var radius := _rng.randf_range(4.0, 14.0)
		var island := Node3D.new()
		island.position = Vector3(cos(angle) * dist, _rng.randf_range(25.0, 70.0), sin(angle) * dist)
		island.rotation.y = _rng.randf() * TAU
		add_child(island)
		# Para que floten y giren despacio (vida ambiental).
		_islands.append({
			"node": island,
			"base_y": island.position.y,
			"phase": _rng.randf() * TAU,
			"bob": _rng.randf_range(0.8, 2.2),
			"spin": _rng.randf_range(-0.08, 0.08),
		})

		var base := CylinderMesh.new()
		base.top_radius = radius
		base.bottom_radius = radius * 0.08
		base.height = radius * 1.6
		base.radial_segments = 11
		base.rings = 6
		_island_part(island, _roughen(base, radius * 0.16, 0.35 / radius), rock_mat, Vector3(0, -base.height * 0.5, 0))

		var top := CylinderMesh.new()
		top.top_radius = radius * 1.04
		top.bottom_radius = radius * 1.04
		top.height = 0.6
		top.radial_segments = 11
		_island_part(island, _roughen(top, radius * 0.06, 0.35 / radius), top_mat, Vector3.ZERO)

		# Cristal colgante que brilla bajo la isla
		var crystal := _spike_mesh(radius * 0.16, radius * 0.9, 4)
		var hanging := _island_part(island, crystal, crystal_mat, Vector3(radius * 0.2, -base.height - radius * 0.2, 0))
		hanging.rotation_degrees.x = 180.0


func _island_part(island: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.position = pos
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	island.add_child(part)
	return part


# --- Ambiente vivo --------------------------------------------------------------------

## Vida en el cielo según el mundo: una bandada de aves, pétalos que caen o brasas que ascienden.
func _build_sky_life() -> void:
	match data.sky_life:
		1:
			_build_birds()
		2:
			_build_drift_particles(true)   # pétalos
		3:
			_build_drift_particles(false)  # brasas


## Bandada de aves (una sola malla instanciada, animada por completo en la GPU).
func _build_birds() -> void:
	_bird_count = int((26 if Platform.is_mobile() else 48) * Graphics.detail_scale())
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _bird_mesh()
	multimesh.instance_count = _bird_count
	for i in _bird_count:
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
		# x: radio de la órbita · y: fase angular · z: altura · w: velocidad/aleteo
		multimesh.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()))
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = BIRD_SHADER
	mat.shader = shader
	mat.set_shader_parameter("bird_color", data.sky_top_color.darkened(0.6))
	mat.set_shader_parameter("sky_tint", data.sky_horizon_color)
	_birds = multimesh
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.material_override = mat
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Caja grande para que el frustum culling no las recorte al orbitar.
	instance.custom_aabb = AABB(Vector3(-320, -10, -320), Vector3(640, 160, 640))
	add_child(instance)


## Un ave: dos triángulos (alas) que se abren desde el cuerpo; x = envergadura.
func _bird_mesh() -> ArrayMesh:
	var w := 0.9
	var verts := PackedVector3Array([
		Vector3(0, 0, 0.18), Vector3(-w, 0, -0.25), Vector3(0, 0, -0.1),
		Vector3(0, 0, 0.18), Vector3(0, 0, -0.1), Vector3(w, 0, -0.25),
	])
	var normals := PackedVector3Array()
	for n in 6:
		normals.append(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Partículas que derivan por el aire: pétalos (caen girando) o brasas (ascienden brillando).
func _build_drift_particles(petals: bool) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = UIStyle.glow_texture(true)
	mat.disable_receive_shadows = true
	if not petals:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (0.3 if petals else 0.18)
	quad.material = mat

	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	var tint := Gradient.new()
	if petals:
		tint.colors = PackedColorArray([data.flora_tip_color.lightened(0.3), data.accent_color.lightened(0.2)])
	else:
		tint.colors = PackedColorArray([data.accent_color.lightened(0.3), data.sun_color])

	var p := CPUParticles3D.new()
	p.amount = maxi(6, int((60 if not Platform.is_mobile() else 30) * Graphics.detail_scale()))
	p.lifetime = 9.0 if petals else 5.0
	p.preprocess = p.lifetime
	p.mesh = quad
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(28, 1, 28)
	p.color_ramp = fade
	p.color_initial_ramp = tint
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.5
	if petals:
		p.position.y = 22.0
		p.direction = Vector3(0.4, -1, 0.1)
		p.spread = 25.0
		p.gravity = Vector3(1.2, -2.2, 0.5)   # caen de lado, mecidos por el aire
		p.initial_velocity_min = 1.0
		p.initial_velocity_max = 2.5
		p.angular_velocity_min = -120.0
		p.angular_velocity_max = 120.0
		p.angle_min = -180.0
		p.angle_max = 180.0
	else:
		p.position.y = 1.0
		p.direction = Vector3.UP
		p.spread = 30.0
		p.gravity = Vector3(0.3, 2.0, 0.0)    # brasas que suben con la corriente caliente
		p.initial_velocity_min = 1.5
		p.initial_velocity_max = 4.0
	_ambient = p
	add_child(p)


## Clima del mundo: nieve, lluvia (con salpicaduras), ceniza o tormenta de arena.
## Partículas que siguen a la cámara; la cantidad se ajusta a la calidad gráfica.
func _build_weather() -> void:
	if data.weather == 0 or data.weather_amount <= 0.0:
		return
	var density := Graphics.detail_scale() * data.weather_amount * (0.55 if Platform.is_mobile() else 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.disable_receive_shadows = true
	mat.albedo_texture = UIStyle.glow_texture(true)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var quad := QuadMesh.new()
	quad.material = mat
	var p := CPUParticles3D.new()
	p.local_coords = false
	p.mesh = quad
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.12, 0.85, 1.0])
	match data.weather:
		1:  # Nieve: copos que caen despacio, mecidos por el viento
			quad.size = Vector2.ONE * 0.3
			p.amount = int(650 * density)
			p.lifetime = 7.0
			p.emission_box_extents = Vector3(22, 1, 22)
			p.position.y = 20.0
			p.direction = Vector3(0.3, -1, 0.1)
			p.spread = 20.0
			p.gravity = Vector3(0.6, -2.4, 0.25)
			p.initial_velocity_min = 0.4
			p.initial_velocity_max = 1.2
			p.scale_amount_min = 0.5
			p.scale_amount_max = 1.4
			fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.95), Color(0.95, 0.97, 1, 0.9), Color(1, 1, 1, 0)])
		2:  # Lluvia: gotas estiradas en su dirección de caída
			mat.albedo_texture = null
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
			mat.billboard_keep_scale = true
			quad.size = Vector2(0.025, 0.7)
			# Las gotas que pasan pegadas a la cámara se desvanecen (si no, se ven enormes).
			mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
			mat.distance_fade_min_distance = 2.0
			mat.distance_fade_max_distance = 6.0
			p.amount = int(900 * density)
			p.lifetime = 0.75
			p.emission_box_extents = Vector3(26, 1, 26)
			p.position.y = 17.0
			p.direction = Vector3(0.08, -1, 0.04)
			p.spread = 2.0
			p.gravity = Vector3(0, -12, 0)
			p.initial_velocity_min = 20.0
			p.initial_velocity_max = 26.0
			var rain := data.sky_horizon_color.lerp(Color(0.85, 0.9, 1.0), 0.6)
			fade.colors = PackedColorArray([Color(rain, 0), Color(rain, 0.45), Color(rain, 0.4), Color(rain, 0)])
			_build_rain_splashes(density, rain)
		3:  # Ceniza: copos grises y alguna brasa, flotando a la deriva
			quad.size = Vector2.ONE * 0.26
			p.amount = int(420 * density)
			p.lifetime = 9.0
			p.emission_box_extents = Vector3(22, 7, 22)
			p.position.y = 9.0
			p.direction = Vector3(0.5, -0.3, 0.2)
			p.spread = 60.0
			p.gravity = Vector3(0.4, -0.7, 0.15)
			p.initial_velocity_min = 0.3
			p.initial_velocity_max = 1.0
			p.angular_velocity_min = -90.0
			p.angular_velocity_max = 90.0
			var ash := Gradient.new()
			ash.offsets = PackedFloat32Array([0.0, 0.85, 1.0])
			ash.colors = PackedColorArray([Color(0.5, 0.47, 0.5), Color(0.75, 0.72, 0.7), data.accent_color.lightened(0.4)])
			p.color_initial_ramp = ash
			fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)])
		4:  # Arena: ráfagas de polvo que barren la arena en horizontal
			quad.size = Vector2.ONE * 0.5
			p.amount = int(260 * density)
			p.lifetime = 3.2
			p.emission_box_extents = Vector3(10, 3.5, 34)
			p.position = Vector3(-26, 3.0, 0)
			p.direction = Vector3(1, 0.05, 0.15)
			p.spread = 8.0
			p.gravity = Vector3(1.5, -0.2, 0)
			p.initial_velocity_min = 12.0
			p.initial_velocity_max = 20.0
			p.scale_amount_min = 0.6
			p.scale_amount_max = 2.6
			var sand := data.ground_color_a.lerp(data.sun_color, 0.45)
			fade.colors = PackedColorArray([Color(sand, 0), Color(sand, 0.5), Color(sand, 0.35), Color(sand, 0)])
	p.preprocess = p.lifetime
	p.color_ramp = fade
	p.amount = maxi(p.amount, 12)
	add_child(p)
	_weather.append(p)


## Salpicaduras de lluvia en el suelo, alrededor de la cámara.
func _build_rain_splashes(density: float, color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = UIStyle.glow_texture(true)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var quad := QuadMesh.new()
	quad.size = Vector2(0.22, 0.12)
	quad.material = mat
	var p := CPUParticles3D.new()
	p.local_coords = false
	p.mesh = quad
	p.amount = maxi(12, int(220 * density))
	p.lifetime = 0.35
	p.preprocess = 0.35
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(18, 0.02, 18)
	p.position.y = 0.06
	p.direction = Vector3.UP
	p.spread = 35.0
	p.gravity = Vector3(0, -9, 0)
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 1.8
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 1.3))
	p.scale_amount_curve = curve
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(color, 0.55), Color(color, 0)])
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	_weather.append(p)


## Motas de energía que flotan alrededor de la cámara (polvo de estrellas 3D).
func _build_motes() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = UIStyle.glow_texture(true)
	mat.disable_receive_shadows = true
	var quad := QuadMesh.new()
	quad.size = Vector2(0.22, 0.22)
	quad.material = mat

	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.25, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0.9, 0.9, 0.9, 0.9), Color(0.6, 0.6, 0.6, 0.6), Color(0, 0, 0, 0)])
	var tints := Gradient.new()
	tints.offsets = PackedFloat32Array([0.0, 1.0])
	tints.colors = PackedColorArray([data.accent_color.lightened(0.2), data.sun_color])

	_motes = CPUParticles3D.new()
	_motes.amount = maxi(8, int((70 if not Platform.is_mobile() else 35) * Graphics.detail_scale()))
	_motes.lifetime = 7.0
	_motes.preprocess = 7.0
	_motes.mesh = quad
	_motes.local_coords = false
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_motes.emission_box_extents = Vector3(22, 7, 22)
	_motes.direction = Vector3.UP
	_motes.spread = 60.0
	_motes.gravity = Vector3(0, 0.25, 0)
	_motes.initial_velocity_min = 0.2
	_motes.initial_velocity_max = 0.8
	_motes.scale_amount_min = 0.5
	_motes.scale_amount_max = 1.6
	_motes.color_ramp = fade
	_motes.color_initial_ramp = tints
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_motes)


# --- Materiales ----------------------------------------------------------------------

## Material de piedra estilizada (ver STONE_SHADER). El shader se comparte entre todos.
func _stone_material(low: Color, high: Color, top: Color, top_amount: float, height_scale: float, rim: float, noise_scale := 0.08, height_offset := 0.0) -> ShaderMaterial:
	if _stone_shader == null:
		_stone_shader = Shader.new()
		_stone_shader.code = STONE_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = _stone_shader
	mat.set_shader_parameter("color_low", low)
	mat.set_shader_parameter("color_high", high)
	mat.set_shader_parameter("top_color", top)
	mat.set_shader_parameter("top_amount", top_amount)
	mat.set_shader_parameter("height_scale", height_scale)
	mat.set_shader_parameter("height_offset", height_offset)
	mat.set_shader_parameter("noise_scale", noise_scale)
	mat.set_shader_parameter("rim_amount", rim)
	mat.set_shader_parameter("noise_tex", _shared_noise())
	return mat

func _crystal_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.lightened(0.2)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.4
	mat.roughness = 0.2
	mat.rim_enabled = true
	mat.rim = 1.0
	mat.rim_tint = 0.0
	return mat
