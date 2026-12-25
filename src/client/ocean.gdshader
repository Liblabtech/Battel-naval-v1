shader_type spatial;
// Mer animée + quadrillage des deux zones de jeu, dessiné directement dans l'eau.
render_mode specular_schlick_ggx;

uniform vec3 deep_color : source_color = vec3(0.008, 0.06, 0.11);
uniform vec3 shallow_color : source_color = vec3(0.02, 0.15, 0.21);
uniform vec3 own_tint : source_color = vec3(0.35, 0.8, 1.0);
uniform vec3 enemy_tint : source_color = vec3(1.0, 0.5, 0.36);
uniform sampler2D ripples : hint_normal, repeat_enable, filter_linear_mipmap;
// (centre x, centre z, demi-côté, nombre de cases)
uniform vec4 own_board = vec4(0.0, 6.0, 5.0, 10.0);
uniform vec4 enemy_board = vec4(0.0, -6.0, 5.0, 10.0);
// (x, z, visible, 0 = mer alliée / 1 = mer ennemie)
uniform vec4 hover = vec4(0.0);

varying vec3 world_pos;
varying float crest;

float wave(vec2 p, vec2 dir, float freq, float speed) {
	return sin(dot(p, dir) * freq + TIME * speed);
}

float height(vec2 p) {
	return 0.030 * wave(p, vec2(0.8, 0.6), 0.9, 1.1)
		+ 0.022 * wave(p, vec2(-0.5, 0.86), 1.7, 1.5)
		+ 0.012 * wave(p, vec2(0.95, -0.3), 3.1, 2.1);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = height(world_pos.xz);
	float e = 0.15;
	float hx = height(world_pos.xz + vec2(e, 0.0));
	float hz = height(world_pos.xz + vec2(0.0, e));
	VERTEX.y += h;
	NORMAL = normalize(vec3((h - hx) / e, 1.0, (h - hz) / e));
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
	crest = h / 0.064;
}

// Renvoie (intensité des lignes, intérieur, bord).
vec3 board_grid(vec4 board) {
	vec2 local = world_pos.xz - board.xy + board.z;
	vec2 width = fwidth(local);
	float size = board.w;
	float inside = step(0.0, local.x) * step(0.0, local.y) * step(local.x, size) * step(local.y, size);
	vec2 to_line = abs(fract(local - 0.5) - 0.5);
	vec2 line = 1.0 - smoothstep(vec2(0.012), vec2(0.012) + width * 1.5, to_line);
	vec2 outer = abs(local - size * 0.5) - size * 0.5;
	float border = 1.0 - smoothstep(0.03, 0.03 + max(width.x, width.y) * 1.5, abs(max(outer.x, outer.y)));
	return vec3(max(line.x, line.y) * inside, inside, border);
}

void fragment() {
	vec2 uv = world_pos.xz * 0.11;
	vec3 n1 = texture(ripples, uv + TIME * vec2(0.012, 0.008)).rgb;
	vec3 n2 = texture(ripples, uv * 2.3 - TIME * vec2(0.010, 0.017)).rgb;
	NORMAL_MAP = mix(n1, n2, 0.5);
	NORMAL_MAP_DEPTH = 0.55;

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	vec3 water = mix(deep_color, shallow_color, clamp(crest * 0.35 + 0.4 + fresnel * 0.15, 0.0, 1.0));
	float foam = smoothstep(0.62, 1.0, crest + (n1.r - 0.5) * 0.8) * 0.035;
	water += foam;

	vec3 own = board_grid(own_board);
	vec3 enemy = board_grid(enemy_board);
	water = mix(water, own_tint, own.x * 0.30 + own.z * 0.85 + own.y * 0.035);
	water = mix(water, enemy_tint, enemy.x * 0.30 + enemy.z * 0.85 + enemy.y * 0.035);

	vec2 in_cell = abs(world_pos.xz - hover.xy);
	float hovered = hover.z * step(max(in_cell.x, in_cell.y), 0.5);
	water = mix(water, mix(own_tint, enemy_tint, hover.w), hovered * 0.55);

	ALBEDO = water;
	EMISSION = own_tint * own.z * 0.25 + enemy_tint * (enemy.z * 0.25 + hovered * hover.w * 0.25);
	ROUGHNESS = 0.22;
	METALLIC = 0.0;
	SPECULAR = 0.35;
}
