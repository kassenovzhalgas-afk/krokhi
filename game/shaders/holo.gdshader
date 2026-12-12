// Голограмма-куб вокруг цели задания (как светящийся «подбираемый» предмет в играх):
// яркие рёбра, френель по граням, бегущая вверх полоса скана, тонкие строки.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.78, 0.28);
uniform vec3 half_size = vec3(2.0);
uniform float energy = 1.4;
uniform float fade = 1.0;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec3 a = abs(lp) / half_size;                 // 0 в центре, 1 на гранях
	vec3 ne = smoothstep(vec3(0.88), vec3(0.975), a);
	float edge = clamp(ne.x * ne.y + ne.y * ne.z + ne.x * ne.z, 0.0, 1.0);
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.5);
	float h = lp.y / half_size.y * 0.5 + 0.5;     // 0 внизу, 1 вверху
	float s = fract(h * 1.2 - TIME * 0.4);
	float scan = smoothstep(0.0, 0.05, s) * (1.0 - smoothstep(0.05, 0.18, s));
	float lines = 0.5 + 0.5 * sin(lp.y * 9.0);
	float pulse = 0.82 + 0.18 * sin(TIME * 3.0);
	float fill = (0.06 + 0.04 * lines) * (1.25 - h);
	float v = (fill + 0.3 * fres + 1.2 * edge + 0.3 * scan) * pulse * fade;
	ALBEDO = color * energy * v;
}
