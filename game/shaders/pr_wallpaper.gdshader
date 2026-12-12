// Обои детской: фиолетовые, мягкие вертикальные полосы, мелкие звёздочки и точки.
// Узор в мировых координатах стены (1 = 1 см): полосы 14 см, звёзды на сетке 28 см.
shader_type spatial;
render_mode cull_back, diffuse_lambert_wrap;

uniform vec3 base : source_color = vec3(0.30, 0.22, 0.55);
uniform vec3 stripe : source_color = vec3(0.36, 0.27, 0.63);
uniform vec3 star_col : source_color = vec3(0.98, 0.76, 0.40);
uniform vec3 dot_col : source_color = vec3(0.55, 0.62, 0.95);

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float sd_star5(vec2 p, float r, float rf) {
	const vec2 k1 = vec2(0.809016994375, -0.587785252292);
	const vec2 k2 = vec2(-0.809016994375, -0.587785252292);
	p.x = abs(p.x);
	p -= 2.0 * max(dot(k1, p), 0.0) * k1;
	p -= 2.0 * max(dot(k2, p), 0.0) * k2;
	p.x = abs(p.x);
	p.y -= r;
	vec2 ba = rf * vec2(-k1.y, k1.x) - vec2(0.0, 1.0);
	float h = clamp(dot(p, ba) / dot(ba, ba), 0.0, r);
	return length(p - ba * h) * sign(p.y * ba.x - p.x * ba.y);
}

void fragment() {
	// стена вдоль X (север/юг) или вдоль Z (запад/восток)
	float u = abs(wnrm.z) > abs(wnrm.x) ? wpos.x : wpos.z;
	vec2 p = vec2(u, wpos.y);
	// полосы
	float s = smoothstep(0.35, 0.65, abs(fract(p.x / 28.0) * 2.0 - 1.0));
	vec3 c = mix(base, stripe, s * 0.55);
	// тонкая «нитка» между полосами
	float line = 1.0 - smoothstep(0.0, 0.35, abs(fract(p.x / 14.0 + 0.25) - 0.5) * 14.0 - 0.0);
	c = mix(c, stripe * 1.18, line * 0.25);
	// звёзды: сетка 28×28 со сдвигом рядов
	vec2 g = p / 28.0;
	g.x += 0.5 * mod(floor(g.y), 2.0);
	vec2 cell = floor(g);
	vec2 f = (fract(g) - 0.5) * 28.0;
	float rnd = hash(cell);
	float ang = rnd * 6.2831;
	mat2 rot = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang)));
	float d = sd_star5(rot * f, 2.3 + rnd * 0.8, 0.45);
	float star = 1.0 - smoothstep(-0.15, 0.25, d);
	// точки между звёздами
	vec2 f2 = (fract(g + 0.5) - 0.5) * 28.0;
	float dt = 1.0 - smoothstep(0.55, 0.85, length(f2));
	c = mix(c, dot_col * 0.75, dt * 0.55);
	c = mix(c, star_col * 0.9, star * 0.85);
	// у потолка и у молдинга — чуть темнее (мягкая «грязь» углов)
	float top = smoothstep(215.0, 248.0, wpos.y);
	float low = 1.0 - smoothstep(90.0, 104.0, wpos.y);
	c *= 1.0 - 0.28 * top - 0.18 * low;
	ALBEDO = c;
	ROUGHNESS = 0.86 - star * 0.3;
	SPECULAR = 0.3 + star * 0.3;
	EMISSION = star_col * star * 0.05;
}
