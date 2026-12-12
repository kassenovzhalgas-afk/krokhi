// Зелёная паяльная маска поверх стеклотекстолита.
// UV платы — в миллиметрах. Сквозь лак видно переплетение стеклоткани,
// поверх — глянцевый слой (clearcoat), лёгкая неровность и пыль.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 mask_color : source_color = vec3(0.045, 0.27, 0.13);
uniform vec3 weave_color : source_color = vec3(0.09, 0.34, 0.16);
uniform vec3 dust_color : source_color = vec3(0.55, 0.55, 0.5);
uniform float roughness_base = 0.38;
uniform float weave_scale = 3.2;      // нитей на мм
uniform float weave_amount = 0.16;
uniform float normal_strength = 0.55;
uniform float clearcoat_amount = 0.2;
uniform float dust_amount = 0.22;
// для дорожек: подсветка «бегущего тока» вдоль UV.x (мм)
uniform float powered = 0.0;
uniform vec3 current_color : source_color = vec3(1.0, 0.72, 0.25);
uniform float flow_speed = 18.0;
uniform float flow_spacing = 9.0;
uniform bool is_trace = false;

// целочисленный хэш: у дробного на больших координатах (мм платы) теряется точность → полосы
float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(32768));
	q = q * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	return float(n) * (1.0 / 4294967295.0);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

// высота переплетения: мягкие «подушечки» нитей в шахматку, без резких швов
// (под лаком стеклоткань едва угадывается — иначе плата похожа на кафель)
float weave(vec2 uv) {
	vec2 p = uv * weave_scale * PI;
	return 0.5 + 0.5 * sin(p.x) * sin(p.y);
}

void fragment() {
	vec2 uv = UV;
	// гасим мелкий рисунок вдали, иначе он рябит (муар)
	vec2 fw = fwidth(uv);
	float px = max(fw.x, fw.y);
	float weave_vis = 1.0 - smoothstep(0.06, 0.22, px * weave_scale);
	float peel_vis = 1.0 - smoothstep(0.08, 0.3, px * 3.1);
	float w = weave(uv);
	float e = 0.02;
	float wx = weave(uv + vec2(e, 0.0)) - weave(uv - vec2(e, 0.0));
	float wy = weave(uv + vec2(0.0, e)) - weave(uv - vec2(0.0, e));
	float orange_peel = fbm(uv * 3.1) - 0.5;
	float ox = fbm(uv * 3.1 + vec2(0.05, 0.0)) - fbm(uv * 3.1 - vec2(0.05, 0.0));
	float oy = fbm(uv * 3.1 + vec2(0.0, 0.05)) - fbm(uv * 3.1 - vec2(0.0, 0.05));
	vec2 grad = vec2(wx, wy) * weave_amount * (is_trace ? 0.15 : 1.0) * 0.35 * weave_vis + vec2(ox, oy) * 0.9 * peel_vis;
	NORMAL_MAP = normalize(vec3(-grad * normal_strength, 1.0)) * 0.5 + 0.5;

	float big = fbm(uv * 0.08);
	vec3 base = mix(mask_color, weave_color, mix(0.5, w, weave_vis) * weave_amount * (is_trace ? 0.2 : 1.0));
	base *= 0.86 + 0.28 * big;
	// пыль и мелкие пятна
	float dust = smoothstep(0.62, 0.9, fbm(uv * 0.9 + 7.0)) * dust_amount;
	float specks = step(0.985, hash(floor(uv * 14.0))) * 0.5 * dust_amount;
	base = mix(base, dust_color, clamp(dust * 0.35 + specks, 0.0, 1.0));
	ALBEDO = base;
	ROUGHNESS = clamp(roughness_base + orange_peel * 0.08 + dust * 0.4, 0.05, 1.0);
	SPECULAR = 0.5;
	CLEARCOAT = clearcoat_amount * (1.0 - dust * 0.8);
	CLEARCOAT_ROUGHNESS = 0.34 + dust * 0.3;

	if (is_trace && powered > 0.001) {
		float s = fract((uv.x - TIME * flow_speed) / flow_spacing);
		float pulse = smoothstep(0.0, 0.08, s) * (1.0 - smoothstep(0.08, 0.5, s));
		EMISSION = current_color * powered * (0.25 + 2.6 * pulse);
	}
}
