// Лава-лампа: в колбе медленно всплывают и тонут светящиеся капли.
shader_type spatial;
render_mode cull_back;

uniform vec3 center = vec3(-163.0, 105.0, 84.0);
uniform vec3 liquid : source_color = vec3(0.45, 0.06, 0.35);
uniform vec3 wax : source_color = vec3(1.0, 0.45, 0.18);

varying vec3 lpos;

void vertex() {
	lpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - center;
}

void fragment() {
	float t = TIME * 0.35;
	float v = 0.0;
	for (int i = 0; i < 5; i++) {
		float fi = float(i);
		float y = 6.5 + 5.8 * sin(t * (0.6 + fi * 0.17) + fi * 2.1);
		vec3 b = vec3(0.6 * sin(t * 0.7 + fi * 1.3), y, 0.6 * cos(t * 0.5 + fi));
		float r = 1.1 + 0.35 * sin(fi * 3.7);
		v += r * r / max(0.05, dot(lpos - b, lpos - b));
	}
	float blob = smoothstep(0.85, 1.25, v);
	vec3 c = mix(liquid, wax, blob);
	ALBEDO = c * 0.4;
	ROUGHNESS = 0.08;
	SPECULAR = 0.8;
	EMISSION = c * (0.9 + blob * 2.4);
	RIM = 0.4;
}
