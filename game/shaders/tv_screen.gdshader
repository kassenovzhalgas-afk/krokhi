// Экран телевизора. Выключен — чёрное глянцевое стекло, в котором отражается комната.
// Включён (on → 1) — мультик: небо, солнце, холмы и прыгающий герой.
// Координаты экрана считаются из мировой позиции (комната — один меш).
shader_type spatial;
render_mode blend_mix, cull_back, specular_schlick_ggx;

uniform vec3 tv_center = vec3(-200.0, 497.5, -2868.0);
uniform vec2 tv_size = vec2(1440.0, 810.0);
uniform float on = 0.0;
uniform float energy = 2.2;
uniform float noise_amount = 0.0;   // «снег» при включении
uniform float standby = 1.0;        // режим ожидания: тёмно-синий экран с плавающим логотипом

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float circle(vec2 p, vec2 c, float r) {
	return 1.0 - smoothstep(r - 0.006, r + 0.006, length(p - c));
}

vec3 cartoon(vec2 uv, float t) {
	// небо и солнце
	vec3 col = mix(vec3(1.0, 0.86, 0.52), vec3(0.32, 0.68, 1.0), smoothstep(0.25, 0.95, uv.y));
	vec2 sun = vec2(0.78, 0.78);
	col = mix(col, vec3(1.0, 0.92, 0.35), circle(uv * vec2(1.78, 1.0), sun * vec2(1.78, 1.0), 0.11));
	// облака плывут
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		vec2 c = vec2(fract(0.15 + fi * 0.37 + t * 0.03 * (1.0 + fi * 0.4)) * 1.3 - 0.15, 0.7 + fi * 0.07);
		float cl = circle(uv * vec2(1.78, 1.0), c * vec2(1.78, 1.0), 0.06)
				+ circle(uv * vec2(1.78, 1.0), (c + vec2(0.05, 0.02)) * vec2(1.78, 1.0), 0.07)
				+ circle(uv * vec2(1.78, 1.0), (c + vec2(0.1, 0.0)) * vec2(1.78, 1.0), 0.055);
		col = mix(col, vec3(1.0), clamp(cl, 0.0, 1.0));
	}
	// холмы
	float h1 = 0.32 + 0.06 * sin(uv.x * 7.0 + 1.0) + 0.03 * sin(uv.x * 17.0);
	float h2 = 0.22 + 0.05 * sin(uv.x * 5.0 + 3.0);
	col = mix(col, vec3(0.30, 0.72, 0.28), smoothstep(h1 + 0.004, h1 - 0.004, uv.y));
	col = mix(col, vec3(0.18, 0.55, 0.22), smoothstep(h2 + 0.004, h2 - 0.004, uv.y));
	// прыгающий оранжевый герой мультика
	float jump = abs(sin(t * 3.2)) * 0.22;
	vec2 hero = vec2(0.35 + 0.15 * sin(t * 0.7), 0.27 + jump);
	vec2 q = (uv - hero) * vec2(1.78, 1.0);
	float squash = 1.0 + 0.25 * (1.0 - smoothstep(0.0, 0.05, jump));
	float body = 1.0 - smoothstep(0.095, 0.105, length(q * vec2(1.0 / squash, squash)));
	col = mix(col, vec3(1.0, 0.45, 0.12), body);
	float eye = circle(q, vec2(0.03, 0.03), 0.018) + circle(q, vec2(-0.02, 0.03), 0.018);
	col = mix(col, vec3(1.0), eye * body);
	col = mix(col, vec3(0.05), (circle(q, vec2(0.035, 0.03), 0.008) + circle(q, vec2(-0.015, 0.03), 0.008)) * body);
	// цветные шарики-конфетти
	for (int i = 0; i < 6; i++) {
		float fi = float(i);
		vec2 c = vec2(fract(fi * 0.21 + t * 0.05), fract(0.9 - t * 0.12 - fi * 0.17));
		vec3 cc = vec3(0.5 + 0.5 * sin(fi * 2.0), 0.5 + 0.5 * sin(fi * 2.0 + 2.1), 0.5 + 0.5 * sin(fi * 2.0 + 4.2));
		col = mix(col, cc, circle(uv * vec2(1.78, 1.0), c * vec2(1.78, 1.0), 0.02));
	}
	return col;
}

void fragment() {
	vec2 uv = (world_pos.xy - tv_center.xy) / tv_size + 0.5;
	ALBEDO = vec3(0.004);
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
	if (standby > 0.001 && on < 0.999) {
		vec2 p = uv * vec2(1.78, 1.0);
		vec2 logo = vec2(0.4 + 0.5 * (0.5 + 0.5 * sin(TIME * 0.13)), 0.3 + 0.4 * (0.5 + 0.5 * sin(TIME * 0.17 + 1.0)));
		float l = 1.0 - smoothstep(0.08, 0.1, length(p - logo * vec2(1.78, 1.0)));
		vec3 sb = mix(vec3(0.02, 0.05, 0.16), vec3(0.04, 0.09, 0.26), uv.y) + vec3(0.25, 0.4, 0.9) * l * 0.5;
		EMISSION = sb * 1.1 * standby * (1.0 - on);
	}
	if (on > 0.001) {
		vec3 c = cartoon(uv, TIME);
		float n = hash(floor(uv * vec2(320.0, 180.0)) + floor(TIME * 30.0));
		c = mix(c, vec3(n), noise_amount);
		// строки развёртки и виньетка
		c *= 0.92 + 0.08 * sin(uv.y * 900.0);
		c *= 1.0 - 0.35 * pow(length(uv - 0.5) * 1.3, 3.0);
		EMISSION += c * energy * on;
	}
}
