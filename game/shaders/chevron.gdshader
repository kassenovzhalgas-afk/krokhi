// Бегущие стрелки «>>>» на табличке. UV — в миллиметрах (кит Блендера).
// Стрелки светятся и «бегут» в сторону цели волной яркости.
shader_type spatial;
render_mode unshaded, cull_back;

uniform vec3 color : source_color = vec3(1.0, 0.52, 0.12);
uniform vec3 bg : source_color = vec3(0.05, 0.04, 0.09);
uniform float height = 2.5;     // высота таблички, мм
uniform float period = 2.2;     // шаг стрелок, мм
uniform float speed = 1.4;      // волн в секунду
uniform float energy = 4.0;
uniform bool reverse = false;
uniform float power = 1.0;

void fragment() {
	float u = reverse ? -UV.x : UV.x;
	float v = (1.0 - UV.y) / height;   // glTF перевернул V: v = 1 - y (мм)
	float cell = floor(u / period);
	float cu = fract(u / period);
	float tip = 0.78 - 0.95 * abs(v - 0.5);
	float d = abs(cu - tip);
	float w = 0.13;
	float aa = fwidth(cu) * 1.5 + 0.01;
	float arrow = 1.0 - smoothstep(w, w + aa, d);
	arrow *= smoothstep(0.08, 0.16, v) * (1.0 - smoothstep(0.84, 0.92, v));
	// волна яркости бежит по стрелкам к цели
	float wave = fract(cell * 0.25 - TIME * speed * 0.25);
	float glow = 0.25 + 0.75 * pow(1.0 - wave, 3.0);
	vec3 col = mix(bg, color * glow, arrow);
	ALBEDO = col * power;
	EMISSION = color * arrow * glow * energy * power;
}
