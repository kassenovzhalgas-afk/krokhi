// Ореол вокруг луны: мягкий голубой круг, аддитивно.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform vec3 center = vec3(150.0, 395.0, -704.0);
uniform float radius = 140.0;
uniform vec3 color : source_color = vec3(0.45, 0.58, 1.0);
uniform float energy = 0.9;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float d = length(wpos.xy - center.xy) / radius;
	float a = pow(clamp(1.0 - d, 0.0, 1.0), 2.4);
	ALBEDO = color * a * energy;
}
