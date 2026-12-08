shader_type spatial;

// Прозрачный барьер по краю открытой платформы. Рисует сетку из сот и
// включается только когда камера подходит к краю (uniform proximity).
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled, shadows_disabled;

uniform vec2 grid_cells = vec2(24.0, 6.0);
uniform float proximity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 line_color : source_color = vec4(0.32, 0.82, 1.0, 1.0);
uniform float line_width = 0.035;
uniform float intensity = 0.9;

varying vec2 cell_uv;

vec4 hex_coords(vec2 uv) {
	vec2 s = vec2(1.0, 1.7320508);
	vec4 hc = floor(vec4(uv, uv - vec2(0.5, 0.8660254)) / s.xyxy) + 0.5;
	vec4 h = vec4(uv - hc.xy * s, uv - (hc.zw + 0.5) * s);
	return dot(h.xy, h.xy) < dot(h.zw, h.zw)
		? vec4(h.xy, hc.xy)
		: vec4(h.zw, hc.zw + 0.5);
}

float hex_dist(vec2 p) {
	p = abs(p);
	return max(dot(p, normalize(vec2(1.0, 1.7320508))), p.x);
}

void vertex() {
	cell_uv = UV * grid_cells;
}

void fragment() {
	vec4 hc = hex_coords(cell_uv);
	// 0 у ребра соты, 0.5 в центре.
	float inner = 0.5 - hex_dist(hc.xy);
	float edge = 1.0 - smoothstep(0.0, line_width, inner);
	float halo = (1.0 - smoothstep(0.0, 0.32, inner)) * 0.035;

	// Снизу барьер чуть ярче, сверху растворяется в небе.
	float vertical = smoothstep(0.0, 0.04, UV.y);
	vertical *= mix(1.0, 0.28, smoothstep(0.55, 1.0, UV.y));
	float pulse = 0.86 + 0.14 * sin(TIME * 3.2);

	float mask = proximity * (edge * 0.62 + halo) * vertical * pulse;
	ALBEDO = line_color.rgb * intensity;
	EMISSION = line_color.rgb * (0.55 + edge * 1.5);
	ALPHA = clamp(mask, 0.0, 1.0);
}
