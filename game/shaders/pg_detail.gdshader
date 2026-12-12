// Палитра-сетка + фактура в мировых координатах (триплан): ворс ткани, волокна дерева.
// Цвет берётся из палитры по UV, как у обычного «pg», а мелкий рельеф и вариации —
// из бесшовных шумовых текстур (без UV-развёртки, масштаб 1 = 1 см).
shader_type spatial;
render_mode diffuse_lambert_wrap;

uniform sampler2D palette : source_color, filter_linear, repeat_disable;
uniform sampler2D nmap : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nmap2 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gmap : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 top_scale = vec2(0.25, 0.25);    // (x, z) на горизонтальных гранях
uniform vec2 side_scale = vec2(0.25, 0.25);   // (вдоль, y) на вертикальных
uniform float micro_scale = 1.0;               // второй, мелкий слой рельефа (×)
uniform float normal_strength = 1.0;
uniform float micro_strength = 0.6;
uniform float gray_amount = 0.25;
uniform float rough = 0.9;
uniform float rough_var = 0.15;
uniform float spec = 0.25;
uniform float rim_amount = 0.0;
uniform float rim_tint_amount = 0.5;
uniform float sheen = 0.0;
uniform vec3 sheen_tint : source_color = vec3(1.0);

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 tri_normal(sampler2D t, vec2 ux, vec2 uy, vec2 uz, vec3 n, vec3 w, float s) {
	vec3 tx = texture(t, ux).xyz * 2.0 - 1.0;
	vec3 ty = texture(t, uy).xyz * 2.0 - 1.0;
	vec3 tz = texture(t, uz).xyz * 2.0 - 1.0;
	tx.xy *= s;
	ty.xy *= s;
	tz.xy *= s;
	tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	return normalize(tx.zyx * w.x + ty.xzy * w.y + tz.xyz * w.z);
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec2 ux = vec2(wpos.z * side_scale.x, wpos.y * side_scale.y);
	vec2 uy = vec2(wpos.x * top_scale.x, wpos.z * top_scale.y);
	vec2 uz = vec2(wpos.x * side_scale.x, wpos.y * side_scale.y);
	float g = texture(gmap, ux).r * w.x + texture(gmap, uy).r * w.y + texture(gmap, uz).r * w.z;
	vec3 wn = tri_normal(nmap, ux, uy, uz, n, w, normal_strength);
	vec3 wn2 = tri_normal(nmap2, ux * micro_scale, uy * micro_scale, uz * micro_scale, wn, w, micro_strength);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn2, 0.0)).xyz);
	vec3 base = texture(palette, UV).rgb;
	base *= mix(1.0, g, gray_amount);
	ROUGHNESS = clamp(rough + rough_var * (0.5 - g), 0.02, 1.0);
	SPECULAR = spec;
	RIM = rim_amount;
	RIM_TINT = rim_tint_amount;
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = base + base * sheen_tint * f * sheen;
}
