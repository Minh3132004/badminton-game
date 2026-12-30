shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

// Super Saiyan / Goku Ki Flame Aura Shader:
// - Upward-roaring layered procedural anime flame tongues
// - Hero-colored outer blaze + bright incandescent inner core
// - Soft silhouette Fresnel edge & organic vertex flicker

uniform vec4 primary_color : source_color = vec4(1.0, 0.45, 0.10, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.94, 0.45, 1.0);
uniform float intensity : hint_range(0.0, 2.0) = 1.0;
uniform float scroll_speed = 2.9;
uniform float flame_scale = 7.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	v += 0.55 * vnoise(p);
	v += 0.30 * vnoise(p * 2.1 + vec2(3.1, 1.7));
	v += 0.15 * vnoise(p * 4.3 + vec2(7.4, 5.2));
	return v;
}

void vertex() {
	// Subtle roaring flame ripple along the Ki shell
	float h = clamp(UV.y, 0.0, 1.0);
	float ripple = sin(TIME * 14.0 + VERTEX.y * 7.5 + atan(VERTEX.z, VERTEX.x) * 5.0);
	VERTEX += NORMAL * (ripple * 0.032 * (1.0 - h * 0.4) * min(intensity, 1.3));
}

void fragment() {
	// UV.y = 0 at top tip, 1 at ground base (Godot CylinderMesh)
	float from_bottom = 1.0 - UV.y;
	vec2 uv_flame = vec2(UV.x * flame_scale, from_bottom * 3.2 - TIME * scroll_speed);
	float n1 = fbm(uv_flame);
	float n2 = fbm(uv_flame * 1.7 + vec2(2.4, -TIME * 1.4));
	float flame = n1 * 0.65 + n2 * 0.35;

	// Taper into jagged Super Saiyan flame tongues toward top & soft fade at feet
	float vertical_mask = smoothstep(0.0, 0.14, from_bottom) * smoothstep(1.0, 0.18, from_bottom);
	float tongue = smoothstep(0.36, 0.72, flame * (1.28 - from_bottom * 0.68));

	// Edge silhouette boost so aura wraps around the character without hiding their face!
	float ndv = abs(dot(NORMAL, VIEW));
	float edge = pow(1.0 - ndv, 1.35);
	float alpha = tongue * vertical_mask * (0.28 + 0.92 * edge) * clamp(intensity, 0.0, 1.5);

	float core_mix = smoothstep(0.54, 0.84, flame) * (0.55 + 0.45 * edge);
	vec3 col = mix(primary_color.rgb, core_color.rgb, core_mix) * (1.15 + 0.45 * intensity);
	float pulse = 0.88 + 0.12 * sin(TIME * 22.0);
	ALBEDO = col * pulse;
	ALPHA = clamp(alpha * 0.78, 0.0, 0.92);
}
