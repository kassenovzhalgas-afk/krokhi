// «Зебра» жёлто-чёрная в мировых координатах (UV не нужны), с мягкой светотенью
// как у палитры: снизу темнее, сверху светлее. Края полос сглажены.
shader_type spatial;
render_mode diffuse_lambert_wrap;

uniform vec3 yellow : source_color = vec3(1.0, 0.74, 0.16);
uniform vec3 yellow_dark : source_color = vec3(0.86, 0.38, 0.06);
uniform vec3 dark : source_color = vec3(0.07, 0.06, 0.12);
uniform float period = 2.0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float s = (wpos.x + wpos.y * 1.0 + wpos.z) / period;
	float d = sin(s * TAU);
	float m = clamp(d / max(fwidth(d) * 1.4, 1e-4) * 0.5 + 0.5, 0.0, 1.0);
	float up = clamp(wnrm.y * 0.5 + 0.5, 0.0, 1.0);
	vec3 y = mix(yellow_dark, yellow, 0.35 + 0.65 * up);
	ALBEDO = mix(dark * (0.8 + 0.5 * up), y, m);
	ROUGHNESS = 0.5;
	SPECULAR = 0.35;
}
