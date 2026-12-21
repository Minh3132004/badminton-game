shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform vec4 ring_color : source_color = vec4(0.98, 0.16, 0.16, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.5;
uniform float clarity : hint_range(0.0, 1.0) = 1.0;
uniform float visibility : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	if (visibility < 0.01) {
		discard;
	}

	vec2 uv = UV * 2.0 - vec2(1.0);
	float p = clamp(progress, 0.0, 1.0);
	float c = clamp(clarity, 0.0, 1.0);

	// 1. Expanding/Shrinking Uncertainty Zone Ring (visible early while clarity < 1.0!)
	//    Starts wide (~1.15m radius on 2.6m quad) and tightens smoothly down toward the X.
	float rad = length(uv);
	float zone_r = mix(0.88, 0.34, c);
	float ring_band = abs(rad - zone_r);
	float ang = atan(uv.y, uv.x);
	float dash = smoothstep(-0.15, 0.25, sin(ang * 10.0 + TIME * 4.5));
	float ring_stroke = (1.0 - smoothstep(0.018, 0.052, ring_band)) * mix(0.45, 1.0, dash);
	float soft_fill = (1.0 - smoothstep(zone_r * 0.12, zone_r, rad)) * 0.24;
	float zone_fade = (1.0 - smoothstep(0.58, 0.98, c)) * (0.68 + 0.32 * smoothstep(0.0, 0.25, c));
	float zone_alpha = clamp((ring_stroke * 0.78 + soft_fill) * zone_fade, 0.0, 0.85);

	// 2. Crisp Pinpoint X Mark (scales in & locks cleanly as clarity crosses 0.36 -> 0.94!)
	//    UV scaled by 2.06 so physical X size on the 2.60m quad matches the original crisp 1.26m quad!
	vec2 x_uv = uv * 2.06;
	vec2 r = vec2(x_uv.x + x_uv.y, x_uv.x - x_uv.y) * 0.70710678;
	float arm_len = mix(0.70, 0.54, p);
	float half_thick = mix(0.105, 0.125, p);

	float d1 = length(vec2(max(abs(r.x) - arm_len, 0.0), r.y));
	float d2 = length(vec2(r.x, max(abs(r.y) - arm_len, 0.0)));
	float d = min(d1, d2);

	float outline_mask = smoothstep(half_thick + 0.068, half_thick + 0.042, d);
	float fill_mask = smoothstep(half_thick + 0.014, half_thick - 0.014, d);
	float core_mask = smoothstep(half_thick * 0.52, 0.0, d) * (0.20 + 0.35 * p);
	float x_lock = smoothstep(0.36, 0.92, c);
	float pulse = 0.90 + 0.10 * sin(TIME * 10.0);
	float x_alpha = outline_mask * x_lock * pulse;

	float final_alpha = clamp(max(zone_alpha, x_alpha), 0.0, 1.0) * ring_color.a * visibility;
	if (final_alpha < 0.02) {
		discard;
	}

	vec3 outline_col = vec3(0.18, 0.02, 0.03);
	vec3 x_col = mix(ring_color.rgb, vec3(1.0, 0.86, 0.82), core_mask);
	vec3 solid_x = mix(outline_col, x_col, fill_mask);
	vec3 zone_col = mix(ring_color.rgb, vec3(1.0, 0.72, 0.34), ring_stroke * 0.45);
	float x_mix = clamp(x_alpha / max(final_alpha / max(ring_color.a * visibility, 0.001), 0.001), 0.0, 1.0);
	ALBEDO = mix(zone_col, solid_x, x_mix);
	ALPHA = final_alpha;
}
