// Ночное небо за окном: градиент, звёзды и лёгкая дымка у горизонта.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 top_color : source_color = vec3(0.012, 0.02, 0.06);
uniform vec3 horizon_color : source_color = vec3(0.07, 0.10, 0.2);
uniform float energy = 1.2;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.7, 289.3))) * 15731.743);
}

void fragment() {
	float h = clamp((world_pos.y + 400.0) / 3200.0, 0.0, 1.0);
	vec3 c = mix(horizon_color, top_color, pow(h, 0.7));
	vec2 cell = floor(world_pos.xy / 22.0);
	float star = step(0.993, hash(cell)) * hash(cell + 3.1);
	vec2 f = fract(world_pos.xy / 22.0) - 0.5;
	star *= 1.0 - smoothstep(0.05, 0.22, length(f));
	c += vec3(0.8, 0.85, 1.0) * star * 3.0 * h;
	ALBEDO = c * energy;
}
