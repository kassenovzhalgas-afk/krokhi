// Ночное небо за окном детской: глубокий синий, тёплое зарево города у горизонта,
// мерцающие звёзды. Плоскость неба далеко за окном (мировые координаты, 1 = 1 см).
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform vec3 top_color : source_color = vec3(0.020, 0.028, 0.085);
uniform vec3 mid_color : source_color = vec3(0.06, 0.07, 0.20);
uniform vec3 glow_color : source_color = vec3(0.42, 0.22, 0.30);
uniform float energy = 1.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.7, 289.3))) * 15731.743);
}

void fragment() {
	float h = clamp((wpos.y + 60.0) / 860.0, 0.0, 1.0);
	vec3 c = mix(glow_color, mid_color, smoothstep(0.0, 0.32, h));
	c = mix(c, top_color, smoothstep(0.3, 1.0, h));
	// звёзды двух размеров, мерцают
	for (int i = 0; i < 2; i++) {
		float sz = i == 0 ? 9.0 : 23.0;
		vec2 cell = floor(wpos.xy / sz);
		float r = hash(cell + float(i) * 17.0);
		float on = step(i == 0 ? 0.975 : 0.955, r);
		vec2 f = fract(wpos.xy / sz) - 0.5;
		float tw = 0.55 + 0.45 * sin(TIME * (1.0 + r * 3.0) + r * 40.0);
		float s = on * (1.0 - smoothstep(0.02, i == 0 ? 0.12 : 0.2, length(f))) * tw;
		c += vec3(0.85, 0.9, 1.0) * s * (i == 0 ? 1.6 : 3.2) * smoothstep(0.12, 0.5, h);
	}
	ALBEDO = c * energy;
}
