// Игровой коврик «Город»: трава, кольцевая дорога с разметкой, парковка, «зебра».
// Мировые координаты XZ комнаты (1 = 1 см); коврик x 100..176, z 15..107.
shader_type spatial;
render_mode cull_back, diffuse_lambert_wrap;

uniform vec2 ring_c = vec2(128.0, 72.0);
uniform vec2 ring_r = vec2(24.0, 20.0);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 p = wpos.xz;
	vec3 grass = mix(vec3(0.16, 0.46, 0.22), vec3(0.22, 0.56, 0.26), hash(floor(p * 0.5)) * 0.35);
	vec3 c = grass;
	// цветочки
	vec2 cell = floor(p / 6.0);
	vec2 f = fract(p / 6.0) - 0.5;
	float fl = step(0.86, hash(cell)) * (1.0 - smoothstep(0.08, 0.14, length(f)));
	c = mix(c, mix(vec3(1.0, 0.85, 0.3), vec3(1.0, 0.45, 0.6), hash(cell + 3.0)), fl);
	// кольцевая дорога (эллипс)
	vec2 q = (p - ring_c) / ring_r;
	float rl = length(q);
	float d = abs(rl - 1.0) * min(ring_r.x, ring_r.y);
	float road = 1.0 - smoothstep(5.2, 5.6, d);
	// дорога к парковке (вниз по z)
	float lane = (1.0 - smoothstep(4.8, 5.2, abs(p.x - 124.0))) * step(p.y, ring_c.y - ring_r.y + 2.0) * step(22.0, p.y);
	road = max(road, lane);
	// парковка
	float park = step(104.0, p.x) * step(p.x, 146.0) * step(15.5, p.y) * step(p.y, 30.0);
	road = max(road, park);
	vec3 asphalt = vec3(0.21, 0.22, 0.27) + (hash(floor(p * 3.0)) - 0.5) * 0.025;
	c = mix(c, asphalt, road);
	// бордюр
	float curb = (1.0 - smoothstep(0.0, 0.5, abs(d - 5.4))) * (1.0 - lane) * (1.0 - park);
	c = mix(c, vec3(0.85, 0.85, 0.82), curb * 0.9);
	// пунктир по оси кольца
	float ang = atan(q.y, q.x);
	float dash = step(0.5, fract(ang * 6.0)) * (1.0 - smoothstep(0.3, 0.6, abs(rl - 1.0) * min(ring_r.x, ring_r.y)));
	c = mix(c, vec3(0.98, 0.92, 0.6), dash * road);
	// разметка парковки
	float pl = (1.0 - smoothstep(0.25, 0.45, abs(fract((p.x - 106.0) / 12.0) - 0.5) * 12.0 - 5.4)) * park * step(p.y, 28.0);
	c = mix(c, vec3(0.95), pl * 0.9);
	// «зебра» на дороге к парковке
	float zebra = lane * step(34.0, p.y) * step(p.y, 42.0) * step(0.5, fract(p.x / 2.2));
	c = mix(c, vec3(0.95), zebra * 0.9);
	ALBEDO = c;
	ROUGHNESS = mix(0.95, 0.8, road);
}
