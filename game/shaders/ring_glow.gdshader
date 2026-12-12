// Светящееся кольцо-маркер на полу: обод, расходящаяся волна, вращающиеся штрихи.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.78, 0.28);
uniform float energy = 1.5;
uniform float fade = 1.0;

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float aa = fwidth(r) * 1.5;
	float rim = smoothstep(0.80 - aa, 0.82, r) * (1.0 - smoothstep(0.86, 0.86 + aa + 0.02, r));
	float inner = (1.0 - smoothstep(0.0, 0.8, r)) * 0.16;
	float w = fract(TIME * 0.55);
	float wave = smoothstep(w - 0.1, w, r) * (1.0 - smoothstep(w, w + 0.015 + aa, r)) * (1.0 - w) * step(r, 0.82);
	float ang = atan(q.y, q.x) / 6.2831853 + 0.5;
	float ticks = step(0.55, fract(ang * 24.0 + TIME * 0.4)) * smoothstep(0.9, 0.92, r) * (1.0 - smoothstep(0.96, 0.98, r));
	float v = (rim + inner + 0.9 * wave + 0.5 * ticks) * fade;
	ALBEDO = color * energy * v;
}
