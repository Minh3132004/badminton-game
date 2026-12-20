shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform vec4 ring_color : source_color = vec4(0.98, 0.16, 0.16, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.5;

void fragment() {
	vec2 uv = UV * 2.0 - vec2(1.0);
	float p = clamp(progress, 0.0, 1.0);

	// Rotate 45 deg to build a crisp, rounded-cap red X mark
	vec2 r = vec2(uv.x + uv.y, uv.x - uv.y) * 0.70710678;
	float arm_len = mix(0.68, 0.54, p);
	float half_thick = mix(0.105, 0.125, p);

	float d1 = length(vec2(max(abs(r.x) - arm_len, 0.0), r.y));
	float d2 = length(vec2(r.x, max(abs(r.y) - arm_len, 0.0)));
	float d = min(d1, d2);

	// Crisp dark ink border so the red X pops clearly on every court color
	float outline_mask = smoothstep(half_thick + 0.068, half_thick + 0.042, d);
	float fill_mask = smoothstep(half_thick + 0.014, half_thick - 0.014, d);
	// Bright inner highlight near center as shuttle nears impact
	float core_mask = smoothstep(half_thick * 0.52, 0.0, d) * (0.20 + 0.35 * p);

	float pulse = 0.90 + 0.10 * sin(TIME * 10.0);
	float alpha = outline_mask * ring_color.a * pulse;
	if (alpha < 0.02) {
		discard;
	}

	vec3 outline_col = vec3(0.18, 0.02, 0.03);
	vec3 x_col = mix(ring_color.rgb, vec3(1.0, 0.86, 0.82), core_mask);
	ALBEDO = mix(outline_col, x_col, fill_mask);
	ALPHA = alpha;
}
