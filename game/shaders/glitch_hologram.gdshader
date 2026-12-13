// Градиенты и запечённые полутени берём из той же палитры, что у крох.
// Непрозрачная глубина сохраняет силуэт и зрачок при наложении плащей и рук.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

uniform sampler2D palette : source_color, filter_linear, repeat_disable;
uniform int layer : hint_enum("Mantle", "Casing", "CRT", "Flux", "Iris") = 0;
uniform vec4 transmission = vec4(1.0, 0.0, 0.0, 1.0); // мощность, сбой, распад, глаз
varying vec3 local_pos;

float noise3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	local_pos = VERTEX;
	float row = floor(VERTEX.y * 12.0);
	float tick = floor(TIME * 16.0);
	float n = noise3(vec3(row, tick, 1.0));
	// Срываем одну-две полосы, оставляя большую часть силуэта читаемой.
	float slip = step(0.86, n) * (noise3(vec3(row, 2.0, tick)) - 0.5);
	VERTEX.x += 0.068 * transmission.y * slip;
}

void fragment() {
	float power = transmission.x;
	float fault = transmission.y;
	float loss = transmission.z;
	float height = clamp(local_pos.y / 3.0, 0.0, 1.0);
	vec3 grid = floor(local_pos * vec3(19.0, 24.0, 19.0));
	float cell = noise3(grid);
	float edge = min(power - cell * 0.94, 0.56 * height + 0.44 * cell - loss);
	if (edge < 0.0 || (layer == 4 && transmission.w < 0.01)) {
		discard;
	}

	vec3 pigment = texture(palette, UV).rgb * COLOR.rgb;
	float grazing = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = grazing * grazing * grazing;
	vec3 cyan = vec3(0.08, 0.58, 1.50);
	vec3 violet = vec3(0.69, 0.10, 1.25);
	vec3 light = mix(violet, cyan, smoothstep(-0.7, 0.85, NORMAL.x - NORMAL.y * 0.42));
	float key = clamp(dot(NORMAL, vec3(-0.43, 0.71, 0.55)), 0.0, 1.0);
	vec3 c = pigment * (0.68 + key * 0.62);
	if (layer == 4) {
		// Один светящийся серп. Чёрные детали остаются чёрными.
		c = vec3(1.2, 0.94, 1.56) * pigment * transmission.w;
	} else if (layer == 3) {
		c = pigment * (1.52 + 0.16 * sin(TIME * 5.0 + height * 4.0)) + light * rim * 0.62;
	} else if (layer == 2) {
		c = pigment + vec3(0.03, 0.015, 0.11) * grazing + light * rim * 0.1;
	} else {
		c += light * (layer == 0 ? 0.83 : 1.18) * rim;
		c += vec3(0.015, 0.009, 0.06) * key * key;
	}
	// На дальних планах плавно убираем строки ЭЛТ, иначе на них возникает муар.
	float line = local_pos.y * 130.0;
	float visible_lines = 1.0 - smoothstep(0.26, 0.52, fwidth(line));
	float scan = sin(line * TAU - TIME * 8.0) * visible_lines;
	c *= 1.0 + scan * (layer == 2 ? 0.22 : 0.065);
	float stripe = fract(1.65 * local_pos.y - TIME * 0.52);
	c += cyan * smoothstep(0.96, 1.0, stripe) * (0.014 + 0.088 * fault);
	c += light * fault * 0.09 * step(0.85, noise3(vec3(grid.y, floor(TIME * 12.0), 0.0)));
	float shifting = max(1.0 - power, smoothstep(0.0, 0.08, loss));
	c += mix(cyan, violet, cell) * shifting * (1.0 - smoothstep(0.0, 0.075, edge)) * 1.75;
	ALBEDO = c * (0.48 + 0.52 * power);
}
